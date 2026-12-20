import re
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from uuid import uuid4
from fastapi.routing import APIRoute
from fastapi.testclient import TestClient
from auth import generar_hash_contrasena, generar_hash_token
from dependencias import obtener_sesion_actual, obtener_sesion_autenticada
from main import app
import database


PUBLICAS = {("POST", "/auth/login"), ("GET", "/"), ("GET", "/health")}
SESION_LIMITADA = {("GET", "/auth/me"), ("PUT", "/auth/contrasena"), ("POST", "/auth/logout")}


def dependencias_de(ruta):
    pendientes = [ruta.dependant]
    while pendientes:
        dependencia = pendientes.pop()
        yield dependencia.call
        pendientes.extend(dependencia.dependencies)


def operaciones():
    for ruta in app.routes:
        if isinstance(ruta, APIRoute):
            for metodo in ruta.methods:
                yield metodo, ruta


class TestSeguridad(unittest.TestCase):
    def setUp(self):
        directorio = Path(self.enterContext(TemporaryDirectory()))
        self.enterContext(patch.object(database, "DIRECTORIO_DATOS", directorio))
        self.enterContext(patch.object(database, "RUTA_BASE_DATOS", directorio / "prueba.db"))
        self.cliente = self.enterContext(TestClient(app))
        self.usuario_id = str(uuid4())
        self.correo = "seguridad@example.com"
        self.contrasena = "PruebaSeguridad2026!"
        with database.obtener_conexion() as conexion:
            conexion.execute("""
                INSERT INTO usuarios (id, nombre, apellidos, nombre_usuario, correo,
                    contrasena_hash, rol, debe_cambiar_contrasena)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """, (self.usuario_id, "Alumno", "Prueba", "12345678", self.correo,
                  generar_hash_contrasena(self.contrasena), "alumno", 1))

    def login(self):
        respuesta = self.cliente.post("/auth/login", json={"correo": self.correo,
                                                           "contrasena": self.contrasena})
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(respuesta.headers["Cache-Control"], "no-store")
        token = respuesta.json()["access_token"]
        return token, {"Authorization": f"Bearer {token}"}

    def test_todas_las_operaciones_privadas_tienen_autenticacion(self):
        for metodo, ruta in operaciones():
            clave = (metodo, ruta.path)
            with self.subTest(operacion=clave):
                if clave in PUBLICAS:
                    continue
                llamadas = set(dependencias_de(ruta))
                self.assertIn(obtener_sesion_autenticada, llamadas)
                if clave not in SESION_LIMITADA:
                    self.assertIn(obtener_sesion_actual, llamadas)

    def test_consultas_privadas_sin_token_o_con_token_invalido(self):
        for metodo, ruta in operaciones():
            if metodo != "GET" or (metodo, ruta.path) in PUBLICAS:
                continue
            url = re.sub(r"\{[^}]+\}", self.usuario_id, ruta.path)
            for cabeceras in ({}, {"Authorization": "Bearer " + "x" * 43}):
                with self.subTest(url=url, token=bool(cabeceras)):
                    respuesta = self.cliente.get(url, headers=cabeceras)
                    self.assertEqual(respuesta.status_code, 401, respuesta.text)
                    self.assertEqual(respuesta.headers["Cache-Control"], "no-store")

    def test_contrasena_temporal_bloquea_todas_las_consultas_privadas(self):
        _, cabeceras = self.login()
        for metodo, ruta in operaciones():
            clave = (metodo, ruta.path)
            if metodo != "GET" or clave in PUBLICAS or clave in SESION_LIMITADA:
                continue
            url = re.sub(r"\{[^}]+\}", self.usuario_id, ruta.path)
            with self.subTest(url=url):
                respuesta = self.cliente.get(url, headers=cabeceras)
                self.assertEqual(respuesta.status_code, 403, respuesta.text)
                self.assertEqual(respuesta.headers["Cache-Control"], "no-store")
        self.assertEqual(self.cliente.get("/auth/me", headers=cabeceras).status_code, 200)

    def test_token_hash_y_revocacion(self):
        token, cabeceras = self.login()
        with database.obtener_conexion() as conexion:
            fila = conexion.execute("SELECT token_hash FROM sesiones WHERE usuario_id = ?",
                                     (self.usuario_id,)).fetchone()
        self.assertEqual(fila["token_hash"], generar_hash_token(token))
        self.assertNotEqual(fila["token_hash"], token)
        self.assertEqual(self.cliente.post("/auth/logout", headers=cabeceras).status_code, 200)
        self.assertEqual(self.cliente.get("/auth/me", headers=cabeceras).status_code, 401)

    def test_errores_de_validacion_sin_datos_sensibles_ni_cache(self):
        secreto = "TextoPrivadoDePrueba!"
        respuesta = self.cliente.post("/auth/login", json={"correo": "invalido", "contrasena": secreto})
        self.assertEqual(respuesta.status_code, 422)
        self.assertNotIn(secreto, respuesta.text)
        self.assertEqual(respuesta.headers["Cache-Control"], "no-store")
        respuesta = self.cliente.post("/auth/login", json={"correo": self.correo, "contrasena": secreto})
        self.assertEqual(respuesta.status_code, 401)
        self.assertNotIn(secreto, respuesta.text)
        self.assertEqual(respuesta.headers["Cache-Control"], "no-store")
