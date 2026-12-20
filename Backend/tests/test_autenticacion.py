import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from uuid import uuid4
from fastapi.testclient import TestClient
import database
from main import app
from auth import (
    generar_hash_contrasena,
    verificar_contrasena,
    generar_hash_token
)
class TestAutenticacion(unittest.TestCase):
    def setUp(self):
        directorio = Path(
            self.enterContext(TemporaryDirectory())
        )
        self.enterContext(
            patch.object(database, "DIRECTORIO_DATOS", directorio)
        )
        self.enterContext(
            patch.object(
                database,
                "RUTA_BASE_DATOS",
                directorio / "pruebas.db"
            )
        )
        self.cliente = self.enterContext(TestClient(app))
        self.admin_id = str(uuid4())
        self.admin_correo = "admin@example.com"
        self.admin_contrasena = "AdministradorPrueba2026!"
        self.datos_alumno = {
            "nombre": "Hana",
            "apellidos": "Suzuki",
            "nombreUsuario": "12345678",
            "correo": "hana@example.com",
            "contrasena": "HanaTemporal2026!"
        }
        self.datos_profesor = {
            "nombre": "健太",
            "apellidos": "田中",
            "nombreUsuario": "tanaka",
            "correo": "tanaka@example.com",
            "contrasena": "TanakaTemporal2026!"
        }
        self.contrasena_personal_alumno = "HanaPersonal2026!"
        self.contrasena_personal_profesor = "TanakaPersonal2026!"
        with database.obtener_conexion() as conexion:
            conexion.execute("""
                INSERT INTO usuarios (
                    id,
                    nombre,
                    apellidos,
                    nombre_usuario,
                    correo,
                    contrasena_hash,
                    rol,
                    debe_cambiar_contrasena
                )
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """, (
                self.admin_id,
                "Administrador",
                "Prueba",
                "admin",
                self.admin_correo,
                generar_hash_contrasena(self.admin_contrasena),
                "administrador",
                0
            ))
    def cabeceras(self, token):
        return {"Authorization": f"Bearer {token}"}
    def iniciar_sesion(self, correo, contrasena):
        respuesta = self.cliente.post(
            "/auth/login",
            json={
                "correo": correo,
                "contrasena": contrasena
            }
        )
        self.assertEqual(respuesta.status_code, 200)
        return respuesta.json()["access_token"]
    def autenticar_administrador(self):
        token = self.iniciar_sesion(
            self.admin_correo,
            self.admin_contrasena
        )
        return self.cabeceras(token)
    def registrar_alumno(self):
        respuesta = self.cliente.post(
            "/usuarios/alumnos",
            json=self.datos_alumno,
            headers=self.autenticar_administrador()
        )
        self.assertEqual(respuesta.status_code, 201)
        return respuesta.json()
    def registrar_profesor(self):
        respuesta = self.cliente.post(
            "/usuarios/profesores",
            json=self.datos_profesor,
            headers=self.autenticar_administrador()
        )
        self.assertEqual(respuesta.status_code, 201)
        return respuesta.json()
    def cambiar_contrasena(
        self,
        cabeceras,
        contrasena_actual,
        contrasena_nueva
    ):
        return self.cliente.put(
            "/auth/contrasena",
            json={
                "contrasenaActual": contrasena_actual,
                "contrasenaNueva": contrasena_nueva
            },
            headers=cabeceras
        )
    def activar_usuario(self, datos, contrasena_personal):
        token_temporal = self.iniciar_sesion(
            datos["correo"],
            datos["contrasena"]
        )
        respuesta = self.cambiar_contrasena(
            self.cabeceras(token_temporal),
            datos["contrasena"],
            contrasena_personal
        )
        self.assertEqual(respuesta.status_code, 200)
        token = self.iniciar_sesion(
            datos["correo"],
            contrasena_personal
        )
        return self.cabeceras(token)
    def autenticar_alumno(self):
        return self.activar_usuario(
            self.datos_alumno,
            self.contrasena_personal_alumno
        )
    def autenticar_profesor(self):
        return self.activar_usuario(
            self.datos_profesor,
            self.contrasena_personal_profesor
        )
    def consultar_seguridad_usuario(self, usuario_id):
        with database.obtener_conexion() as conexion:
            registro = conexion.execute("""
                SELECT
                    contrasena_hash,
                    debe_cambiar_contrasena
                FROM usuarios
                WHERE id = ?
            """, (usuario_id,)).fetchone()
        self.assertIsNotNone(registro)
        return dict(registro)
    def test_01_estado_servidor(self):
        respuesta = self.cliente.get("/health")
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json()["baseDatos"],
            "conectada"
        )
        self.assertEqual(
            respuesta.json()["numeroTablas"],
            10
        )
    def test_02_registro_alumno(self):
        alumno = self.registrar_alumno()
        self.assertEqual(alumno["rol"], "alumno")
        self.assertEqual(
            alumno["nombreUsuario"],
            self.datos_alumno["nombreUsuario"]
        )
        self.assertTrue(alumno["debeCambiarContrasena"])
        self.assertNotIn("contrasena", alumno)
        self.assertNotIn("contrasena_hash", alumno)
        registro = self.consultar_seguridad_usuario(alumno["id"])
        hash_guardado = registro["contrasena_hash"]
        self.assertEqual(
            registro["debe_cambiar_contrasena"],
            1
        )
        self.assertTrue(hash_guardado.startswith("$argon2id$"))
        self.assertNotEqual(
            hash_guardado,
            self.datos_alumno["contrasena"]
        )
        self.assertTrue(
            verificar_contrasena(
                self.datos_alumno["contrasena"],
                hash_guardado
            )
        )
    def test_03_registro_duplicado(self):
        self.registrar_alumno()
        cabeceras = self.autenticar_administrador()
        datos = [
            self.datos_alumno | {
                "nombreUsuario": "87654321"
            },
            self.datos_alumno | {
                "correo": "otro@example.com"
            }
        ]
        for peticion in datos:
            with self.subTest(correo=peticion["correo"]):
                respuesta = self.cliente.post(
                    "/usuarios/alumnos",
                    json=peticion,
                    headers=cabeceras
                )
                self.assertEqual(respuesta.status_code, 409)
        with database.obtener_conexion() as conexion:
            cantidad = conexion.execute("""
                SELECT COUNT(*)
                FROM usuarios
                WHERE rol = 'alumno'
            """).fetchone()[0]
        self.assertEqual(cantidad, 1)
    def test_04_registro_invalido(self):
        cabeceras = self.autenticar_administrador()
        cambios = [
            {"correo": "correo-invalido"},
            {"contrasena": "123"},
            {"contrasena": " " * 8},
            {"contrasena": "a" * 129},
            {"nombre": " "},
            {"nombreUsuario": "hana"},
            {"nombreUsuario": "１２３４５６７８"},
            {"rol": "administrador"},
            {"debeCambiarContrasena": False}
        ]
        for cambio in cambios:
            with self.subTest(campo=list(cambio)[0]):
                respuesta = self.cliente.post(
                    "/usuarios/alumnos",
                    json=self.datos_alumno | cambio,
                    headers=cabeceras
                )
                self.assertEqual(respuesta.status_code, 422)
                self.assertEqual(
                    respuesta.json(),
                    {
                        "detail":
                        "Los datos proporcionados no son válidos"
                    }
                )
        with database.obtener_conexion() as conexion:
            cantidad = conexion.execute("""
                SELECT COUNT(*)
                FROM usuarios
                WHERE rol = 'alumno'
            """).fetchone()[0]
        self.assertEqual(cantidad, 0)
    def test_05_inicio_sesion(self):
        respuesta = self.cliente.post(
            "/auth/login",
            json={
                "correo": self.admin_correo,
                "contrasena": self.admin_contrasena
            }
        )
        self.assertEqual(respuesta.status_code, 200)
        datos = respuesta.json()
        token = datos["access_token"]
        self.assertEqual(len(token), 43)
        self.assertEqual(datos["token_type"], "bearer")
        self.assertFalse(
            datos["usuario"]["debeCambiarContrasena"]
        )
        self.assertNotIn("contrasena_hash", datos["usuario"])
        with database.obtener_conexion() as conexion:
            sesion = conexion.execute("""
                SELECT token_hash
                FROM sesiones
                WHERE usuario_id = ?
            """, (self.admin_id,)).fetchone()
        self.assertIsNotNone(sesion)
        self.assertEqual(
            sesion["token_hash"],
            generar_hash_token(token)
        )
        self.assertNotEqual(sesion["token_hash"], token)
    def test_06_credenciales_incorrectas(self):
        for correo in [
            self.admin_correo,
            "noexiste@example.com"
        ]:
            with self.subTest(correo=correo):
                respuesta = self.cliente.post(
                    "/auth/login",
                    json={
                        "correo": correo,
                        "contrasena": "incorrecta"
                    }
                )
                self.assertEqual(respuesta.status_code, 401)
                self.assertEqual(
                    respuesta.json()["detail"],
                    "Correo electrónico o contraseña incorrectos"
                )
    def test_07_acceso_no_autenticado(self):
        for cabeceras in [
            {},
            self.cabeceras("token_invalido"),
            self.cabeceras("A" * 43)
        ]:
            respuesta = self.cliente.get(
                "/auth/me",
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 401)
    def test_08_cierre_sesion(self):
        cabeceras = self.autenticar_administrador()
        segunda_sesion = self.autenticar_administrador()
        respuesta = self.cliente.get(
            "/auth/me",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(respuesta.json()["id"], self.admin_id)
        respuesta = self.cliente.post(
            "/auth/logout",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 200)
        respuesta = self.cliente.get(
            "/auth/me",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 401)
        respuesta = self.cliente.get(
            "/auth/me",
            headers=segunda_sesion
        )
        self.assertEqual(respuesta.status_code, 200)
    def test_09_sesion_expirada(self):
        token = self.iniciar_sesion(
            self.admin_correo,
            self.admin_contrasena
        )
        with database.obtener_conexion() as conexion:
            conexion.execute("""
                UPDATE sesiones
                SET
                    fecha_creacion = '2000-01-01T00:00:00Z',
                    fecha_expiracion = '2000-01-02T00:00:00Z'
                WHERE token_hash = ?
            """, (generar_hash_token(token),))
        respuesta = self.cliente.get(
            "/auth/me",
            headers=self.cabeceras(token)
        )
        self.assertEqual(respuesta.status_code, 401)
    def test_10_gestion_administrativa(self):
        profesor = self.registrar_profesor()
        self.assertEqual(profesor["rol"], "profesor")
        self.assertTrue(profesor["debeCambiarContrasena"])
        self.assertNotIn("contrasena", profesor)
        self.assertNotIn("contrasena_hash", profesor)
        cabeceras = self.autenticar_administrador()
        respuesta = self.cliente.get(
            "/usuarios",
            params={"rol": "profesor"},
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(len(respuesta.json()), 1)
        self.assertEqual(
            respuesta.json()[0]["id"],
            profesor["id"]
        )
        respuesta = self.cliente.get(
            f"/usuarios/{uuid4()}",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 404)
    def test_11_permisos_alumno(self):
        alumno = self.registrar_alumno()
        cabeceras = self.autenticar_alumno()
        respuesta = self.cliente.get(
            "/usuarios",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.post(
            "/usuarios/profesores",
            json=self.datos_profesor,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.get(
            f"/usuarios/{self.admin_id}",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.get(
            f"/usuarios/{alumno['id']}",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertFalse(
            respuesta.json()["debeCambiarContrasena"]
        )
    def test_12_actualizacion_perfil(self):
        alumno = self.registrar_alumno()
        cabeceras_alumno = self.autenticar_alumno()
        cabeceras_admin = self.autenticar_administrador()
        datos = {
            "nombre": "Hana",
            "apellidos": "Suzuki Tanaka",
            "nombreUsuario": "87654321",
            "correo": "hana@example.com"
        }
        ruta = f"/usuarios/{alumno['id']}"
        respuesta = self.cliente.put(
            ruta,
            json=datos,
            headers=cabeceras_alumno
        )
        self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.get(
            ruta,
            headers=cabeceras_admin
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json()["nombreUsuario"],
            self.datos_alumno["nombreUsuario"]
        )
        respuesta = self.cliente.put(
            ruta,
            json=datos,
            headers=cabeceras_admin
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json()["apellidos"],
            "Suzuki Tanaka"
        )
        self.assertEqual(
            respuesta.json()["nombreUsuario"],
            "87654321"
        )
        self.assertEqual(respuesta.json()["id"], alumno["id"])
        self.assertEqual(respuesta.json()["rol"], "alumno")
        self.assertFalse(
            respuesta.json()["debeCambiarContrasena"]
        )
        respuesta = self.cliente.put(
            ruta,
            json=datos | {"nombreUsuario": "hana"},
            headers=cabeceras_admin
        )
        self.assertEqual(respuesta.status_code, 400)
        for campo_protegido in [
            {"rol": "administrador"},
            {"debeCambiarContrasena": True},
            {"contrasena": "OtraContrasena2026!"}
        ]:
            respuesta = self.cliente.put(
                ruta,
                json=datos | campo_protegido,
                headers=cabeceras_admin
            )
            self.assertEqual(respuesta.status_code, 422)
        respuesta = self.cliente.put(
            f"/usuarios/{self.admin_id}",
            json=datos,
            headers=cabeceras_alumno
        )
        self.assertEqual(respuesta.status_code, 403)
    def test_13_registro_publico_eliminado(self):
        respuesta = self.cliente.post(
            "/auth/registro",
            json=self.datos_alumno
        )
        self.assertEqual(respuesta.status_code, 404)
        with database.obtener_conexion() as conexion:
            cantidad = conexion.execute("""
                SELECT COUNT(*)
                FROM usuarios
                WHERE rol = 'alumno'
            """).fetchone()[0]
        self.assertEqual(cantidad, 0)
    def test_14_creacion_exclusiva_administrador(self):
        self.registrar_alumno()
        profesor = self.registrar_profesor()
        cabeceras_alumno = self.autenticar_alumno()
        cabeceras_profesor = self.autenticar_profesor()
        nuevos_alumnos = self.datos_alumno | {
            "correo": "nuevo@example.com",
            "nombreUsuario": "99999999"
        }
        nuevos_profesores = self.datos_profesor | {
            "correo": "docente@example.com",
            "nombreUsuario": "docente"
        }
        for cabeceras, codigo in [
            ({}, 401),
            (cabeceras_alumno, 403),
            (cabeceras_profesor, 403)
        ]:
            for ruta, datos in [
                ("/usuarios/alumnos", nuevos_alumnos),
                ("/usuarios/profesores", nuevos_profesores)
            ]:
                with self.subTest(ruta=ruta, codigo=codigo):
                    respuesta = self.cliente.post(
                        ruta,
                        json=datos,
                        headers=cabeceras
                    )
                    self.assertEqual(
                        respuesta.status_code,
                        codigo
                    )
        datos_profesor = {
            "nombre": "健太",
            "apellidos": "田中",
            "nombreUsuario": "otro_usuario",
            "correo": self.datos_profesor["correo"]
        }
        respuesta = self.cliente.put(
            f"/usuarios/{profesor['id']}",
            json=datos_profesor,
            headers=cabeceras_profesor
        )
        self.assertEqual(respuesta.status_code, 403)
        with database.obtener_conexion() as conexion:
            cantidad = conexion.execute("""
                SELECT COUNT(*) FROM usuarios
            """).fetchone()[0]
        self.assertEqual(cantidad, 3)
    def test_15_restriccion_contrasena_temporal(self):
        alumno = self.registrar_alumno()
        profesor = self.registrar_profesor()
        usuarios = [
            (alumno, self.datos_alumno),
            (profesor, self.datos_profesor)
        ]
        for usuario, datos in usuarios:
            with self.subTest(rol=usuario["rol"]):
                token = self.iniciar_sesion(
                    datos["correo"],
                    datos["contrasena"]
                )
                cabeceras = self.cabeceras(token)
                respuesta = self.cliente.get(
                    "/auth/me",
                    headers=cabeceras
                )
                self.assertEqual(respuesta.status_code, 200)
                self.assertTrue(
                    respuesta.json()["debeCambiarContrasena"]
                )
                rutas = [
                    "/clases",
                    "/tareas",
                    "/estadisticas/academicas",
                    "/juegos/kana/estadisticas",
                    "/ranking/combinado",
                    "/mensajeria/contactos",
                    f"/usuarios/{usuario['id']}"
                ]
                for ruta in rutas:
                    respuesta = self.cliente.get(
                        ruta,
                        headers=cabeceras
                    )
                    self.assertEqual(
                        respuesta.status_code,
                        403,
                        msg=ruta
                    )
                    self.assertEqual(
                        respuesta.json()["detail"],
                        "Debes cambiar tu contraseña antes de continuar"
                    )
    def test_16_cambio_contrasena_invalido(self):
        alumno = self.registrar_alumno()
        actual = self.datos_alumno["contrasena"]
        token = self.iniciar_sesion(
            self.datos_alumno["correo"],
            actual
        )
        cabeceras = self.cabeceras(token)
        seguridad_original = self.consultar_seguridad_usuario(
            alumno["id"]
        )
        casos = [
            ("incorrecta", "NuevaPersonal2026!", 400),
            (actual, actual, 400),
            (actual, "123", 422),
            (actual, " " * 8, 422),
            (actual, "a" * 129, 422)
        ]
        for anterior, nueva, codigo in casos:
            with self.subTest(codigo=codigo):
                respuesta = self.cambiar_contrasena(
                    cabeceras,
                    anterior,
                    nueva
                )
                self.assertEqual(respuesta.status_code, codigo)
        seguridad_actual = self.consultar_seguridad_usuario(
            alumno["id"]
        )
        self.assertEqual(
            seguridad_original,
            seguridad_actual
        )
        respuesta = self.cliente.get(
            "/auth/me",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertTrue(
            respuesta.json()["debeCambiarContrasena"]
        )
    def test_17_cambio_contrasena_correcto(self):
        alumno = self.registrar_alumno()
        correo = self.datos_alumno["correo"]
        anterior = self.datos_alumno["contrasena"]
        nueva = self.contrasena_personal_alumno
        primer_token = self.iniciar_sesion(correo, anterior)
        segundo_token = self.iniciar_sesion(correo, anterior)
        cabeceras_admin = self.autenticar_administrador()
        seguridad_original = self.consultar_seguridad_usuario(
            alumno["id"]
        )
        respuesta = self.cambiar_contrasena(
            self.cabeceras(primer_token),
            anterior,
            nueva
        )
        self.assertEqual(respuesta.status_code, 200)
        for token in [primer_token, segundo_token]:
            respuesta = self.cliente.get(
                "/auth/me",
                headers=self.cabeceras(token)
            )
            self.assertEqual(respuesta.status_code, 401)
        respuesta = self.cliente.get(
            "/auth/me",
            headers=cabeceras_admin
        )
        self.assertEqual(respuesta.status_code, 200)
        respuesta = self.cliente.post(
            "/auth/login",
            json={
                "correo": correo,
                "contrasena": anterior
            }
        )
        self.assertEqual(respuesta.status_code, 401)
        seguridad_actual = self.consultar_seguridad_usuario(
            alumno["id"]
        )
        self.assertEqual(
            seguridad_actual["debe_cambiar_contrasena"],
            0
        )
        self.assertNotEqual(
            seguridad_original["contrasena_hash"],
            seguridad_actual["contrasena_hash"]
        )
        self.assertTrue(
            seguridad_actual["contrasena_hash"].startswith(
                "$argon2id$"
            )
        )
        self.assertTrue(
            verificar_contrasena(
                nueva,
                seguridad_actual["contrasena_hash"]
            )
        )
        self.assertFalse(
            verificar_contrasena(
                anterior,
                seguridad_actual["contrasena_hash"]
            )
        )
        nuevo_token = self.iniciar_sesion(correo, nueva)
        cabeceras = self.cabeceras(nuevo_token)
        respuesta = self.cliente.get(
            "/auth/me",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertFalse(
            respuesta.json()["debeCambiarContrasena"]
        )
        respuesta = self.cliente.get(
            "/clases",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 200)
        with database.obtener_conexion() as conexion:
            sesiones = conexion.execute("""
                SELECT
                    token_hash,
                    fecha_revocacion
                FROM sesiones
                WHERE usuario_id = ?
            """, (alumno["id"],)).fetchall()
        self.assertEqual(len(sesiones), 3)
        activas = [
            sesion for sesion in sesiones
            if sesion["fecha_revocacion"] is None
        ]
        self.assertEqual(len(activas), 1)
        self.assertEqual(
            activas[0]["token_hash"],
            generar_hash_token(nuevo_token)
        )
    def test_18_cierre_sesion_temporal(self):
        alumno = self.registrar_alumno()
        token = self.iniciar_sesion(
            self.datos_alumno["correo"],
            self.datos_alumno["contrasena"]
        )
        cabeceras = self.cabeceras(token)
        respuesta = self.cliente.post(
            "/auth/logout",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 200)
        respuesta = self.cliente.get(
            "/auth/me",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 401)
        registro = self.consultar_seguridad_usuario(
            alumno["id"]
        )
        self.assertEqual(
            registro["debe_cambiar_contrasena"],
            1
        )
    def test_19_cambio_contrasena_no_autenticado(self):
        seguridad_original = self.consultar_seguridad_usuario(
            self.admin_id
        )
        token = self.iniciar_sesion(
            self.admin_correo,
            self.admin_contrasena
        )
        self.cliente.post(
            "/auth/logout",
            headers=self.cabeceras(token)
        )
        for cabeceras in [
            {},
            self.cabeceras("token_invalido"),
            self.cabeceras("A" * 43),
            self.cabeceras(token)
        ]:
            respuesta = self.cambiar_contrasena(
                cabeceras,
                self.admin_contrasena,
                "NuevaAdministrador2026!"
            )
            self.assertEqual(respuesta.status_code, 401)
        seguridad_actual = self.consultar_seguridad_usuario(
            self.admin_id
        )
        self.assertEqual(
            seguridad_original,
            seguridad_actual
        )
    def test_20_cambio_voluntario_contrasena(self):
        cabeceras = self.autenticar_administrador()
        nueva = "AdministradorPersonal2026!"
        respuesta = self.cambiar_contrasena(
            cabeceras,
            self.admin_contrasena,
            nueva
        )
        self.assertEqual(respuesta.status_code, 200)
        respuesta = self.cliente.get(
            "/auth/me",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 401)
        respuesta = self.cliente.post(
            "/auth/login",
            json={
                "correo": self.admin_correo,
                "contrasena": self.admin_contrasena
            }
        )
        self.assertEqual(respuesta.status_code, 401)
        nuevo_token = self.iniciar_sesion(
            self.admin_correo,
            nueva
        )
        respuesta = self.cliente.get(
            "/auth/me",
            headers=self.cabeceras(nuevo_token)
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json()["rol"],
            "administrador"
        )
        self.assertFalse(
            respuesta.json()["debeCambiarContrasena"]
        )
        respuesta = self.cliente.get(
            "/usuarios",
            headers=self.cabeceras(nuevo_token)
        )
        self.assertEqual(respuesta.status_code, 200)
if __name__ == "__main__":
    unittest.main()