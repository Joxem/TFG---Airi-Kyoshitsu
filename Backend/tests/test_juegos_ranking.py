import sqlite3
import unittest
from concurrent.futures import ThreadPoolExecutor
from dataclasses import replace
from datetime import datetime, timedelta, timezone
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from uuid import UUID, uuid4
from fastapi.testclient import TestClient
import database
from main import app
from auth import generar_hash_contrasena
from datos_kana import (
    obtener_kana,
    obtener_romaji,
    buscar_kana,
    comprobar_catalogo
)
from motor_kana import (
    crear_partida,
    responder_pregunta,
    ErrorPartida
)
from schemas_juegos import ResponderPreguntaKana
from routers.tareas import fecha_sql
from routers.ranking import calcular_puntuacion_combinada
class TestJuegosRanking(unittest.TestCase):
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
        self.ahora = datetime.now(timezone.utc)
        self.contrasena = "AiriPruebas2026!"
        self.tokens = {}
        self.ruta_partidas = "/juegos/kana/partidas"
        self.ruta_estadisticas = "/juegos/kana/estadisticas"
        self.admin_id = str(uuid4())
        self.profesor_id = str(uuid4())
        self.segundo_profesor_id = str(uuid4())
        self.hana_id = str(uuid4())
        self.yuki_id = str(uuid4())
        self.sakura_id = str(uuid4())
        self.aoi_id = str(uuid4())
        self.ren_id = str(uuid4())
        self.clase_id = str(uuid4())
        self.segunda_clase_id = str(uuid4())
        hash_contrasena = generar_hash_contrasena(
            self.contrasena
        )
        usuarios = [
            (self.admin_id, "Admin", "Prueba", "admin", "administrador"),
            (self.profesor_id, "Kenta", "Tanaka", "tanaka", "profesor"),
            (self.segundo_profesor_id, "Misaki", "Sato", "sato", "profesor"),
            (self.hana_id, "Hana", "Suzuki", "10000001", "alumno"),
            (self.yuki_id, "Yuki", "Yamamoto", "10000002", "alumno"),
            (self.sakura_id, "Sakura", "Tanaka", "10000003", "alumno"),
            (self.aoi_id, "Aoi", "Nakamura", "10000004", "alumno"),
            (self.ren_id, "Ren", "Kobayashi", "10000005", "alumno")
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
            """, [
                (
                    identificador,
                    nombre,
                    apellidos,
                    nombre_usuario,
                    f"{nombre.lower()}@example.com",
                    hash_contrasena,
                    rol
                )
                for identificador, nombre, apellidos, nombre_usuario, rol
                in usuarios
            ])
            conexion.executemany("""
                INSERT INTO clases (
                    id,
                    profesor_id,
                    nombre,
                    descripcion,
                    fecha_creacion
                )
                VALUES (?, ?, ?, ?, ?)
            """, [
                (
                    self.clase_id,
                    self.profesor_id,
                    "Japonés N5",
                    "Clase de prueba",
                    self.fecha(-30)
                ),
                (
                    self.segunda_clase_id,
                    self.segundo_profesor_id,
                    "Japonés N4",
                    "Segunda clase de prueba",
                    self.fecha(-30)
                )
            ])
            conexion.executemany("""
                INSERT INTO matriculas (
                    alumno_id,
                    clase_id,
                    fecha_matricula
                )
                VALUES (?, ?, ?)
            """, [
                (self.hana_id, self.clase_id, self.fecha(-10)),
                (self.yuki_id, self.clase_id, self.fecha(-10)),
                (self.sakura_id, self.clase_id, self.fecha(-10)),
                (self.aoi_id, self.clase_id, self.fecha(-10)),
                (self.ren_id, self.segunda_clase_id, self.fecha(-10))
            ])
    def fecha(self, dias=0):
        return fecha_sql(
            self.ahora + timedelta(days=dias)
        )
    def autenticar(self, nombre):
        correo = f"{nombre}@example.com"
        if correo not in self.tokens:
            respuesta = self.cliente.post(
                "/auth/login",
                json={
                    "correo": correo,
                    "contrasena": self.contrasena
                }
            )
            self.assertEqual(
                respuesta.status_code,
                200,
                respuesta.text
            )
            self.tokens[correo] = respuesta.json()["access_token"]
        return {
            "Authorization": f"Bearer {self.tokens[correo]}"
        }
    def alumno(self):
        return self.autenticar("hana")
    def profesor(self):
        return self.autenticar("kenta")
    def admin(self):
        return self.autenticar("admin")
    def iniciar_partida(self, modalidad="mixto", cabeceras=None):
        if cabeceras is None:
            cabeceras = self.alumno()
        respuesta = self.cliente.post(
            self.ruta_partidas,
            json={"modalidad": modalidad},
            headers=cabeceras
        )
        self.assertEqual(
            respuesta.status_code,
            201,
            respuesta.text
        )
        return respuesta.json()
    def datos_respuesta(self, pregunta, correcta=True):
        kana = buscar_kana(pregunta["caracter"])
        self.assertIsNotNone(kana)
        respuesta = kana.romaji
        if not correcta:
            respuesta = next(
                opcion
                for opcion in pregunta["opciones"]
                if opcion != kana.romaji
            )
        return {
            "preguntaID": pregunta["id"],
            "respuesta": respuesta
        }
    def responder(self, partida_id, pregunta, correcta=True, cabeceras=None):
        if cabeceras is None:
            cabeceras = self.alumno()
        respuesta = self.cliente.post(
            f"{self.ruta_partidas}/{partida_id}/respuestas",
            json=self.datos_respuesta(pregunta, correcta),
            headers=cabeceras
        )
        self.assertEqual(
            respuesta.status_code,
            200,
            respuesta.text
        )
        return respuesta.json()
    def completar_partida(self, aciertos=8, modalidad="mixto", cabeceras=None):
        if cabeceras is None:
            cabeceras = self.alumno()
        partida = self.iniciar_partida(modalidad, cabeceras)
        pregunta = partida["pregunta"]
        for numero in range(10):
            resultado = self.responder(
                partida["id"],
                pregunta,
                numero < aciertos,
                cabeceras
            )
            pregunta = resultado["siguientePregunta"]
        self.assertTrue(resultado["finalizada"])
        self.assertIsNone(pregunta)
        return resultado["registro"]
    def contar_partidas(self):
        with database.obtener_conexion() as conexion:
            return conexion.execute("""
                SELECT COUNT(*) AS cantidad
                FROM partidas
            """).fetchone()["cantidad"]
    def insertar_partida(
        self,
        alumno_id,
        puntos,
        modalidad="mixto",
        dias=0
    ):
        identificador = str(uuid4())
        aciertos = puntos // 10
        with database.obtener_conexion() as conexion:
            conexion.execute("""
                INSERT INTO partidas (
                    id,
                    alumno_id,
                    modalidad,
                    fecha,
                    aciertos,
                    errores,
                    puntos
                )
                VALUES (?, ?, ?, ?, ?, ?, ?)
            """, (
                identificador,
                alumno_id,
                modalidad,
                self.fecha(dias),
                aciertos,
                10 - aciertos,
                puntos
            ))
        return identificador
    def insertar_tarea(
        self,
        titulo,
        publicacion=-5,
        vencimiento=5,
        clase_id=None
    ):
        identificador = str(uuid4())
        clase_id = clase_id or self.clase_id
        with database.obtener_conexion() as conexion:
            conexion.execute("""
                INSERT INTO tareas (
                    id,
                    clase_id,
                    titulo,
                    descripcion,
                    fecha_publicacion,
                    fecha_entrega
                )
                VALUES (?, ?, ?, ?, ?, ?)
            """, (
                identificador,
                clase_id,
                titulo,
                "Tarea de prueba",
                self.fecha(publicacion),
                self.fecha(vencimiento)
            ))
        return identificador
    def insertar_entrega(
        self,
        tarea_id,
        alumno_id,
        nota=None
    ):
        identificador = str(uuid4())
        with database.obtener_conexion() as conexion:
            conexion.execute("""
                INSERT INTO entregas (
                    id,
                    tarea_id,
                    alumno_id,
                    fecha_entrega,
                    nombre_archivo,
                    contenido_archivo,
                    calificacion,
                    comentario_profesor,
                    fecha_calificacion
                )
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, (
                identificador,
                tarea_id,
                alumno_id,
                self.fecha(-2),
                "ejercicio.txt",
                b"Contenido de prueba",
                nota,
                None,
                self.fecha(-1) if nota is not None else None
            ))
        return identificador
    def obtener_ranking(
        self,
        tipo,
        cabeceras=None,
        clase_id=None
    ):
        if cabeceras is None:
            cabeceras = self.alumno()
        parametros = (
            {"clase_id": clase_id}
            if clase_id is not None
            else {}
        )
        respuesta = self.cliente.get(
            f"/ranking/{tipo}",
            params=parametros,
            headers=cabeceras
        )
        self.assertEqual(
            respuesta.status_code,
            200,
            respuesta.text
        )
        return respuesta.json()
    def entradas_por_alumno(self, ranking):
        return {
            entrada["alumnoID"]: entrada
            for entrada in ranking["entradas"]
        }
    def preparar_ranking(self):
        tarea = self.insertar_tarea("Hiragana")
        self.insertar_entrega(tarea, self.hana_id, 8.5)
        self.insertar_entrega(tarea, self.yuki_id, 8.5)
        self.insertar_entrega(tarea, self.sakura_id, 0)
        self.insertar_partida(self.hana_id, 80, dias=-2)
        self.insertar_partida(self.hana_id, 60, dias=-1)
        self.insertar_partida(self.yuki_id, 70)
        self.insertar_partida(self.aoi_id, 100)
    def test_01_catalogo_kana(self):
        self.assertTrue(comprobar_catalogo())
        self.assertEqual(len(obtener_kana("hiragana")), 46)
        self.assertEqual(len(obtener_kana("katakana")), 46)
        self.assertEqual(len(obtener_kana("mixto")), 92)
        self.assertEqual(len(obtener_romaji("mixto")), 46)
        self.assertEqual(buscar_kana("し").romaji, "shi")
        self.assertEqual(buscar_kana("チ").romaji, "chi")
        self.assertEqual(buscar_kana("ツ").romaji, "tsu")
        self.assertEqual(buscar_kana("ふ").romaji, "fu")
        self.assertEqual(buscar_kana("を").romaji, "wo")
        self.assertIsNone(buscar_kana("漢"))
        with self.assertRaises(ValueError):
            obtener_kana("kanji")
    def test_02_generacion_partidas(self):
        for modalidad in ["hiragana", "katakana", "mixto"]:
            with self.subTest(modalidad=modalidad):
                partida = crear_partida(
                    UUID(self.hana_id),
                    modalidad
                )
                self.assertEqual(len(partida.preguntas), 10)
                self.assertEqual(
                    len({
                        p.kana.caracter
                        for p in partida.preguntas
                    }),
                    10
                )
                for pregunta in partida.preguntas:
                    self.assertEqual(len(pregunta.opciones), 4)
                    self.assertEqual(len(set(pregunta.opciones)), 4)
                    self.assertEqual(
                        pregunta.opciones.count(
                            pregunta.respuesta_correcta
                        ),
                        1
                    )
                    if modalidad != "mixto":
                        self.assertEqual(
                            pregunta.kana.silabario,
                            modalidad
                        )
                publica = partida.respuesta_publica().model_dump()
                self.assertNotIn("preguntas", publica)
                self.assertNotIn("romaji", publica["pregunta"])
                self.assertNotIn("respuestaCorrecta", publica["pregunta"])
    def test_03_validaciones_motor(self):
        partida = crear_partida(
            UUID(self.hana_id),
            "hiragana"
        )
        pregunta = partida.pregunta_actual
        with self.assertRaises(ErrorPartida):
            partida.generar_registro()
        with self.assertRaises(ErrorPartida):
            responder_pregunta(
                partida,
                ResponderPreguntaKana(
                    preguntaID=uuid4(),
                    respuesta=pregunta.respuesta_correcta
                )
            )
        with self.assertRaises(ErrorPartida):
            responder_pregunta(
                partida,
                ResponderPreguntaKana(
                    preguntaID=pregunta.id,
                    respuesta="zzzz"
                )
            )
        datos = ResponderPreguntaKana(
            preguntaID=pregunta.id,
            respuesta=pregunta.respuesta_correcta
        )
        actualizada, resultado = responder_pregunta(partida, datos)
        self.assertEqual(partida.puntos, 0)
        self.assertEqual(actualizada.puntos, 10)
        self.assertTrue(resultado.correcta)
        with self.assertRaises(ErrorPartida):
            responder_pregunta(actualizada, datos)
    def test_04_permisos_inicio(self):
        casos = [
            (self.profesor(), 403),
            (self.admin(), 403),
            ({}, 401)
        ]
        for cabeceras, codigo in casos:
            respuesta = self.cliente.post(
                self.ruta_partidas,
                json={"modalidad": "mixto"},
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, codigo)
        datos_invalidos = [
            {"modalidad": "kanji"},
            {"modalidad": "mixto", "puntos": 100},
            {"modalidad": "mixto", "alumnoID": self.yuki_id},
            {}
        ]
        for datos in datos_invalidos:
            respuesta = self.cliente.post(
                self.ruta_partidas,
                json=datos,
                headers=self.alumno()
            )
            self.assertEqual(respuesta.status_code, 422)
        self.assertEqual(self.contar_partidas(), 0)
    def test_05_partida_activa(self):
        ruta = f"{self.ruta_partidas}/activa"
        respuesta = self.cliente.get(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 404)
        partida = self.iniciar_partida()
        self.assertEqual(partida["puntos"], 0)
        self.assertEqual(partida["numeroPreguntas"], 10)
        self.assertEqual(partida["pregunta"]["numeroPregunta"], 1)
        respuesta = self.cliente.post(
            self.ruta_partidas,
            json={"modalidad": "katakana"},
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 409)
        respuesta = self.cliente.get(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(respuesta.json(), partida)
        self.assertEqual(self.contar_partidas(), 0)
    def test_06_restricciones_respuestas(self):
        partida = self.iniciar_partida()
        pregunta = partida["pregunta"]
        ruta = f"{self.ruta_partidas}/{partida['id']}/respuestas"
        datos = self.datos_respuesta(pregunta)
        casos = [
            (datos | {"preguntaID": str(uuid4())}, 409),
            (datos | {"respuesta": "zzzz"}, 409),
            (datos | {"puntos": 100}, 422),
            (datos | {"aciertos": 10}, 422),
            (datos | {"preguntaID": "incorrecto"}, 422),
            (datos | {"respuesta": ""}, 422)
        ]
        for peticion, codigo in casos:
            respuesta = self.cliente.post(
                ruta,
                json=peticion,
                headers=self.alumno()
            )
            self.assertEqual(respuesta.status_code, codigo)
        resultado = self.responder(
            partida["id"],
            pregunta
        )
        self.assertEqual(resultado["puntos"], 10)
        respuesta = self.cliente.post(
            ruta,
            json=datos,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 409)
        respuesta = self.cliente.get(
            f"{self.ruta_partidas}/activa",
            headers=self.alumno()
        )
        self.assertEqual(respuesta.json()["puntos"], 10)
        self.assertEqual(
            respuesta.json()["pregunta"]["numeroPregunta"],
            2
        )
    def test_07_finalizar_partida(self):
        registro = self.completar_partida(8)
        self.assertEqual(registro["alumnoID"], self.hana_id)
        self.assertEqual(registro["aciertos"], 8)
        self.assertEqual(registro["errores"], 2)
        self.assertEqual(registro["puntos"], 80)
        self.assertEqual(self.contar_partidas(), 1)
        respuesta = self.cliente.get(
            f"{self.ruta_partidas}/activa",
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 404)
        ruta = f"{self.ruta_partidas}/{registro['id']}"
        respuesta = self.cliente.get(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(respuesta.json()["puntos"], 80)
        respuesta = self.cliente.delete(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 404)
        respuesta = self.cliente.post(
            f"{ruta}/respuestas",
            json={
                "preguntaID": str(uuid4()),
                "respuesta": "a"
            },
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 404)
        self.assertEqual(self.contar_partidas(), 1)
    def test_08_abandonar_partida(self):
        partida = self.iniciar_partida("hiragana")
        self.responder(partida["id"], partida["pregunta"])
        ruta = f"{self.ruta_partidas}/{partida['id']}"
        respuesta = self.cliente.delete(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 204)
        self.assertEqual(respuesta.content, b"")
        respuesta = self.cliente.get(
            ruta,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 404)
        self.assertEqual(self.contar_partidas(), 0)
        nueva = self.iniciar_partida("katakana")
        self.assertNotEqual(nueva["id"], partida["id"])
    def test_09_privacidad_partidas(self):
        partida = self.iniciar_partida()
        yuki = self.autenticar("yuki")
        ruta = f"{self.ruta_partidas}/{partida['id']}"
        respuesta = self.cliente.post(
            f"{ruta}/respuestas",
            json=self.datos_respuesta(partida["pregunta"]),
            headers=yuki
        )
        self.assertEqual(respuesta.status_code, 404)
        respuesta = self.cliente.delete(
            ruta,
            headers=yuki
        )
        self.assertEqual(respuesta.status_code, 404)
        respuesta = self.cliente.get(
            f"{self.ruta_partidas}/activa",
            headers=yuki
        )
        self.assertEqual(respuesta.status_code, 404)
        segunda = self.iniciar_partida("katakana", yuki)
        self.assertNotEqual(segunda["id"], partida["id"])
        registro_id = self.insertar_partida(self.hana_id, 80)
        respuesta = self.cliente.get(
            f"{self.ruta_partidas}/{registro_id}",
            headers=yuki
        )
        self.assertEqual(respuesta.status_code, 404)
        respuesta = self.cliente.get(
            self.ruta_partidas,
            headers=yuki
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(respuesta.json(), [])
    def test_10_caducidad_partidas(self):
        partida = self.iniciar_partida()
        gestor = app.state.gestor_kana
        alumno_id = UUID(self.hana_id)
        with gestor.bloqueo:
            original = gestor.partidas[alumno_id]
            gestor.partidas[alumno_id] = replace(
                original,
                fecha_inicio=(
                    datetime.now(timezone.utc)
                    - timedelta(minutes=31)
                )
            )
        respuesta = self.cliente.post(
            f"{self.ruta_partidas}/{partida['id']}/respuestas",
            json=self.datos_respuesta(partida["pregunta"]),
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 404)
        respuesta = self.cliente.get(
            f"{self.ruta_partidas}/activa",
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 404)
        self.assertEqual(self.contar_partidas(), 0)
        nueva = self.iniciar_partida()
        self.assertNotEqual(nueva["id"], partida["id"])
    def test_11_concurrencia_respuestas(self):
        partida = self.iniciar_partida()
        pregunta = partida["pregunta"]
        for numero in range(9):
            resultado = self.responder(
                partida["id"],
                pregunta
            )
            pregunta = resultado["siguientePregunta"]
        cabeceras = self.alumno()
        ruta = f"{self.ruta_partidas}/{partida['id']}/respuestas"
        datos = self.datos_respuesta(pregunta)
        def enviar():
            return self.cliente.post(
                ruta,
                json=datos,
                headers=cabeceras
            )
        with ThreadPoolExecutor(max_workers=2) as ejecutor:
            primera = ejecutor.submit(enviar)
            segunda = ejecutor.submit(enviar)
            respuestas = [primera.result(), segunda.result()]
        codigos = sorted(
            respuesta.status_code
            for respuesta in respuestas
        )
        self.assertEqual(codigos, [200, 404])
        correcta = next(
            respuesta
            for respuesta in respuestas
            if respuesta.status_code == 200
        )
        self.assertEqual(correcta.json()["registro"]["puntos"], 100)
        self.assertEqual(self.contar_partidas(), 1)
    def test_12_historial_partidas(self):
        antigua = self.insertar_partida(
            self.hana_id, 80, "mixto", -3
        )
        intermedia = self.insertar_partida(
            self.hana_id, 60, "hiragana", -2
        )
        reciente = self.insertar_partida(
            self.hana_id, 100, "katakana", -1
        )
        self.insertar_partida(self.yuki_id, 90)
        respuesta = self.cliente.get(
            self.ruta_partidas,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            [p["id"] for p in respuesta.json()],
            [reciente, intermedia, antigua]
        )
        respuesta = self.cliente.get(
            self.ruta_partidas,
            params={"modalidad": "hiragana"},
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            [p["id"] for p in respuesta.json()],
            [intermedia]
        )
        respuesta = self.cliente.get(
            self.ruta_partidas,
            params={"limite": 1, "desplazamiento": 1},
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            [p["id"] for p in respuesta.json()],
            [intermedia]
        )
        for parametros in [
            {"limite": 0},
            {"limite": 101},
            {"desplazamiento": -1},
            {"modalidad": "kanji"}
        ]:
            respuesta = self.cliente.get(
                self.ruta_partidas,
                params=parametros,
                headers=self.alumno()
            )
            self.assertEqual(respuesta.status_code, 422)
    def test_13_estadisticas_juegos(self):
        respuesta = self.cliente.get(
            self.ruta_estadisticas,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json(),
            {
                "numeroPartidas": 0,
                "puntosAcumulados": 0,
                "mejorPuntuacion": 0,
                "puntuacionMedia": 0.0,
                "aciertosTotales": 0,
                "erroresTotales": 0,
                "porcentajeAciertos": 0.0
            }
        )
        self.insertar_partida(self.hana_id, 80)
        self.insertar_partida(self.hana_id, 60)
        self.insertar_partida(self.yuki_id, 100)
        respuesta = self.cliente.get(
            self.ruta_estadisticas,
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json(),
            {
                "numeroPartidas": 2,
                "puntosAcumulados": 140,
                "mejorPuntuacion": 80,
                "puntuacionMedia": 70.0,
                "aciertosTotales": 14,
                "erroresTotales": 6,
                "porcentajeAciertos": 70.0
            }
        )
        self.insertar_partida(self.sakura_id, 0)
        respuesta = self.cliente.get(
            self.ruta_estadisticas,
            headers=self.autenticar("sakura")
        )
        self.assertEqual(respuesta.json()["numeroPartidas"], 1)
        self.assertEqual(respuesta.json()["erroresTotales"], 10)
        self.assertEqual(respuesta.json()["puntuacionMedia"], 0)
        for ruta in [self.ruta_partidas, self.ruta_estadisticas]:
            for cabeceras, codigo in [
                (self.profesor(), 403),
                (self.admin(), 403),
                ({}, 401)
            ]:
                respuesta = self.cliente.get(
                    ruta,
                    headers=cabeceras
                )
                self.assertEqual(respuesta.status_code, codigo)
    def test_14_elegibilidad_academica(self):
        primera = self.insertar_tarea("Hiragana")
        segunda = self.insertar_tarea("Katakana")
        tercera = self.insertar_tarea("Sin calificar")
        self.insertar_tarea(
            "Vencida elegible",
            publicacion=-5,
            vencimiento=-1
        )
        self.insertar_tarea("Pendiente")
        self.insertar_tarea(
            "Anterior a la matrícula",
            publicacion=-20,
            vencimiento=-15
        )
        self.insertar_entrega(primera, self.hana_id, 8.5)
        self.insertar_entrega(segunda, self.hana_id, 9.5)
        self.insertar_entrega(tercera, self.hana_id)
        ranking = self.obtener_ranking("academico")
        hana = self.entradas_por_alumno(ranking)[self.hana_id]
        self.assertEqual(hana["tareasEvaluables"], 3)
        self.assertEqual(hana["puntuacionAcademica"], 60.0)
        anterior = self.insertar_tarea(
            "Anterior entregada voluntariamente",
            publicacion=-20,
            vencimiento=5
        )
        self.insertar_entrega(anterior, self.hana_id, 10)
        ranking = self.obtener_ranking("academico")
        hana = self.entradas_por_alumno(ranking)[self.hana_id]
        self.assertEqual(hana["tareasEvaluables"], 4)
        self.assertEqual(hana["puntuacionAcademica"], 70.0)
        respuesta = self.cliente.get(
            "/estadisticas/academicas",
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(respuesta.json()["notaMedia"], 9.33)
    def test_15_ranking_academico(self):
        self.preparar_ranking()
        ranking = self.obtener_ranking(
            "academico",
            self.profesor(),
            self.clase_id
        )
        entradas = self.entradas_por_alumno(ranking)
        self.assertEqual(ranking["numeroAlumnos"], 4)
        self.assertEqual(ranking["alumnosClasificados"], 3)
        self.assertEqual(entradas[self.hana_id]["posicion"], 1)
        self.assertEqual(entradas[self.yuki_id]["posicion"], 1)
        self.assertEqual(entradas[self.sakura_id]["posicion"], 3)
        self.assertEqual(
            entradas[self.sakura_id]["puntuacionAcademica"],
            0
        )
        self.assertFalse(entradas[self.sakura_id]["provisional"])
        self.assertIsNone(entradas[self.aoi_id]["posicion"])
        self.assertTrue(entradas[self.aoi_id]["provisional"])
        self.assertNotIn(self.ren_id, entradas)
        ranking = self.obtener_ranking("academico")
        entradas = self.entradas_por_alumno(ranking)
        self.assertEqual(
            entradas[self.hana_id]["puntuacionAcademica"],
            85
        )
        self.assertIsNone(
            entradas[self.yuki_id]["puntuacionAcademica"]
        )
        self.assertIsNone(
            entradas[self.yuki_id]["tareasEvaluables"]
        )
        self.assertEqual(entradas[self.yuki_id]["posicion"], 1)
    def test_16_ranking_juegos(self):
        self.preparar_ranking()
        self.insertar_partida(self.sakura_id, 0)
        ranking = self.obtener_ranking("juegos")
        entradas = self.entradas_por_alumno(ranking)
        self.assertEqual(ranking["numeroAlumnos"], 5)
        self.assertEqual(ranking["alumnosClasificados"], 4)
        self.assertEqual(entradas[self.aoi_id]["posicion"], 1)
        self.assertEqual(entradas[self.hana_id]["posicion"], 2)
        self.assertEqual(entradas[self.yuki_id]["posicion"], 2)
        self.assertEqual(entradas[self.sakura_id]["posicion"], 4)
        self.assertEqual(entradas[self.hana_id]["puntuacionJuegos"], 70)
        self.assertEqual(entradas[self.hana_id]["numeroPartidas"], 2)
        self.assertEqual(entradas[self.yuki_id]["numeroPartidas"], 1)
        self.assertEqual(entradas[self.sakura_id]["puntuacionJuegos"], 0)
        self.assertIsNone(entradas[self.ren_id]["posicion"])
        self.assertIsNone(entradas[self.ren_id]["puntuacionJuegos"])
        self.assertTrue(entradas[self.ren_id]["provisional"])
    def test_17_calculo_combinado(self):
        casos = [
            (85, 70, (59.5, 21.0, 80.5)),
            (100, 100, (70.0, 30.0, 100.0)),
            (85, None, (59.5, 0.0, 59.5)),
            (None, 80, (None, 24.0, 24.0)),
            (None, 0, (None, 0.0, 0.0)),
            (80, 100, (56.0, 30.0, 86.0)),
            (None, None, (None, 0.0, None)),
            (0, 0, (0.0, 0.0, 0.0)),
            (100, None, (70.0, 0.0, 70.0)),
            (85.55, 66.67, (59.89, 20.0, 79.89))
        ]
        for academica, juegos, esperado in casos:
            with self.subTest(academica=academica, juegos=juegos):
                resultado = calcular_puntuacion_combinada(
                    academica,
                    juegos
                )
                self.assertEqual(resultado, esperado)
    def test_18_ranking_combinado(self):
        self.preparar_ranking()
        ranking = self.obtener_ranking("combinado")
        entradas = self.entradas_por_alumno(ranking)
        self.assertEqual(ranking["pesoAcademico"], 0.7)
        self.assertEqual(ranking["pesoJuegos"], 0.3)
        self.assertEqual(ranking["numeroAlumnos"], 5)
        self.assertEqual(ranking["alumnosClasificados"], 4)
        hana = entradas[self.hana_id]
        yuki = entradas[self.yuki_id]
        self.assertEqual(hana["posicion"], 1)
        self.assertEqual(yuki["posicion"], 1)
        self.assertEqual(hana["puntuacionCombinada"], 80.5)
        self.assertEqual(hana["aportacionAcademica"], 59.5)
        self.assertEqual(hana["aportacionJuegos"], 21)
        for campo in [
            "puntuacionAcademica",
            "puntuacionCombinada",
            "aportacionAcademica",
            "tareasEvaluables"
        ]:
            self.assertIsNone(yuki[campo])
        self.assertEqual(yuki["puntuacionJuegos"], 70)
        self.assertEqual(entradas[self.sakura_id]["posicion"], 4)
        self.assertEqual(entradas[self.aoi_id]["posicion"], 3)
        self.assertIsNone(entradas[self.ren_id]["posicion"])
        self.assertTrue(entradas[self.ren_id]["provisional"])
        self.assertIsNone(entradas[self.aoi_id]["puntuacionCombinada"])
        self.assertTrue(entradas[self.aoi_id]["provisional"])
        self.assertEqual(entradas[self.aoi_id]["puntuacionJuegos"], 100)
        ranking = self.obtener_ranking(
            "combinado",
            self.profesor(),
            self.clase_id
        )
        entradas = self.entradas_por_alumno(ranking)
        self.assertEqual(
            entradas[self.yuki_id]["puntuacionCombinada"],
            80.5
        )
        self.assertEqual(
            entradas[self.sakura_id]["puntuacionCombinada"],
            0
        )
        self.assertEqual(
            entradas[self.sakura_id]["aportacionJuegos"],
            0
        )
        self.assertTrue(entradas[self.sakura_id]["provisional"])
        self.assertEqual(
            entradas[self.aoi_id]["puntuacionCombinada"], 30
        )
        self.assertNotIn(self.ren_id, entradas)
    def test_21_primera_partida_y_transicion_combinada(self):
        def personal(tipo="combinado"):
            return self.entradas_por_alumno(self.obtener_ranking(
                tipo, clase_id=self.clase_id
            ))[self.hana_id]
        inicial = personal()
        self.assertIsNone(inicial["posicion"])
        self.assertIsNone(inicial["puntuacionCombinada"])
        self.insertar_partida(self.hana_id, 100)
        juegos = personal("juegos")
        self.assertEqual(juegos["puntuacionJuegos"], 100)
        self.assertEqual(juegos["posicion"], 1)
        parcial = personal()
        self.assertEqual(parcial["puntuacionCombinada"], 30)
        self.assertEqual(parcial["posicion"], 1)
        self.assertTrue(parcial["provisional"])
        self.assertIsNone(parcial["aportacionAcademica"])
        tarea = self.insertar_tarea("Primera nota")
        self.insertar_entrega(tarea, self.hana_id, 8)
        completa = personal()
        self.assertEqual(completa["puntuacionCombinada"], 86)
        self.assertEqual(completa["aportacionAcademica"], 56)
        self.assertEqual(completa["aportacionJuegos"], 30)
        self.assertFalse(completa["provisional"])

    def test_19_permisos_rankings(self):
        self.preparar_ranking()
        with database.obtener_conexion() as conexion:
            conexion.execute("""
                INSERT INTO matriculas (
                    alumno_id,
                    clase_id,
                    fecha_matricula
                )
                VALUES (?, ?, ?)
            """, (
                self.hana_id,
                self.segunda_clase_id,
                self.fecha(-10)
            ))
        tarea = self.insertar_tarea(
            "Tarea N4",
            clase_id=self.segunda_clase_id
        )
        self.insertar_entrega(tarea, self.hana_id, 5.5)
        general = self.entradas_por_alumno(
            self.obtener_ranking("academico")
        )
        n5 = self.entradas_por_alumno(
            self.obtener_ranking(
                "academico",
                clase_id=self.clase_id
            )
        )
        n4 = self.entradas_por_alumno(
            self.obtener_ranking(
                "academico",
                clase_id=self.segunda_clase_id
            )
        )
        self.assertEqual(general[self.hana_id]["puntuacionAcademica"], 70)
        self.assertEqual(n5[self.hana_id]["puntuacionAcademica"], 85)
        self.assertEqual(n4[self.hana_id]["puntuacionAcademica"], 55)
        combinado_n4 = self.entradas_por_alumno(
            self.obtener_ranking(
                "combinado",
                clase_id=self.segunda_clase_id
            )
        )
        self.assertEqual(
            combinado_n4[self.hana_id]["puntuacionCombinada"],
            59.5
        )
        clase_inexistente = str(uuid4())
        for tipo in ["academico", "juegos", "combinado"]:
            casos = [
                (self.alumno(), None, 200),
                (self.alumno(), self.clase_id, 200),
                (self.profesor(), None, 403),
                (self.profesor(), self.clase_id, 200),
                (self.profesor(), self.segunda_clase_id, 403),
                (self.autenticar("misaki"), self.clase_id, 403),
                (self.autenticar("ren"), self.clase_id, 403),
                (self.admin(), None, 403),
                (self.admin(), self.clase_id, 403),
                ({}, None, 401),
                ({}, self.clase_id, 401),
                (self.alumno(), clase_inexistente, 404),
                (self.alumno(), "incorrecto", 422)
            ]
            for cabeceras, clase_id, codigo in casos:
                with self.subTest(tipo=tipo, clase=clase_id, codigo=codigo):
                    parametros = (
                        {"clase_id": clase_id}
                        if clase_id is not None
                        else {}
                    )
                    respuesta = self.cliente.get(
                        f"/ranking/{tipo}",
                        params=parametros,
                        headers=cabeceras
                    )
                    self.assertEqual(
                        respuesta.status_code,
                        codigo,
                        respuesta.text
                    )
    def test_20_fallo_registro_partida(self):
        partida = self.iniciar_partida()
        pregunta = partida["pregunta"]
        for numero in range(9):
            resultado = self.responder(
                partida["id"],
                pregunta
            )
            pregunta = resultado["siguientePregunta"]
        self.assertEqual(self.contar_partidas(), 0)
        with patch(
            "routers.juegos.guardar_partida",
            side_effect=sqlite3.OperationalError(
                "Fallo simulado de escritura"
            )
        ):
            with self.assertRaises(sqlite3.OperationalError):
                self.cliente.post(
                    f"{self.ruta_partidas}/{partida['id']}/respuestas",
                    json=self.datos_respuesta(pregunta),
                    headers=self.alumno()
                )
        self.assertEqual(self.contar_partidas(), 0)
        respuesta = self.cliente.get(
            f"{self.ruta_partidas}/activa",
            headers=self.alumno()
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(respuesta.json()["puntos"], 90)
        self.assertEqual(
            respuesta.json()["pregunta"]["id"],
            pregunta["id"]
        )
        resultado = self.responder(
            partida["id"],
            pregunta
        )
        self.assertTrue(resultado["finalizada"])
        self.assertEqual(resultado["registro"]["puntos"], 100)
        self.assertEqual(self.contar_partidas(), 1)
if __name__ == "__main__":
    unittest.main()