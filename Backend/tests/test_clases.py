import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from uuid import uuid4
from fastapi.testclient import TestClient
import database
from main import app
from auth import generar_hash_contrasena
class TestClases(unittest.TestCase):
    def setUp(self):
        directorio = Path(
            self.enterContext(TemporaryDirectory())
        )
        self.enterContext(
            patch.object(
                database,
                "DIRECTORIO_DATOS",
                directorio
            )
        )
        self.enterContext(
            patch.object(
                database,
                "RUTA_BASE_DATOS",
                directorio / "pruebas.db"
            )
        )
        self.cliente = self.enterContext(TestClient(app))
        self.contrasena = "AiriPruebas2026!"
        self.admin_id = str(uuid4())
        self.profesor_id = str(uuid4())
        self.segundo_profesor_id = str(uuid4())
        self.alumno_id = str(uuid4())
        self.segundo_alumno_id = str(uuid4())
        self.tokens = {}
        hash_contrasena = generar_hash_contrasena(
            self.contrasena
        )
        usuarios = [
            (
                self.admin_id,
                "Administrador",
                "Prueba",
                "admin",
                "admin@example.com",
                hash_contrasena,
                "administrador"
            ),
            (
                self.profesor_id,
                "健太",
                "田中",
                "tanaka",
                "tanaka@example.com",
                hash_contrasena,
                "profesor"
            ),
            (
                self.segundo_profesor_id,
                "美咲",
                "佐藤",
                "sato",
                "sato@example.com",
                hash_contrasena,
                "profesor"
            ),
            (
                self.alumno_id,
                "Hana",
                "Suzuki",
                "12345678",
                "hana@example.com",
                hash_contrasena,
                "alumno"
            ),
            (
                self.segundo_alumno_id,
                "Yuki",
                "Yamamoto",
                "87654321",
                "yuki@example.com",
                hash_contrasena,
                "alumno"
            )
        ]
        with database.obtener_conexion() as conexion:
            conexion.executemany("""
                INSERT INTO usuarios (
                    id,
                    nombre,
                    apellidos,
                    nombre_usuario,
                    correo,
                    contrasena_hash,
                    rol
                )
                VALUES (?, ?, ?, ?, ?, ?, ?)
            """, usuarios)
    def autenticar(self, correo):
        if correo not in self.tokens:
            respuesta = self.cliente.post(
                "/auth/login",
                json={
                    "correo": correo,
                    "contrasena": self.contrasena
                }
            )
            self.assertEqual(respuesta.status_code, 200)
            self.tokens[correo] = respuesta.json()["access_token"]
        return {
            "Authorization": f"Bearer {self.tokens[correo]}"
        }
    def autenticar_administrador(self):
        return self.autenticar("admin@example.com")
    def autenticar_profesor(self):
        return self.autenticar("tanaka@example.com")
    def autenticar_segundo_profesor(self):
        return self.autenticar("sato@example.com")
    def autenticar_alumno(self):
        return self.autenticar("hana@example.com")
    def autenticar_segundo_alumno(self):
        return self.autenticar("yuki@example.com")
    def datos_clase(self, nombre="Japonés N5", profesor_id=None):
        return {
            "nombre": nombre,
            "descripcion": "Curso de iniciación al japonés",
            "profesorID": profesor_id or self.profesor_id
        }
    def crear_clase(self, nombre="Japonés N5", profesor_id=None):
        respuesta = self.cliente.post(
            "/clases",
            json=self.datos_clase(nombre, profesor_id),
            headers=self.autenticar_administrador()
        )
        self.assertEqual(respuesta.status_code, 201)
        return respuesta.json()
    def matricular_alumno(self, clase_id, alumno_id=None):
        respuesta = self.cliente.post(
            f"/clases/{clase_id}/matriculas",
            json={
                "alumnoID": alumno_id or self.alumno_id
            },
            headers=self.autenticar_administrador()
        )
        self.assertEqual(respuesta.status_code, 201)
        return respuesta.json()
    def crear_tarea_prueba(self, clase_id):
        tarea_id = str(uuid4())
        with database.obtener_conexion() as conexion:
            conexion.execute("""
                INSERT INTO tareas (
                    id,
                    clase_id,
                    titulo,
                    descripcion,
                    fecha_entrega
                )
                VALUES (?, ?, ?, ?, ?)
            """, (
                tarea_id,
                clase_id,
                "Práctica de hiragana",
                "Completar los ejercicios",
                "2099-12-31T23:59:59Z"
            ))
        return tarea_id
    def test_01_crear_clase(self):
        clase = self.crear_clase(" Japonés N5 ")
        self.assertEqual(clase["nombre"], "Japonés N5")
        self.assertEqual(
            clase["profesorID"],
            self.profesor_id
        )
        self.assertEqual(clase["profesor"], "健太 田中")
        self.assertEqual(clase["alumnosIDs"], [])
        with database.obtener_conexion() as conexion:
            registro = conexion.execute("""
                SELECT nombre, profesor_id
                FROM clases
                WHERE id = ?
            """, (clase["id"],)).fetchone()
        self.assertIsNotNone(registro)
        self.assertEqual(
            registro["nombre"],
            "Japonés N5"
        )
        self.assertEqual(
            registro["profesor_id"],
            self.profesor_id
        )
    def test_02_validaciones_clase(self):
        self.crear_clase()
        cabeceras = self.autenticar_administrador()
        casos = [
            (
                self.datos_clase("Japonés N5"),
                409
            ),
            (
                self.datos_clase("JAPONÉS N5"),
                409
            ),
            (
                self.datos_clase("Japonés N4", self.admin_id),
                400
            ),
            (
                self.datos_clase("Japonés N4", str(uuid4())),
                404
            ),
            (
                self.datos_clase(" "),
                422
            )
        ]
        for datos, codigo in casos:
            with self.subTest(codigo=codigo, nombre=datos["nombre"]):
                respuesta = self.cliente.post(
                    "/clases",
                    json=datos,
                    headers=cabeceras
                )
                self.assertEqual(
                    respuesta.status_code,
                    codigo
                )
        otra_clase = self.crear_clase(
            "Japonés N5",
            self.segundo_profesor_id
        )
        self.assertEqual(
            otra_clase["profesorID"],
            self.segundo_profesor_id
        )
    def test_03_permisos_administrativos(self):
        clase = self.crear_clase()
        ruta = f"/clases/{clase['id']}"
        for cabeceras in [
            self.autenticar_profesor(),
            self.autenticar_alumno()
        ]:
            respuesta = self.cliente.post(
                "/clases",
                json=self.datos_clase("Japonés N4"),
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
            respuesta = self.cliente.put(
                ruta,
                json=self.datos_clase("Japonés N3"),
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
            respuesta = self.cliente.delete(
                ruta,
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.get(
            ruta,
            headers=self.autenticar_administrador()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json()["nombre"],
            "Japonés N5"
        )
    def test_04_listado_clases_segun_rol(self):
        primera = self.crear_clase()
        segunda = self.crear_clase(
            "Japonés N4",
            self.segundo_profesor_id
        )
        self.matricular_alumno(primera["id"])
        casos = [
            (
                self.autenticar_administrador(),
                {primera["id"], segunda["id"]}
            ),
            (
                self.autenticar_profesor(),
                {primera["id"]}
            ),
            (
                self.autenticar_segundo_profesor(),
                {segunda["id"]}
            ),
            (
                self.autenticar_alumno(),
                {primera["id"]}
            ),
            (
                self.autenticar_segundo_alumno(),
                set()
            )
        ]
        for cabeceras, esperadas in casos:
            respuesta = self.cliente.get(
                "/clases",
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 200)
            identificadores = {
                clase["id"]
                for clase in respuesta.json()
            }
            self.assertEqual(
                identificadores,
                esperadas
            )
    def test_05_acceso_clase(self):
        clase = self.crear_clase()
        ruta = f"/clases/{clase['id']}"
        self.matricular_alumno(clase["id"])
        casos = [
            (self.autenticar_administrador(), 200),
            (self.autenticar_profesor(), 200),
            (self.autenticar_segundo_profesor(), 403),
            (self.autenticar_alumno(), 200),
            (self.autenticar_segundo_alumno(), 403),
            ({}, 401)
        ]
        for cabeceras, codigo in casos:
            respuesta = self.cliente.get(
                ruta,
                headers=cabeceras
            )
            self.assertEqual(
                respuesta.status_code,
                codigo
            )
        respuesta = self.cliente.get(
            f"/clases/{uuid4()}",
            headers=self.autenticar_administrador()
        )
        self.assertEqual(respuesta.status_code, 404)
    def test_06_actualizar_clase(self):
        clase = self.crear_clase()
        self.matricular_alumno(clase["id"])
        ruta = f"/clases/{clase['id']}"
        datos = {
            "nombre": "Japonés N5 - Iniciación",
            "descripcion": "Descripción actualizada",
            "profesorID": self.segundo_profesor_id
        }
        respuesta = self.cliente.put(
            ruta,
            json=datos,
            headers=self.autenticar_administrador()
        )
        self.assertEqual(respuesta.status_code, 200)
        actualizada = respuesta.json()
        self.assertEqual(actualizada["id"], clase["id"])
        self.assertEqual(
            actualizada["fechaCreacion"],
            clase["fechaCreacion"]
        )
        self.assertEqual(
            actualizada["nombre"],
            datos["nombre"]
        )
        self.assertEqual(
            actualizada["profesorID"],
            self.segundo_profesor_id
        )
        self.assertEqual(
            actualizada["alumnosIDs"],
            [self.alumno_id]
        )
        respuesta = self.cliente.get(
            ruta,
            headers=self.autenticar_profesor()
        )
        self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.get(
            ruta,
            headers=self.autenticar_segundo_profesor()
        )
        self.assertEqual(respuesta.status_code, 200)
    def test_07_eliminar_clase(self):
        clase = self.crear_clase()
        ruta = f"/clases/{clase['id']}"
        cabeceras = self.autenticar_administrador()
        respuesta = self.cliente.delete(
            ruta,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 204)
        self.assertEqual(respuesta.content, b"")
        respuesta = self.cliente.get(
            ruta,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 404)
        respuesta = self.cliente.delete(
            ruta,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 404)
    def test_08_proteger_clase_con_registros(self):
        clase = self.crear_clase()
        clase_id = clase["id"]
        ruta = f"/clases/{clase_id}"
        cabeceras = self.autenticar_administrador()
        self.matricular_alumno(clase_id)
        respuesta = self.cliente.delete(
            ruta,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 409)
        self.assertEqual(
            respuesta.json()["detail"],
            "No se puede eliminar una clase con alumnos matriculados"
        )
        respuesta = self.cliente.delete(
            f"{ruta}/matriculas/{self.alumno_id}",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 204)
        self.crear_tarea_prueba(clase_id)
        respuesta = self.cliente.delete(
            ruta,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 409)
        self.assertEqual(
            respuesta.json()["detail"],
            "No se puede eliminar una clase con tareas asociadas"
        )
        respuesta = self.cliente.get(
            ruta,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 200)
    def test_09_matriculas(self):
        clase = self.crear_clase()
        clase_id = clase["id"]
        ruta = f"/clases/{clase_id}/matriculas"
        ruta_alumnos = f"/clases/{clase_id}/alumnos"
        matricula = self.matricular_alumno(clase_id)
        self.assertEqual(
            matricula["alumnoID"],
            self.alumno_id
        )
        self.assertEqual(
            matricula["claseID"],
            clase_id
        )
        cabeceras = self.autenticar_administrador()
        casos = [
            (self.alumno_id, 409),
            (self.profesor_id, 400),
            (str(uuid4()), 404)
        ]
        for alumno_id, codigo in casos:
            respuesta = self.cliente.post(
                ruta,
                json={"alumnoID": alumno_id},
                headers=cabeceras
            )
            self.assertEqual(
                respuesta.status_code,
                codigo
            )
        for cabeceras in [
            self.autenticar_administrador(),
            self.autenticar_profesor()
        ]:
            respuesta = self.cliente.get(
                ruta_alumnos,
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 200)
            self.assertEqual(len(respuesta.json()), 1)
            alumno = respuesta.json()[0]
            self.assertEqual(alumno["id"], self.alumno_id)
            self.assertNotIn("correo", alumno)
            self.assertNotIn("contrasena_hash", alumno)
        for cabeceras in [
            self.autenticar_profesor(),
            self.autenticar_alumno()
        ]:
            respuesta = self.cliente.post(
                ruta,
                json={"alumnoID": self.segundo_alumno_id},
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
            respuesta = self.cliente.delete(
                f"{ruta}/{self.alumno_id}",
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
        for cabeceras in [
            self.autenticar_alumno(),
            self.autenticar_segundo_profesor()
        ]:
            respuesta = self.cliente.get(
                ruta_alumnos,
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
    def test_10_baja_alumno(self):
        clase = self.crear_clase()
        clase_id = clase["id"]
        self.matricular_alumno(clase_id)
        tarea_id = self.crear_tarea_prueba(clase_id)
        entrega_id = str(uuid4())
        with database.obtener_conexion() as conexion:
            conexion.execute("""
                INSERT INTO entregas (
                    id,
                    tarea_id,
                    alumno_id,
                    nombre_archivo,
                    contenido_archivo
                )
                VALUES (?, ?, ?, ?, ?)
            """, (
                entrega_id,
                tarea_id,
                self.alumno_id,
                "ejercicio.txt",
                b"Contenido de prueba"
            ))
        ruta = f"/clases/{clase_id}"
        ruta_matricula = f"{ruta}/matriculas/{self.alumno_id}"
        cabeceras_admin = self.autenticar_administrador()
        cabeceras_alumno = self.autenticar_alumno()
        respuesta = self.cliente.get(
            ruta,
            headers=cabeceras_alumno
        )
        self.assertEqual(respuesta.status_code, 200)
        respuesta = self.cliente.delete(
            ruta_matricula,
            headers=cabeceras_admin
        )
        self.assertEqual(respuesta.status_code, 204)
        respuesta = self.cliente.delete(
            ruta_matricula,
            headers=cabeceras_admin
        )
        self.assertEqual(respuesta.status_code, 404)
        respuesta = self.cliente.get(
            ruta,
            headers=cabeceras_alumno
        )
        self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.get(
            "/clases",
            headers=cabeceras_alumno
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(respuesta.json(), [])
        respuesta = self.cliente.get(
            "/auth/me",
            headers=cabeceras_alumno
        )
        self.assertEqual(respuesta.status_code, 200)
        with database.obtener_conexion() as conexion:
            entrega = conexion.execute("""
                SELECT id
                FROM entregas
                WHERE id = ?
            """, (entrega_id,)).fetchone()
        self.assertIsNotNone(entrega)
        self.matricular_alumno(clase_id)
        respuesta = self.cliente.get(
            ruta,
            headers=cabeceras_alumno
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertIn(
            self.alumno_id,
            respuesta.json()["alumnosIDs"]
        )
if __name__ == "__main__":
    unittest.main()