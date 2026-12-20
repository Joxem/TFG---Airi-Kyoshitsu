import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from uuid import uuid4
from fastapi.testclient import TestClient
import database
from main import app
from auth import generar_hash_contrasena
class TestTareas(unittest.TestCase):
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
        self.contrasena = "AiriPruebas2026!"
        self.admin_id = str(uuid4())
        self.profesor_id = str(uuid4())
        self.segundo_profesor_id = str(uuid4())
        self.alumno_id = str(uuid4())
        self.segundo_alumno_id = str(uuid4())
        self.tokens = {}
        self.contenido = "Ejercicios de hiragana: あ い う え お".encode("utf-8")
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
        self.clase_id = self.crear_clase(
            "Japonés N5",
            self.profesor_id
        )["id"]
        self.segunda_clase_id = self.crear_clase(
            "Japonés N4",
            self.segundo_profesor_id
        )["id"]
        self.matricular(self.clase_id, self.alumno_id)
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
    def admin(self):
        return self.autenticar("admin@example.com")
    def profesor(self):
        return self.autenticar("tanaka@example.com")
    def segundo_profesor(self):
        return self.autenticar("sato@example.com")
    def alumno(self):
        return self.autenticar("hana@example.com")
    def segundo_alumno(self):
        return self.autenticar("yuki@example.com")
    def crear_clase(self, nombre, profesor_id):
        respuesta = self.cliente.post(
            "/clases",
            json={
                "nombre": nombre,
                "descripcion": "Clase de prueba",
                "profesorID": profesor_id
            },
            headers=self.admin()
        )
        self.assertEqual(respuesta.status_code, 201)
        return respuesta.json()
    def matricular(self, clase_id, alumno_id):
        respuesta = self.cliente.post(
            f"/clases/{clase_id}/matriculas",
            json={"alumnoID": alumno_id},
            headers=self.admin()
        )
        self.assertEqual(respuesta.status_code, 201)
        return respuesta.json()
    def fecha(self, dias=0):
        return (
            datetime.now(timezone.utc)
            + timedelta(days=dias)
        ).isoformat(timespec="milliseconds").replace(
            "+00:00", "Z"
        )
    def datos_tarea(self, titulo="Práctica de hiragana"):
        return {
            "titulo": titulo,
            "descripcion": "Completar los ejercicios del silabario.",
            "fechaEntrega": self.fecha(7)
        }
    def crear_tarea(
        self,
        titulo="Práctica de hiragana",
        clase_id=None,
        cabeceras=None
    ):
        clase_id = clase_id or self.clase_id
        if cabeceras is None:
            cabeceras = self.profesor()
        respuesta = self.cliente.post(
            f"/clases/{clase_id}/tareas",
            json=self.datos_tarea(titulo),
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 201)
        return respuesta.json()
    def vencer_tarea(self, tarea_id):
        with database.obtener_conexion() as conexion:
            conexion.execute("""
                UPDATE tareas
                SET
                    fecha_publicacion = ?,
                    fecha_entrega = ?
                WHERE id = ?
            """, (
                self.fecha(-3),
                self.fecha(-1),
                tarea_id
            ))
    def archivo(self, nombre="hiragana.txt", contenido=None):
        if contenido is None:
            contenido = self.contenido
        return {
            "archivo": (
                nombre,
                contenido,
                "application/octet-stream"
            )
        }
    def subir_archivo(self, tarea_id):
        respuesta = self.cliente.put(
            f"/tareas/{tarea_id}/archivo",
            files=self.archivo(),
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 200)
        return respuesta.json()
    def entregar(self, tarea_id, cabeceras=None):
        if cabeceras is None:
            cabeceras = self.alumno()
        respuesta = self.cliente.post(
            f"/tareas/{tarea_id}/entregas",
            files=self.archivo("entrega.txt"),
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 201)
        return respuesta.json()
    def calificar(self, entrega_id, nota=8.5, comentario=None):
        respuesta = self.cliente.put(
            f"/entregas/{entrega_id}/calificacion",
            json={
                "calificacion": nota,
                "comentarioProfesor": comentario
            },
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 200)
        return respuesta.json()
    def test_01_crear_tarea(self):
        tarea = self.crear_tarea(" Práctica de hiragana ")
        self.assertEqual(
            tarea["titulo"],
            "Práctica de hiragana"
        )
        self.assertEqual(
            tarea["claseID"],
            self.clase_id
        )
        self.assertIsNone(tarea["nombreArchivo"])
        self.assertNotIn("contenidoArchivo", tarea)
        self.assertNotIn("estado", tarea)
        with database.obtener_conexion() as conexion:
            registro = conexion.execute("""
                SELECT titulo, clase_id
                FROM tareas
                WHERE id = ?
            """, (tarea["id"],)).fetchone()
        self.assertIsNotNone(registro)
        self.assertEqual(
            registro["titulo"],
            tarea["titulo"]
        )
        self.assertEqual(
            registro["clase_id"],
            self.clase_id
        )
    def test_02_validaciones_tarea(self):
        ruta = f"/clases/{self.clase_id}/tareas"
        datos = self.datos_tarea()
        casos = [
            ({"titulo": ""}, 422),
            ({"descripcion": " "}, 422),
            ({"fechaEntrega": "incorrecta"}, 422),
            ({"fechaEntrega": "2099-12-10T23:59:00"}, 422),
            ({"fechaEntrega": self.fecha(-1)}, 400),
            ({"profesorID": self.profesor_id}, 422)
        ]
        for cambios, codigo in casos:
            with self.subTest(cambios=cambios):
                respuesta = self.cliente.post(
                    ruta,
                    json=datos | cambios,
                    headers=self.profesor()
                )
                self.assertEqual(
                    respuesta.status_code,
                    codigo
                )
        respuesta = self.cliente.post(
            f"/clases/{uuid4()}/tareas",
            json=datos,
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 404)
    def test_03_permisos_publicacion(self):
        ruta = f"/clases/{self.clase_id}/tareas"
        casos = [
            (self.admin(), 403),
            (self.alumno(), 403),
            (self.segundo_profesor(), 403),
            ({}, 401)
        ]
        for cabeceras, codigo in casos:
            respuesta = self.cliente.post(
                ruta,
                json=self.datos_tarea(),
                headers=cabeceras
            )
            self.assertEqual(
                respuesta.status_code,
                codigo
            )
    def test_04_listado_tareas_segun_rol(self):
        primera = self.crear_tarea()
        segunda = self.crear_tarea(
            "Práctica de vocabulario",
            self.segunda_clase_id,
            self.segundo_profesor()
        )
        casos = [
            (
                self.admin(),
                {primera["id"], segunda["id"]}
            ),
            (
                self.profesor(),
                {primera["id"]}
            ),
            (
                self.segundo_profesor(),
                {segunda["id"]}
            ),
            (
                self.alumno(),
                {primera["id"]}
            ),
            (
                self.segundo_alumno(),
                set()
            )
        ]
        for cabeceras, esperadas in casos:
            respuesta = self.cliente.get(
                "/tareas",
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 200)
            identificadores = {
                tarea["id"]
                for tarea in respuesta.json()
            }
            self.assertEqual(
                identificadores,
                esperadas
            )
        respuesta = self.cliente.get(
            f"/clases/{self.clase_id}/tareas",
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json()[0]["estado"],
            "pendiente"
        )
        self.assertIsNone(
            respuesta.json()[0]["entrega"]
        )
    def test_05_acceso_tarea(self):
        tarea = self.crear_tarea()
        ruta = f"/tareas/{tarea['id']}"
        casos = [
            (self.admin(), 200),
            (self.profesor(), 200),
            (self.alumno(), 200),
            (self.segundo_profesor(), 403),
            (self.segundo_alumno(), 403),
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
            f"/tareas/{uuid4()}",
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 404)
        respuesta = self.cliente.get(
            f"/clases/{self.clase_id}/tareas",
            headers=self.segundo_alumno()
        )
        self.assertEqual(respuesta.status_code, 403)
    def test_06_actualizar_tarea(self):
        tarea = self.crear_tarea()
        tarea_id = tarea["id"]
        ruta = f"/tareas/{tarea_id}"
        self.subir_archivo(tarea_id)
        datos = self.datos_tarea("Hiragana - Unidad 2")
        respuesta = self.cliente.put(
            ruta,
            json=datos,
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 200)
        actualizada = respuesta.json()
        self.assertEqual(
            actualizada["id"],
            tarea_id
        )
        self.assertEqual(
            actualizada["claseID"],
            tarea["claseID"]
        )
        self.assertEqual(
            actualizada["fechaPublicacion"],
            tarea["fechaPublicacion"]
        )
        self.assertEqual(
            actualizada["nombreArchivo"],
            "hiragana.txt"
        )
        self.assertEqual(
            actualizada["titulo"],
            datos["titulo"]
        )
        for cabeceras in [
            self.admin(),
            self.alumno(),
            self.segundo_profesor()
        ]:
            respuesta = self.cliente.put(
                ruta,
                json=datos,
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.put(
            ruta,
            json=datos | {"fechaEntrega": self.fecha(-5)},
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 400)
        self.vencer_tarea(tarea_id)
        respuesta = self.cliente.get(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(
            respuesta.json()["estado"],
            "vencida"
        )
        respuesta = self.cliente.put(
            ruta,
            json=self.datos_tarea(),
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 200)
        respuesta = self.cliente.get(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(
            respuesta.json()["estado"],
            "pendiente"
        )
    def test_07_eliminacion_tarea(self):
        tarea = self.crear_tarea()
        tarea_id = tarea["id"]
        entrega = self.entregar(tarea_id)
        self.calificar(entrega["id"])
        ruta = f"/tareas/{tarea_id}"
        for cabeceras in [
            self.admin(),
            self.alumno(),
            self.segundo_profesor()
        ]:
            respuesta = self.cliente.delete(
                ruta,
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.delete(
            ruta,
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 204)
        self.assertEqual(respuesta.content, b"")
        respuesta = self.cliente.get(
            ruta,
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 404)
        with database.obtener_conexion() as conexion:
            entrega_guardada = conexion.execute("""
                SELECT id
                FROM entregas
                WHERE id = ?
            """, (entrega["id"],)).fetchone()
            clase = conexion.execute("""
                SELECT id
                FROM clases
                WHERE id = ?
            """, (self.clase_id,)).fetchone()
        self.assertIsNone(entrega_guardada)
        self.assertIsNotNone(clase)
    def test_08_archivos_tarea(self):
        tarea = self.crear_tarea()
        tarea_id = tarea["id"]
        ruta = f"/tareas/{tarea_id}/archivo"
        actualizada = self.subir_archivo(tarea_id)
        self.assertEqual(
            actualizada["nombreArchivo"],
            "hiragana.txt"
        )
        respuesta = self.cliente.get(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.content,
            self.contenido
        )
        self.assertIn(
            "attachment",
            respuesta.headers["Content-Disposition"]
        )
        nuevo_contenido = b"Nuevo contenido de prueba"
        respuesta = self.cliente.put(
            ruta,
            files=self.archivo(
                "nuevo.txt",
                nuevo_contenido
            ),
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json()["nombreArchivo"],
            "nuevo.txt"
        )
        with database.obtener_conexion() as conexion:
            archivo = conexion.execute("""
                SELECT
                    nombre_archivo,
                    contenido_archivo,
                    typeof(contenido_archivo) AS tipo
                FROM tareas
                WHERE id = ?
            """, (tarea_id,)).fetchone()
        self.assertEqual(archivo["tipo"], "blob")
        self.assertEqual(
            archivo["contenido_archivo"],
            nuevo_contenido
        )
        respuesta = self.cliente.get(
            ruta,
            headers=self.profesor()
        )
        self.assertEqual(
            respuesta.content,
            nuevo_contenido
        )
    def test_09_validaciones_archivo(self):
        tarea = self.crear_tarea()
        tarea_id = tarea["id"]
        self.subir_archivo(tarea_id)
        ruta = f"/tareas/{tarea_id}/archivo"
        casos = [
            ("vacio.txt", b"", 400),
            ("archivo.zip", b"contenido", 415),
            ("falso.pdf", b"texto", 415),
            ("falso.png", b"texto", 415),
            ("falso.jpg", b"texto", 415),
            ("invalido.txt", b"\xff\xfe", 415),
            ("binario.txt", b"texto\x00", 415),
            ("../archivo.txt", b"texto", 400),
            (
                "grande.txt",
                b"a" * (10 * 1024 * 1024 + 1),
                413
            )
        ]
        for nombre, contenido, codigo in casos:
            with self.subTest(archivo=nombre):
                respuesta = self.cliente.put(
                    ruta,
                    files=self.archivo(nombre, contenido),
                    headers=self.profesor()
                )
                self.assertEqual(
                    respuesta.status_code,
                    codigo
                )
        respuesta = self.cliente.put(
            ruta,
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 422)
        respuesta = self.cliente.get(
            ruta,
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.content,
            self.contenido
        )
    def test_10_permisos_archivos(self):
        tarea = self.crear_tarea()
        tarea_id = tarea["id"]
        ruta = f"/tareas/{tarea_id}/archivo"
        respuesta = self.cliente.get(
            ruta,
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 404)
        self.subir_archivo(tarea_id)
        for cabeceras in [
            self.admin(),
            self.alumno(),
            self.profesor()
        ]:
            respuesta = self.cliente.get(
                ruta,
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 200)
        for cabeceras in [
            self.segundo_profesor(),
            self.segundo_alumno()
        ]:
            respuesta = self.cliente.get(
                ruta,
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
        for cabeceras in [
            self.admin(),
            self.alumno(),
            self.segundo_profesor()
        ]:
            respuesta = self.cliente.put(
                ruta,
                files=self.archivo(),
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
            respuesta = self.cliente.delete(
                ruta,
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.delete(
            ruta,
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 204)
        respuesta = self.cliente.get(
            ruta,
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 404)
        respuesta = self.cliente.get(
            f"/tareas/{tarea_id}",
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertIsNone(
            respuesta.json()["nombreArchivo"]
        )
    def test_11_entregar_tarea(self):
        tarea = self.crear_tarea()
        tarea_id = tarea["id"]
        ruta = f"/tareas/{tarea_id}"
        respuesta = self.cliente.get(
            f"{ruta}/mi-entrega",
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 404)
        entrega = self.entregar(tarea_id)
        self.assertEqual(
            entrega["alumnoID"],
            self.alumno_id
        )
        self.assertEqual(
            entrega["tareaID"],
            tarea_id
        )
        self.assertIsNone(entrega["calificacion"])
        self.assertIsNone(entrega["fechaCalificacion"])
        respuesta = self.cliente.get(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json()["estado"],
            "terminada"
        )
        self.assertEqual(
            respuesta.json()["entrega"]["id"],
            entrega["id"]
        )
        respuesta = self.cliente.get(
            f"{ruta}/mi-entrega",
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json()["id"],
            entrega["id"]
        )
        self.vencer_tarea(tarea_id)
        respuesta = self.cliente.get(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(
            respuesta.json()["estado"],
            "terminada"
        )
    def test_12_restricciones_entrega(self):
        tarea = self.crear_tarea()
        tarea_id = tarea["id"]
        ruta = f"/tareas/{tarea_id}/entregas"
        for cabeceras in [
            self.admin(),
            self.profesor(),
            self.segundo_alumno()
        ]:
            respuesta = self.cliente.post(
                ruta,
                files=self.archivo(),
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.post(
            ruta,
            files=self.archivo("falso.pdf", b"texto"),
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 415)
        self.entregar(tarea_id)
        respuesta = self.cliente.post(
            ruta,
            files=self.archivo(),
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 409)
        vencida = self.crear_tarea("Tarea vencida")
        self.vencer_tarea(vencida["id"])
        respuesta = self.cliente.post(
            f"/tareas/{vencida['id']}/entregas",
            files=self.archivo(),
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 409)
        self.assertEqual(
            respuesta.json()["detail"],
            "El plazo de entrega de la tarea ha finalizado"
        )
    def test_13_acceso_entregas(self):
        tarea = self.crear_tarea()
        tarea_id = tarea["id"]
        entrega = self.entregar(tarea_id)
        self.matricular(
            self.clase_id,
            self.segundo_alumno_id
        )
        ruta = f"/entregas/{entrega['id']}/archivo"
        for cabeceras in [
            self.profesor(),
            self.alumno()
        ]:
            respuesta = self.cliente.get(
                ruta,
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 200)
            self.assertEqual(
                respuesta.content,
                self.contenido
            )
        for cabeceras in [
            self.admin(),
            self.segundo_profesor(),
            self.segundo_alumno()
        ]:
            respuesta = self.cliente.get(
                ruta,
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.get(
            f"/tareas/{tarea_id}/entregas",
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(len(respuesta.json()), 1)
        self.assertEqual(
            respuesta.json()[0]["nombreAlumno"],
            "Hana Suzuki"
        )
        for cabeceras in [
            self.admin(),
            self.alumno(),
            self.segundo_profesor()
        ]:
            respuesta = self.cliente.get(
                f"/tareas/{tarea_id}/entregas",
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.get(
            f"/tareas/{tarea_id}",
            headers=self.segundo_alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertIsNone(
            respuesta.json()["entrega"]
        )
        respuesta = self.cliente.delete(
            f"/clases/{self.clase_id}/matriculas/{self.alumno_id}",
            headers=self.admin()
        )
        self.assertEqual(respuesta.status_code, 204)
        respuesta = self.cliente.get(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.get(
            ruta,
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 200)
    def test_14_calificar_entrega(self):
        tarea = self.crear_tarea()
        entrega = self.entregar(tarea["id"])
        entrega_id = entrega["id"]
        calificada = self.calificar(
            entrega_id,
            8.25,
            " Muy buen trabajo. "
        )
        self.assertEqual(
            calificada["calificacion"],
            8.3
        )
        self.assertEqual(
            calificada["comentarioProfesor"],
            "Muy buen trabajo."
        )
        self.assertIsNotNone(
            calificada["fechaCalificacion"]
        )
        self.assertEqual(
            calificada["fechaEntrega"],
            entrega["fechaEntrega"]
        )
        self.assertEqual(
            calificada["nombreArchivo"],
            entrega["nombreArchivo"]
        )
        ruta = f"/entregas/{entrega_id}/calificacion"
        casos = [
            {"calificacion": -1},
            {"calificacion": 11},
            {"comentarioProfesor": "Sin nota"},
            {
                "calificacion": 8,
                "comentarioProfesor": "a" * 2001
            },
            {
                "calificacion": 8,
                "alumnoID": self.alumno_id
            }
        ]
        for datos in casos:
            respuesta = self.cliente.put(
                ruta,
                json=datos,
                headers=self.profesor()
            )
            self.assertEqual(respuesta.status_code, 422)
        for nota in [0, 10, 8.5]:
            resultado = self.calificar(
                entrega_id,
                nota
            )
            self.assertEqual(
                resultado["calificacion"],
                nota
            )
            self.assertIsNone(
                resultado["comentarioProfesor"]
            )
        respuesta = self.cliente.get(
            f"/tareas/{tarea['id']}/mi-entrega",
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json()["calificacion"],
            8.5
        )
    def test_15_permisos_calificaciones(self):
        tarea = self.crear_tarea()
        entrega = self.entregar(tarea["id"])
        self.calificar(entrega["id"], 8.5)
        ruta = f"/entregas/{entrega['id']}/calificacion"
        casos = [
            (self.admin(), 403),
            (self.alumno(), 403),
            (self.segundo_profesor(), 403),
            ({}, 401)
        ]
        for cabeceras, codigo in casos:
            respuesta = self.cliente.put(
                ruta,
                json={"calificacion": 10},
                headers=cabeceras
            )
            self.assertEqual(
                respuesta.status_code,
                codigo
            )
        respuesta = self.cliente.get(
            f"/tareas/{tarea['id']}/mi-entrega",
            headers=self.alumno()
        )
        self.assertEqual(
            respuesta.json()["calificacion"],
            8.5
        )
        respuesta = self.cliente.put(
            f"/entregas/{uuid4()}/calificacion",
            json={"calificacion": 8},
            headers=self.profesor()
        )
        self.assertEqual(respuesta.status_code, 404)
    def test_16_estadisticas_academicas(self):
        ruta = "/estadisticas/academicas"
        respuesta = self.cliente.get(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json()["cursosMatriculados"],
            1
        )
        self.assertEqual(
            respuesta.json()["tareasTotales"],
            0
        )
        self.assertIsNone(
            respuesta.json()["notaMedia"]
        )
        primera = self.crear_tarea("Hiragana")
        segunda = self.crear_tarea("Katakana")
        tercera = self.crear_tarea("Vocabulario")
        self.crear_tarea("Gramática")
        quinta = self.crear_tarea("Comprensión lectora")
        self.crear_tarea(
            "Tarea de otra clase",
            self.segunda_clase_id,
            self.segundo_profesor()
        )
        self.vencer_tarea(quinta["id"])
        entrega1 = self.entregar(primera["id"])
        entrega2 = self.entregar(segunda["id"])
        self.entregar(tercera["id"])
        self.calificar(entrega1["id"], 8.5)
        self.calificar(entrega2["id"], 0)
        respuesta = self.cliente.get(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json(),
            {
                "cursosMatriculados": 1,
                "tareasTotales": 5,
                "tareasCompletadas": 3,
                "tareasPendientes": 1,
                "tareasVencidas": 1,
                "tareasCalificadas": 2,
                "notaMedia": 4.25
            }
        )
        respuesta = self.cliente.get(
            ruta,
            headers=self.segundo_alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json(),
            {
                "cursosMatriculados": 0,
                "tareasTotales": 0,
                "tareasCompletadas": 0,
                "tareasPendientes": 0,
                "tareasVencidas": 0,
                "tareasCalificadas": 0,
                "notaMedia": None
            }
        )
        for cabeceras, codigo in [
            (self.admin(), 403),
            (self.profesor(), 403),
            ({}, 401)
        ]:
            respuesta = self.cliente.get(
                ruta,
                headers=cabeceras
            )
            self.assertEqual(
                respuesta.status_code,
                codigo
            )
        respuesta = self.cliente.delete(
            f"/clases/{self.clase_id}/matriculas/{self.alumno_id}",
            headers=self.admin()
        )
        self.assertEqual(respuesta.status_code, 204)
        respuesta = self.cliente.get(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(
            respuesta.json()["tareasTotales"],
            0
        )
        self.assertIsNone(
            respuesta.json()["notaMedia"]
        )
    def test_17_estadisticas_clase_agregadas(self):
        ruta = f"/estadisticas/clases/{self.clase_id}"
        for cabeceras, codigo in [(self.admin(), 200), (self.profesor(), 200),
                                  (self.segundo_profesor(), 403), (self.alumno(), 403), ({}, 401)]:
            respuesta = self.cliente.get(ruta, headers=cabeceras)
            self.assertEqual(respuesta.status_code, codigo)
            if codigo == 200:
                self.assertEqual(respuesta.json(), {"claseID": self.clase_id, "tareas": []})
        tarea = self.crear_tarea("Estadísticas")
        vacia = self.crear_tarea("Sin entregas")
        entrega = self.entregar(tarea["id"])
        self.calificar(entrega["id"], 0)
        for cabeceras in (self.profesor(), self.admin()):
            respuesta = self.cliente.get(ruta, headers=cabeceras)
            self.assertEqual(respuesta.status_code, 200)
            self.assertEqual(respuesta.headers["Cache-Control"], "no-store")
            self.assertEqual({x["tareaID"]: x for x in respuesta.json()["tareas"]}, {
                tarea["id"]: {"tareaID": tarea["id"], "entregas": 1,
                             "calificadas": 1, "entregasMatriculados": 1},
                vacia["id"]: {"tareaID": vacia["id"], "entregas": 0,
                             "calificadas": 0, "entregasMatriculados": 0}
            })
        baja = self.cliente.delete(f"/clases/{self.clase_id}/matriculas/{self.alumno_id}", headers=self.admin())
        self.assertEqual(baja.status_code, 204)
        resultado = self.cliente.get(ruta, headers=self.admin()).json()
        fila = next(x for x in resultado["tareas"] if x["tareaID"] == tarea["id"])
        self.assertEqual((fila["entregas"], fila["calificadas"], fila["entregasMatriculados"]), (1, 1, 0))
        self.matricular(self.clase_id, self.alumno_id)
        resultado = self.cliente.get(ruta, headers=self.profesor()).json()
        fila = next(x for x in resultado["tareas"] if x["tareaID"] == tarea["id"])
        self.assertEqual(fila["entregasMatriculados"], 1)
        self.assertEqual(self.cliente.get(f"/estadisticas/clases/{uuid4()}", headers=self.admin()).status_code, 404)
        self.assertEqual(self.cliente.get(f"/estadisticas/clases/{self.segunda_clase_id}", headers=self.profesor()).status_code, 403)

    def test_18_estadisticas_alumno_administracion(self):
        ruta = f"/estadisticas/academicas/alumnos/{self.alumno_id}"
        primera = self.crear_tarea("Hiragana")
        segunda = self.crear_tarea("Katakana")
        vencida = self.crear_tarea("Vocabulario")
        self.vencer_tarea(vencida["id"])
        entrega = self.entregar(primera["id"])
        self.calificar(entrega["id"], 8)
        self.crear_tarea("Otra clase", self.segunda_clase_id, self.segundo_profesor())
        propia = self.cliente.get("/estadisticas/academicas", headers=self.alumno())
        consulta = self.cliente.get(ruta, headers=self.admin())
        self.assertEqual(consulta.status_code, 200)
        self.assertEqual(consulta.headers["Cache-Control"], "no-store")
        self.assertEqual(consulta.json(), propia.json())
        self.assertEqual(consulta.json(), {
            "cursosMatriculados": 1, "tareasTotales": 3,
            "tareasCompletadas": 1, "tareasPendientes": 1,
            "tareasVencidas": 1, "tareasCalificadas": 1, "notaMedia": 8.0
        })
        sin_matricula = self.cliente.get(
            f"/estadisticas/academicas/alumnos/{self.segundo_alumno_id}",
            headers=self.admin()
        )
        self.assertEqual(sin_matricula.status_code, 200)
        self.assertEqual(sin_matricula.json()["cursosMatriculados"], 0)
        self.assertEqual(sin_matricula.json()["tareasTotales"], 0)
        self.assertIsNone(sin_matricula.json()["notaMedia"])
        self.calificar(entrega["id"], 0)
        self.assertEqual(self.cliente.get(ruta, headers=self.admin()).json()["notaMedia"], 0)
        baja = self.cliente.delete(
            f"/clases/{self.clase_id}/matriculas/{self.alumno_id}", headers=self.admin()
        )
        self.assertEqual(baja.status_code, 204)
        self.assertEqual(self.cliente.get(ruta, headers=self.admin()).json()["tareasTotales"], 0)

    def test_19_permisos_estadisticas_alumno_administracion(self):
        ruta = f"/estadisticas/academicas/alumnos/{self.alumno_id}"
        for cabeceras, codigo in [(self.alumno(), 403), (self.segundo_alumno(), 403),
                                  (self.profesor(), 403), (self.segundo_profesor(), 403), ({}, 401)]:
            with self.subTest(codigo=codigo, cabeceras=bool(cabeceras)):
                self.assertEqual(self.cliente.get(ruta, headers=cabeceras).status_code, codigo)
        for identificador in (self.profesor_id, self.admin_id, str(uuid4())):
            self.assertEqual(self.cliente.get(
                f"/estadisticas/academicas/alumnos/{identificador}", headers=self.admin()
            ).status_code, 404)

if __name__ == "__main__":
    unittest.main()