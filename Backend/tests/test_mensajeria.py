import unittest
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
from datetime import datetime
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Barrier
from unittest.mock import patch
from uuid import uuid4
from fastapi.testclient import TestClient
import database
from main import app
from auth import generar_hash_contrasena
class TestMensajeria(unittest.TestCase):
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
        self.ciclo_servidor = self.enterContext(ExitStack())
        self.cliente = self.ciclo_servidor.enter_context(TestClient(app))
        self.contrasena = "AiriPruebas2026!"
        self.tokens = {}
        self.ruta = "/mensajeria"
        self.admin_id = str(uuid4())
        self.hana_id = str(uuid4())
        self.yuki_id = str(uuid4())
        self.tanaka_id = str(uuid4())
        self.sato_id = str(uuid4())
        hash_contrasena = generar_hash_contrasena(
            self.contrasena
        )
        usuarios = [
            (self.admin_id, "Admin", "Prueba", "admin", "admin", "administrador"),
            (self.hana_id, "Hana", "Suzuki", "10000001", "hana", "alumno"),
            (self.yuki_id, "Yuki", "Yamamoto", "10000002", "yuki", "alumno"),
            (self.tanaka_id, "健太", "田中", "tanaka", "tanaka", "profesor"),
            (self.sato_id, "Érika", "Sato", "sato", "sato", "profesor")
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
                    f"{correo}@example.com",
                    hash_contrasena,
                    rol
                )
                for identificador, nombre, apellidos, nombre_usuario, correo, rol
                in usuarios
            ])
        self.clase_tanaka = str(uuid4())
        self.clase_sato = str(uuid4())
        with database.obtener_conexion() as conexion:
            conexion.executemany("INSERT INTO clases (id, profesor_id, nombre) VALUES (?, ?, ?)", [
                (self.clase_tanaka, self.tanaka_id, "N5"), (self.clase_sato, self.sato_id, "N4")])
            conexion.executemany("INSERT INTO matriculas (alumno_id, clase_id) VALUES (?, ?)", [
                (self.hana_id, self.clase_tanaka), (self.yuki_id, self.clase_tanaka),
                (self.hana_id, self.clase_sato)])
    def autenticar(self, nombre):
        if nombre not in self.tokens:
            respuesta = self.cliente.post(
                "/auth/login",
                json={
                    "correo": f"{nombre}@example.com",
                    "contrasena": self.contrasena
                }
            )
            self.assertEqual(
                respuesta.status_code,
                200,
                respuesta.text
            )
            self.tokens[nombre] = respuesta.json()["access_token"]
        return {
            "Authorization": f"Bearer {self.tokens[nombre]}"
        }
    def peticion(
        self,
        metodo,
        ruta,
        usuario="hana",
        codigo=200,
        **argumentos
    ):
        cabeceras = (
            self.autenticar(usuario)
            if usuario is not None
            else {}
        )
        respuesta = self.cliente.request(
            metodo,
            f"{self.ruta}{ruta}",
            headers=cabeceras,
            **argumentos
        )
        self.assertEqual(
            respuesta.status_code,
            codigo,
            respuesta.text
        )
        return respuesta.json()
    def crear(self, destinatario_id, usuario="hana", codigo=201):
        return self.peticion(
            "POST",
            "/conversaciones",
            usuario,
            codigo,
            json={"destinatarioID": destinatario_id}
        )
    def enviar(self, conversacion_id, texto, usuario="hana"):
        return self.peticion(
            "POST",
            f"/conversaciones/{conversacion_id}/mensajes",
            usuario,
            201,
            json={"texto": texto}
        )
    def historial(self, conversacion_id, usuario="hana", **parametros):
        return self.peticion(
            "GET",
            f"/conversaciones/{conversacion_id}/mensajes",
            usuario,
            params=parametros
        )
    def leer(self, conversacion_id, mensaje_ids, usuario="hana", codigo=200):
        return self.peticion(
            "POST",
            f"/conversaciones/{conversacion_id}/lectura",
            usuario,
            codigo,
            json={"mensajeIDs": mensaje_ids}
        )
    def estadisticas(self, usuario="hana"):
        return self.peticion(
            "GET",
            "/estadisticas",
            usuario
        )
    def contar_conversaciones(self):
        with database.obtener_conexion() as conexion:
            return conexion.execute("""
                SELECT COUNT(*) AS cantidad
                FROM conversaciones
            """).fetchone()["cantidad"]
    def contar_mensajes(self):
        with database.obtener_conexion() as conexion:
            return conexion.execute("""
                SELECT COUNT(*) AS cantidad
                FROM mensajes
            """).fetchone()["cantidad"]
    def ejecutar_concurrentes(self, primera, segunda):
        barrera = Barrier(2)
        def ejecutar(funcion):
            barrera.wait(timeout=10)
            return funcion()
        with ThreadPoolExecutor(max_workers=2) as ejecutor:
            futuro1 = ejecutor.submit(ejecutar, primera)
            futuro2 = ejecutor.submit(ejecutar, segunda)
            return futuro1.result(), futuro2.result()
    def test_01_contactos_disponibles(self):
        contactos = self.peticion("GET", "/contactos")
        identificadores = {c["id"] for c in contactos}
        self.assertEqual(
            identificadores,
            {self.yuki_id, self.tanaka_id, self.sato_id}
        )
        self.assertNotIn(self.hana_id, identificadores)
        self.assertNotIn(self.admin_id, identificadores)
        for contacto in contactos:
            self.assertEqual(
                set(contacto),
                {"id", "nombre", "apellidos", "rol"}
            )
        profesores = self.peticion(
            "GET",
            "/contactos",
            params={"rol": "profesor"}
        )
        self.assertEqual(
            {c["id"] for c in profesores},
            {self.tanaka_id, self.sato_id}
        )
        alumnos = self.peticion(
            "GET",
            "/contactos",
            params={"rol": "alumno"}
        )
        self.assertEqual(
            [c["id"] for c in alumnos],
            [self.yuki_id]
        )
        for busqueda, esperado in [
            ("田中", self.tanaka_id),
            ("田中 健太", self.tanaka_id),
            ("ÉRIKA", self.sato_id),
            ("  YUKI  ", self.yuki_id),
            ("yamamoto", self.yuki_id)
        ]:
            with self.subTest(busqueda=busqueda):
                resultados = self.peticion(
                    "GET",
                    "/contactos",
                    params={"busqueda": busqueda}
                )
                self.assertEqual(
                    [c["id"] for c in resultados],
                    [esperado]
                )
        vacio = self.peticion(
            "GET",
            "/contactos",
            params={"busqueda": "inexistente"}
        )
        self.assertEqual(vacio, [])
        contactos_profesor = self.peticion(
            "GET",
            "/contactos",
            "tanaka"
        )
        self.assertEqual(
            {c["id"] for c in contactos_profesor},
            {self.hana_id, self.yuki_id}
        )
    def test_02_validaciones_contactos(self):
        self.peticion("GET", "/contactos", "admin", 403)
        self.peticion("GET", "/contactos", None, 401)
        todos = self.peticion("GET", "/contactos")
        primera = self.peticion(
            "GET",
            "/contactos",
            params={"limite": 1, "desplazamiento": 0}
        )
        segunda = self.peticion(
            "GET",
            "/contactos",
            params={"limite": 1, "desplazamiento": 1}
        )
        self.assertEqual(primera, todos[:1])
        self.assertEqual(segunda, todos[1:2])
        for parametros in [
            {"rol": "administrador"},
            {"limite": 0},
            {"limite": 101},
            {"desplazamiento": -1},
            {"busqueda": "a" * 151}
        ]:
            self.peticion(
                "GET",
                "/contactos",
                codigo=422,
                params=parametros
            )
    def test_03_crear_conversacion(self):
        primera = self.crear(self.tanaka_id)
        self.assertEqual(
            primera["contacto"]["id"],
            self.tanaka_id
        )
        self.assertIsNone(primera["ultimoMensaje"])
        self.assertEqual(primera["mensajesNoLeidos"], 0)
        segunda = self.crear(
            self.tanaka_id,
            codigo=200
        )
        self.assertEqual(primera, segunda)
        inversa = self.crear(
            self.hana_id,
            "tanaka",
            200
        )
        self.assertEqual(primera["id"], inversa["id"])
        self.assertEqual(
            primera["fechaCreacion"],
            inversa["fechaCreacion"]
        )
        self.assertEqual(
            inversa["contacto"]["id"],
            self.hana_id
        )
        self.assertEqual(self.contar_conversaciones(), 1)
        with database.obtener_conexion() as conexion:
            registro = conexion.execute("""
                SELECT usuario1_id, usuario2_id
                FROM conversaciones
            """).fetchone()
        self.assertEqual(
            [registro["usuario1_id"], registro["usuario2_id"]],
            sorted([self.hana_id, self.tanaka_id])
        )
    def test_04_validaciones_conversacion(self):
        self.crear(self.hana_id, codigo=400)
        self.crear(self.admin_id, codigo=403)
        self.crear(str(uuid4()), codigo=404)
        self.crear("incorrecto", codigo=422)
        self.crear(self.hana_id, "admin", 403)
        self.crear(self.hana_id, None, 401)
        self.peticion(
            "POST",
            "/conversaciones",
            codigo=422,
            json={
                "destinatarioID": self.tanaka_id,
                "usuario1ID": self.yuki_id
            }
        )
        self.assertEqual(self.contar_conversaciones(), 0)
        self.crear(self.yuki_id)
        self.crear(self.sato_id, "tanaka", 403)
        self.assertEqual(self.contar_conversaciones(), 1)
    def test_05_concurrencia_conversaciones(self):
        hana = self.autenticar("hana")
        tanaka = self.autenticar("tanaka")
        ruta = f"{self.ruta}/conversaciones"
        def primera():
            return self.cliente.post(
                ruta,
                headers=hana,
                json={"destinatarioID": self.tanaka_id}
            )
        def segunda():
            return self.cliente.post(
                ruta,
                headers=tanaka,
                json={"destinatarioID": self.hana_id}
            )
        respuestas = self.ejecutar_concurrentes(
            primera,
            segunda
        )
        self.assertEqual(
            sorted(r.status_code for r in respuestas),
            [200, 201]
        )
        self.assertEqual(
            respuestas[0].json()["id"],
            respuestas[1].json()["id"]
        )
        self.assertEqual(self.contar_conversaciones(), 1)
    def test_06_listado_conversaciones(self):
        primera = self.crear(self.tanaka_id)
        segunda = self.crear(self.yuki_id)
        self.crear(self.sato_id, "tanaka", 403)
        with database.obtener_conexion() as conexion:
            conexion.execute("""
                UPDATE conversaciones
                SET fecha_creacion = ?
                WHERE id = ?
            """, (
                "2000-01-01T10:00:00.000Z",
                primera["id"]
            ))
            conexion.execute("""
                UPDATE conversaciones
                SET fecha_creacion = ?
                WHERE id = ?
            """, (
                "2001-01-01T10:00:00.000Z",
                segunda["id"]
            ))
        conversaciones = self.peticion(
            "GET",
            "/conversaciones"
        )
        self.assertEqual(
            [c["id"] for c in conversaciones],
            [segunda["id"], primera["id"]]
        )
        mensaje = self.enviar(
            primera["id"],
            "Nuevo mensaje"
        )
        conversaciones = self.peticion(
            "GET",
            "/conversaciones"
        )
        self.assertEqual(
            [c["id"] for c in conversaciones],
            [primera["id"], segunda["id"]]
        )
        self.assertEqual(
            conversaciones[0]["ultimoMensaje"]["id"],
            mensaje["id"]
        )
        self.assertIsNone(
            conversaciones[1]["ultimoMensaje"]
        )
        self.assertEqual(
            conversaciones[0]["mensajesNoLeidos"],
            0
        )
        detalle = self.peticion(
            "GET",
            f"/conversaciones/{primera['id']}",
            "tanaka"
        )
        self.assertEqual(
            detalle["contacto"]["id"],
            self.hana_id
        )
        self.assertEqual(detalle["mensajesNoLeidos"], 1)
    def test_07_paginacion_conversaciones(self):
        vacio = self.peticion(
            "GET",
            "/conversaciones"
        )
        self.assertEqual(vacio, [])
        self.crear(self.tanaka_id)
        self.crear(self.yuki_id)
        self.crear(self.sato_id)
        todas = self.peticion(
            "GET",
            "/conversaciones"
        )
        self.assertEqual(len(todas), 3)
        for desplazamiento in range(3):
            pagina = self.peticion(
                "GET",
                "/conversaciones",
                params={
                    "limite": 1,
                    "desplazamiento": desplazamiento
                }
            )
            self.assertEqual(
                pagina,
                todas[desplazamiento:desplazamiento + 1]
            )
        vacio = self.peticion(
            "GET",
            "/conversaciones",
            params={"limite": 1, "desplazamiento": 3}
        )
        self.assertEqual(vacio, [])
        for parametros in [
            {"limite": 0},
            {"limite": 101},
            {"desplazamiento": -1}
        ]:
            self.peticion(
                "GET",
                "/conversaciones",
                codigo=422,
                params=parametros
            )
    def test_08_privacidad_mensajeria(self):
        conversacion = self.crear(self.tanaka_id)
        identificador = conversacion["id"]
        mensaje = self.enviar(
            identificador,
            "Mensaje privado"
        )
        operaciones = [
            ("GET", f"/conversaciones/{identificador}", {}),
            ("GET", f"/conversaciones/{identificador}/mensajes", {}),
            (
                "POST",
                f"/conversaciones/{identificador}/mensajes",
                {"json": {"texto": "Acceso ajeno"}}
            ),
            (
                "POST",
                f"/conversaciones/{identificador}/lectura",
                {"json": {"mensajeIDs": [mensaje["id"]]}}
            )
        ]
        for metodo, ruta, argumentos in operaciones:
            for usuario, codigo in [
                ("yuki", 404),
                ("sato", 404),
                ("admin", 403),
                (None, 401)
            ]:
                with self.subTest(
                    metodo=metodo,
                    ruta=ruta,
                    usuario=usuario
                ):
                    self.peticion(
                        metodo,
                        ruta,
                        usuario,
                        codigo,
                        **argumentos
                    )
        for ruta in ["/conversaciones", "/estadisticas"]:
            self.peticion("GET", ruta, "admin", 403)
            self.peticion("GET", ruta, None, 401)
        ajenas = self.peticion(
            "GET",
            "/conversaciones",
            "yuki"
        )
        self.assertEqual(ajenas, [])
        self.peticion(
            "GET",
            f"/conversaciones/{uuid4()}",
            codigo=404
        )
        self.assertEqual(self.contar_mensajes(), 1)
        historial = self.historial(identificador)
        self.assertIsNone(
            historial["mensajes"][0]["fechaLectura"]
        )
    def test_09_enviar_mensajes(self):
        conversacion = self.crear(self.tanaka_id)
        identificador = conversacion["id"]
        texto = "こんにちは！Muchas gracias. 🌸"
        primero = self.enviar(
            identificador,
            f"  {texto}  "
        )
        self.assertEqual(primero["texto"], texto)
        self.assertEqual(
            primero["conversacionID"],
            identificador
        )
        self.assertEqual(
            primero["remitenteID"],
            self.hana_id
        )
        self.assertIsNone(primero["fechaLectura"])
        segundo = self.enviar(
            identificador,
            "どういたしまして！",
            "tanaka"
        )
        self.assertEqual(
            segundo["remitenteID"],
            self.tanaka_id
        )
        self.assertNotEqual(
            primero["id"],
            segundo["id"]
        )
        self.assertLess(
            datetime.fromisoformat(primero["fechaEnvio"]),
            datetime.fromisoformat(segundo["fechaEnvio"])
        )
        self.assertEqual(self.contar_mensajes(), 2)
        self.assertEqual(
            self.estadisticas()["mensajesNoLeidos"],
            1
        )
        self.assertEqual(
            self.estadisticas("tanaka")["mensajesNoLeidos"],
            1
        )
        with database.obtener_conexion() as conexion:
            registro = conexion.execute("""
                SELECT texto, remitente_id, fecha_lectura
                FROM mensajes
                WHERE id = ?
            """, (primero["id"],)).fetchone()
        self.assertEqual(registro["texto"], texto)
        self.assertEqual(
            registro["remitente_id"],
            self.hana_id
        )
        self.assertIsNone(registro["fecha_lectura"])
    def test_10_validaciones_mensajes(self):
        conversacion = self.crear(self.tanaka_id)
        ruta = f"/conversaciones/{conversacion['id']}/mensajes"
        for datos in [
            {},
            {"texto": ""},
            {"texto": "   \n\t  "},
            {"texto": "a" * 4001},
            {"texto": "Hola\x00"},
            {"texto": "Hola", "remitenteID": self.yuki_id},
            {"texto": "Hola", "fechaEnvio": "2026-01-01T00:00:00Z"},
            {"texto": "Hola", "fechaLectura": "2026-01-01T00:00:00Z"}
        ]:
            self.peticion(
                "POST",
                ruta,
                codigo=422,
                json=datos
            )
        self.assertEqual(self.contar_mensajes(), 0)
        mensaje = self.enviar(
            conversacion["id"],
            "あ" * 4000
        )
        self.assertEqual(len(mensaje["texto"]), 4000)
        self.assertEqual(self.contar_mensajes(), 1)
        self.peticion(
            "POST",
            f"/conversaciones/{uuid4()}/mensajes",
            codigo=404,
            json={"texto": "Hola"}
        )
    def test_11_concurrencia_mensajes(self):
        conversacion = self.crear(self.tanaka_id)
        identificador = conversacion["id"]
        hana = self.autenticar("hana")
        tanaka = self.autenticar("tanaka")
        ruta = f"{self.ruta}/conversaciones/{identificador}/mensajes"
        def primera():
            return self.cliente.post(
                ruta,
                headers=hana,
                json={"texto": "Mensaje de Hana"}
            )
        def segunda():
            return self.cliente.post(
                ruta,
                headers=tanaka,
                json={"texto": "Mensaje de Tanaka"}
            )
        respuestas = self.ejecutar_concurrentes(
            primera,
            segunda
        )
        self.assertEqual(
            [r.status_code for r in respuestas],
            [201, 201]
        )
        mensajes = self.historial(
            identificador
        )["mensajes"]
        self.assertEqual(len(mensajes), 2)
        self.assertEqual(
            {m["id"] for m in mensajes},
            {r.json()["id"] for r in respuestas}
        )
        self.assertLess(
            datetime.fromisoformat(mensajes[0]["fechaEnvio"]),
            datetime.fromisoformat(mensajes[1]["fechaEnvio"])
        )
        self.assertEqual(self.contar_mensajes(), 2)
        novedades = self.historial(
            identificador,
            despues_de=mensajes[0]["id"]
        )
        self.assertEqual(
            novedades["mensajes"],
            mensajes[1:]
        )
    def test_12_historial_anterior(self):
        conversacion = self.crear(self.tanaka_id)
        identificador = conversacion["id"]
        vacio = self.historial(identificador)
        self.assertEqual(vacio["mensajes"], [])
        self.assertFalse(vacio["hayMas"])
        mensajes = [
            self.enviar(
                identificador,
                f"Mensaje {numero}"
            )
            for numero in range(1, 7)
        ]
        inicial = self.historial(
            identificador,
            limite=2
        )
        self.assertEqual(
            inicial["mensajes"],
            mensajes[4:]
        )
        self.assertTrue(inicial["hayMas"])
        anterior = self.historial(
            identificador,
            limite=2,
            antes_de=mensajes[4]["id"]
        )
        self.assertEqual(
            anterior["mensajes"],
            mensajes[2:4]
        )
        self.assertTrue(anterior["hayMas"])
        primera = self.historial(
            identificador,
            limite=2,
            antes_de=mensajes[2]["id"]
        )
        self.assertEqual(
            primera["mensajes"],
            mensajes[:2]
        )
        self.assertFalse(primera["hayMas"])
        vacio = self.historial(
            identificador,
            antes_de=mensajes[0]["id"]
        )
        self.assertEqual(vacio["mensajes"], [])
        self.assertFalse(vacio["hayMas"])
    def test_13_historial_posterior(self):
        conversacion = self.crear(self.tanaka_id)
        identificador = conversacion["id"]
        primero = self.enviar(
            identificador,
            "Mensaje inicial"
        )
        nuevos = [
            self.enviar(
                identificador,
                f"Respuesta {numero}",
                "tanaka"
            )
            for numero in range(1, 4)
        ]
        pagina = self.historial(
            identificador,
            limite=2,
            despues_de=primero["id"]
        )
        self.assertEqual(
            pagina["mensajes"],
            nuevos[:2]
        )
        self.assertTrue(pagina["hayMas"])
        siguiente = self.historial(
            identificador,
            limite=2,
            despues_de=nuevos[1]["id"]
        )
        self.assertEqual(
            siguiente["mensajes"],
            nuevos[2:]
        )
        self.assertFalse(siguiente["hayMas"])
        vacio = self.historial(
            identificador,
            despues_de=nuevos[2]["id"]
        )
        self.assertEqual(vacio["mensajes"], [])
        self.assertFalse(vacio["hayMas"])
        self.assertEqual(
            self.estadisticas()["mensajesNoLeidos"],
            3
        )
    def test_14_validaciones_historial(self):
        primera = self.crear(self.tanaka_id)
        segunda = self.crear(self.yuki_id)
        mensaje = self.enviar(
            primera["id"],
            "Mensaje de primera conversación"
        )
        ajeno = self.enviar(
            segunda["id"],
            "Mensaje de segunda conversación"
        )
        ruta = f"/conversaciones/{primera['id']}/mensajes"
        casos = [
            ({"limite": 0}, 422),
            ({"limite": 101}, 422),
            ({"antes_de": "incorrecto"}, 422),
            ({"despues_de": "incorrecto"}, 422),
            ({"antes_de": str(uuid4())}, 404),
            ({"despues_de": ajeno["id"]}, 404),
            ({"antes_de": ajeno["id"]}, 404),
            (
                {
                    "antes_de": mensaje["id"],
                    "despues_de": mensaje["id"]
                },
                400
            )
        ]
        for parametros, codigo in casos:
            self.peticion(
                "GET",
                ruta,
                codigo=codigo,
                params=parametros
            )
        self.assertEqual(self.contar_mensajes(), 2)
    def test_15_confirmaciones_lectura(self):
        conversacion = self.crear(self.tanaka_id)
        identificador = conversacion["id"]
        primero = self.enviar(identificador, "Primero")
        segundo = self.enviar(
            identificador,
            "Segundo",
            "tanaka"
        )
        tercero = self.enviar(identificador, "Tercero")
        inicial = self.leer(
            identificador,
            [primero["id"]],
            "tanaka"
        )
        self.assertEqual(inicial["mensajesMarcados"], 1)
        self.assertEqual(inicial["mensajesNoLeidos"], 1)
        historial = self.historial(identificador)["mensajes"]
        fecha_original = historial[0]["fechaLectura"]
        self.assertIsNotNone(fecha_original)
        self.assertIsNone(historial[1]["fechaLectura"])
        self.assertIsNone(historial[2]["fechaLectura"])
        self.assertGreaterEqual(
            datetime.fromisoformat(fecha_original),
            datetime.fromisoformat(primero["fechaEnvio"])
        )
        repetida = self.leer(
            identificador,
            [primero["id"]],
            "tanaka"
        )
        self.assertEqual(repetida["mensajesMarcados"], 0)
        self.assertEqual(repetida["mensajesNoLeidos"], 1)
        conjunta = self.leer(
            identificador,
            [primero["id"], tercero["id"]],
            "tanaka"
        )
        self.assertEqual(conjunta["mensajesMarcados"], 1)
        self.assertEqual(conjunta["mensajesNoLeidos"], 0)
        historial = self.historial(identificador)["mensajes"]
        self.assertEqual(
            historial[0]["fechaLectura"],
            fecha_original
        )
        self.assertIsNotNone(historial[2]["fechaLectura"])
        self.assertIsNone(historial[1]["fechaLectura"])
        lectura_hana = self.leer(
            identificador,
            [segundo["id"]]
        )
        self.assertEqual(
            lectura_hana["mensajesNoLeidos"],
            0
        )
        self.assertEqual(
            self.estadisticas("tanaka")["mensajesNoLeidos"],
            0
        )
        historial = self.historial(identificador)["mensajes"]
        self.assertTrue(
            all(m["fechaLectura"] is not None for m in historial)
        )
    def test_36_lectura_devuelve_total_global_sin_ocultar_otros_chats(self):
        primera = self.crear(self.tanaka_id)["id"]
        segunda = self.crear(self.sato_id)["id"]
        mensaje = self.enviar(primera, "Uno", "tanaka")
        self.enviar(segunda, "Dos", "sato")
        self.enviar(segunda, "Tres", "sato")
        lectura = self.leer(primera, [mensaje["id"]])
        self.assertEqual(lectura["mensajesNoLeidos"], 0)
        self.assertEqual(lectura["totalMensajesNoLeidos"], 2)
        self.assertEqual(lectura["totalMensajesNoLeidos"], self.estadisticas()["mensajesNoLeidos"])
        repetida = self.leer(primera, [mensaje["id"]])
        self.assertEqual(repetida["mensajesMarcados"], 0)
        self.assertEqual(repetida["totalMensajesNoLeidos"], 2)
        self.assertEqual(self.estadisticas("tanaka")["mensajesNoLeidos"], 0)

    def test_16_validaciones_lectura(self):
        primera = self.crear(self.tanaka_id)
        segunda = self.crear(self.yuki_id)
        recibido = self.enviar(
            primera["id"],
            "Mensaje recibido",
            "tanaka"
        )
        propio = self.enviar(
            primera["id"],
            "Mensaje propio"
        )
        otro = self.enviar(
            segunda["id"],
            "Otra conversación",
            "yuki"
        )
        casos = [
            ([propio["id"]], 400),
            ([recibido["id"], propio["id"]], 400),
            ([recibido["id"], str(uuid4())], 404),
            ([recibido["id"], otro["id"]], 404),
            ([], 422),
            ([recibido["id"], recibido["id"]], 422),
            ([str(uuid4()) for _ in range(101)], 422),
            (["incorrecto"], 422)
        ]
        for identificadores, codigo in casos:
            with self.subTest(codigo=codigo):
                self.leer(
                    primera["id"],
                    identificadores,
                    codigo=codigo
                )
                mensajes = self.historial(
                    primera["id"]
                )["mensajes"]
                self.assertTrue(
                    all(m["fechaLectura"] is None for m in mensajes)
                )
        self.peticion(
            "POST",
            f"/conversaciones/{primera['id']}/lectura",
            codigo=422,
            json={
                "mensajeIDs": [recibido["id"]],
                "fechaLectura": "2026-01-01T00:00:00Z"
            }
        )
        self.assertEqual(
            self.estadisticas()["mensajesNoLeidos"],
            2
        )
    def test_17_estadisticas_mensajeria(self):
        self.assertEqual(
            self.estadisticas(),
            {
                "numeroConversaciones": 0,
                "conversacionesNoLeidas": 0,
                "mensajesNoLeidos": 0
            }
        )
        primera = self.crear(self.tanaka_id)
        segunda = self.crear(self.yuki_id)
        self.crear(self.sato_id)
        self.crear(self.sato_id, "tanaka", 403)
        mensaje1 = self.enviar(
            primera["id"],
            "Primer mensaje",
            "tanaka"
        )
        mensaje2 = self.enviar(
            primera["id"],
            "Segundo mensaje",
            "tanaka"
        )
        mensaje3 = self.enviar(
            segunda["id"],
            "Tercer mensaje",
            "yuki"
        )
        self.enviar(
            primera["id"],
            "Respuesta de Hana"
        )
        self.assertEqual(
            self.estadisticas(),
            {
                "numeroConversaciones": 3,
                "conversacionesNoLeidas": 2,
                "mensajesNoLeidos": 3
            }
        )
        self.assertEqual(
            self.estadisticas("tanaka"),
            {
                "numeroConversaciones": 1,
                "conversacionesNoLeidas": 1,
                "mensajesNoLeidos": 1
            }
        )
        self.leer(
            primera["id"],
            [mensaje1["id"], mensaje2["id"]]
        )
        self.assertEqual(
            self.estadisticas(),
            {
                "numeroConversaciones": 3,
                "conversacionesNoLeidas": 1,
                "mensajesNoLeidos": 1
            }
        )
        self.leer(
            segunda["id"],
            [mensaje3["id"]]
        )
        self.assertEqual(
            self.estadisticas(),
            {
                "numeroConversaciones": 3,
                "conversacionesNoLeidas": 0,
                "mensajesNoLeidos": 0
            }
        )
        conversaciones = self.peticion(
            "GET",
            "/conversaciones"
        )
        self.assertTrue(
            all(c["mensajesNoLeidos"] == 0 for c in conversaciones)
        )
    def test_18_concurrencia_lectura(self):
        conversacion = self.crear(self.tanaka_id)
        identificador = conversacion["id"]
        mensaje = self.enviar(
            identificador,
            "Mensaje pendiente",
            "tanaka"
        )
        cabeceras = self.autenticar("hana")
        ruta = f"{self.ruta}/conversaciones/{identificador}/lectura"
        datos = {"mensajeIDs": [mensaje["id"]]}
        def confirmar():
            return self.cliente.post(
                ruta,
                headers=cabeceras,
                json=datos
            )
        respuestas = self.ejecutar_concurrentes(
            confirmar,
            confirmar
        )
        self.assertEqual(
            [r.status_code for r in respuestas],
            [200, 200]
        )
        self.assertEqual(
            sorted(
                r.json()["mensajesMarcados"]
                for r in respuestas
            ),
            [0, 1]
        )
        self.assertTrue(
            all(
                r.json()["mensajesNoLeidos"] == 0
                for r in respuestas
            )
        )
        historial = self.historial(
            identificador
        )["mensajes"]
        self.assertIsNotNone(
            historial[0]["fechaLectura"]
        )
        self.assertEqual(self.contar_mensajes(), 1)
    def test_19_clases_compartidas_y_baja(self):
        self.crear(self.sato_id, "yuki", 403)
        self.crear(self.yuki_id, "sato", 403)
        self.crear(self.sato_id, "tanaka", 403)
        self.assertNotIn(self.sato_id, {x["id"] for x in self.peticion("GET", "/contactos", "yuki")})
        chat = self.crear(self.tanaka_id)
        self.assertTrue(chat["puedeEnviar"])
        cid = chat["id"]
        mensaje = self.enviar(cid, "Historial anterior", "tanaka")
        with database.obtener_conexion() as conexion:
            conexion.execute("DELETE FROM matriculas WHERE alumno_id=? AND clase_id=?", (self.hana_id, self.clase_tanaka))
        self.assertEqual({x["id"] for x in self.peticion("GET", "/contactos")}, {self.sato_id})
        self.assertFalse(self.peticion("GET", f"/conversaciones/{cid}")["puedeEnviar"])
        self.assertFalse(self.peticion("GET", "/conversaciones")[0]["puedeEnviar"])
        self.assertFalse(self.peticion("GET", f"/conversaciones/{cid}", "tanaka")["puedeEnviar"])
        self.crear(self.tanaka_id, codigo=403)
        self.crear(self.hana_id, "tanaka", 403)
        for usuario in ("hana", "tanaka"):
            self.peticion("POST", f"/conversaciones/{cid}/mensajes", usuario, 403, json={"texto":"Bloqueado"})
        self.assertEqual(self.historial(cid)["mensajes"][0]["id"], mensaje["id"])
        self.leer(cid, [mensaje["id"]])
        with database.obtener_conexion() as conexion:
            conexion.execute("INSERT INTO matriculas (alumno_id, clase_id) VALUES (?, ?)", (self.hana_id, self.clase_tanaka))
        self.assertEqual(self.crear(self.tanaka_id, codigo=200)["id"], cid)
        self.assertTrue(self.peticion("GET", f"/conversaciones/{cid}")["puedeEnviar"])
        self.enviar(cid, "Matrícula recuperada")

    def test_20_contactos_sin_duplicados_y_sin_matricula(self):
        with database.obtener_conexion() as conexion:
            clase = str(uuid4())
            conexion.execute("INSERT INTO clases (id, profesor_id, nombre) VALUES (?, ?, ?)", (clase, self.tanaka_id, "Otra"))
            conexion.executemany("INSERT INTO matriculas (alumno_id, clase_id) VALUES (?, ?)", [(self.hana_id, clase), (self.yuki_id, clase)])
        ids = [x["id"] for x in self.peticion("GET", "/contactos")]
        self.assertEqual(len(ids), len(set(ids)))
        with database.obtener_conexion() as conexion:
            conexion.execute("DELETE FROM matriculas WHERE alumno_id=?", (self.hana_id,))
        self.assertEqual(self.peticion("GET", "/contactos"), [])
        self.crear(self.yuki_id, codigo=403)


    def test_21_relaciones_vigentes_tras_cambios_de_clase(self):
        chat = self.crear(self.yuki_id)
        cid = chat["id"]
        with database.obtener_conexion() as conexion:
            clase = str(uuid4())
            conexion.execute("INSERT INTO clases (id, profesor_id, nombre) VALUES (?, ?, ?)", (clase, self.sato_id, "Compartida"))
            conexion.executemany("INSERT INTO matriculas (alumno_id, clase_id) VALUES (?, ?)", [(self.hana_id, clase), (self.yuki_id, clase)])
            conexion.execute("DELETE FROM matriculas WHERE alumno_id=? AND clase_id=?", (self.yuki_id, self.clase_tanaka))
        self.assertTrue(self.peticion("GET", f"/conversaciones/{cid}")["puedeEnviar"])
        self.crear(self.tanaka_id, "yuki", 403)
        self.crear(self.sato_id, "yuki")
        with database.obtener_conexion() as conexion:
            conexion.execute("DELETE FROM matriculas WHERE alumno_id=? AND clase_id=?", (self.yuki_id, clase))
        self.crear(self.yuki_id, codigo=403)
        self.crear(self.hana_id, "yuki", 403)
        self.assertFalse(self.peticion("GET", f"/conversaciones/{cid}")["puedeEnviar"])
        self.peticion("POST", f"/conversaciones/{cid}/mensajes", "yuki", 403, json={"texto":"Bloqueado"})


    def test_22_reintento_idempotente(self):
        conversacion = self.crear(self.tanaka_id)["id"]
        ruta = f"/conversaciones/{conversacion}/mensajes"
        identificador = str(uuid4())
        cuerpo = {"texto": "こんにちは 🌸", "idMensaje": identificador}
        primero = self.peticion("POST", ruta, codigo=201, json=cuerpo)
        segundo = self.peticion("POST", ruta, codigo=201, json=cuerpo)
        self.assertEqual(primero, segundo)
        self.assertEqual(primero["id"], identificador)
        self.assertEqual(self.contar_mensajes(), 1)
        self.peticion("POST", ruta, codigo=409, json={**cuerpo, "texto": "Otro texto"})
        self.peticion("POST", ruta, usuario="tanaka", codigo=409, json=cuerpo)
        otra = self.crear(self.yuki_id)["id"]
        self.peticion("POST", f"/conversaciones/{otra}/mensajes", codigo=409, json=cuerpo)
        self.assertEqual(self.contar_mensajes(), 1)
        # Un envío deliberadamente nuevo con idéntico texto sí debe registrarse.
        nuevo = self.peticion("POST", ruta, codigo=201, json={**cuerpo, "idMensaje": str(uuid4())})
        self.assertNotEqual(nuevo["id"], identificador)
        self.assertEqual(self.contar_mensajes(), 2)

    def test_23_reintento_concurrente(self):
        conversacion = self.crear(self.tanaka_id)["id"]
        ruta = f"{self.ruta}/conversaciones/{conversacion}/mensajes"
        cuerpo = {"texto": "Prueba concurrente", "idMensaje": str(uuid4())}
        headers = self.autenticar("hana")
        def enviar():
            return self.cliente.post(ruta, headers=headers, json=cuerpo)
        a, b = self.ejecutar_concurrentes(enviar, enviar)
        self.assertEqual((a.status_code, b.status_code), (201, 201))
        self.assertEqual(a.json(), b.json())
        self.assertEqual(self.contar_mensajes(), 1)

    def test_24_cursor_continuo_entre_envios(self):
        conversacion = self.crear(self.tanaka_id)["id"]
        antiguos = [self.enviar(conversacion, f"Antiguo {i}") for i in range(7)]
        inicial = self.historial(conversacion, limite=3)
        self.assertEqual([m["id"] for m in inicial["mensajes"]], [m["id"] for m in antiguos[-3:]])
        nuevos = [self.enviar(conversacion, f"Nuevo {i}", "tanaka") for i in range(8)]
        enviado = self.enviar(conversacion, "Mensaje propio posterior")
        cursor = inicial["mensajes"][-1]["id"]
        recibidos = []
        while True:
            pagina = self.historial(conversacion, limite=3, despues_de=cursor)
            recibidos.extend(pagina["mensajes"])
            if not pagina["hayMas"]:
                break
            cursor = pagina["mensajes"][-1]["id"]
        self.assertEqual([m["id"] for m in recibidos], [m["id"] for m in nuevos + [enviado]])
        anteriores = self.historial(conversacion, limite=3, antes_de=inicial["mensajes"][0]["id"])
        self.assertEqual([m["id"] for m in anteriores["mensajes"]], [m["id"] for m in antiguos[1:4]])

    def test_25_reintento_no_elude_permisos(self):
        conversacion = self.crear(self.tanaka_id)["id"]
        ruta = f"/conversaciones/{conversacion}/mensajes"
        cuerpo = {"texto": "Mensaje anterior a la baja", "idMensaje": str(uuid4())}
        self.peticion("POST", ruta, codigo=201, json=cuerpo)
        with database.obtener_conexion() as conexion:
            conexion.execute("DELETE FROM matriculas WHERE alumno_id = ? AND clase_id = ?",
                             (self.hana_id, self.clase_tanaka))
        self.peticion("POST", ruta, codigo=403, json=cuerpo)
        self.assertEqual(self.contar_mensajes(), 1)
        self.assertEqual(self.historial(conversacion)["mensajes"][0]["id"], cuerpo["idMensaje"])

    def test_26_consulta_estado_no_marca_lectura(self):
        cid = self.crear(self.tanaka_id)["id"]
        primero = self.enviar(cid, "Primero")
        segundo = self.enviar(cid, "Segundo", "tanaka")
        ruta = f"/conversaciones/{cid}/estado-mensajes"
        cuerpo = {"mensajeIDs": [primero["id"], segundo["id"]]}
        inicial = self.peticion("POST", ruta, json=cuerpo)
        self.assertEqual(inicial["conversacionID"], cid)
        self.assertTrue(all(m["fechaLectura"] is None for m in inicial["mensajes"]))
        self.assertEqual(self.estadisticas()["mensajesNoLeidos"], 1)
        self.leer(cid, [primero["id"]], "tanaka")
        posterior = self.peticion("POST", ruta, json=cuerpo)
        por_id = {m["id"]: m["fechaLectura"] for m in posterior["mensajes"]}
        self.assertIsNotNone(por_id[primero["id"]])
        self.assertIsNone(por_id[segundo["id"]])
        self.assertEqual(self.estadisticas()["mensajesNoLeidos"], 1)
        self.assertEqual(self.peticion("POST", ruta, "tanaka", json=cuerpo), posterior)

    def test_27_privacidad_estado_mensajes(self):
        cid = self.crear(self.tanaka_id)["id"]
        otro = self.crear(self.yuki_id)["id"]
        m = self.enviar(cid, "Privado")
        ajeno = self.enviar(otro, "Otro")
        ruta = f"/conversaciones/{cid}/estado-mensajes"
        cuerpo = {"mensajeIDs": [m["id"]]}
        for usuario, codigo in [("yuki", 404), ("admin", 403), (None, 401)]:
            self.peticion("POST", ruta, usuario, codigo, json=cuerpo)
        for ids, codigo in [([m["id"], ajeno["id"]], 404), ([str(uuid4())], 404),
                            ([], 422), ([m["id"]]*2, 422), ([str(uuid4()) for _ in range(101)], 422)]:
            self.peticion("POST", ruta, codigo=codigo, json={"mensajeIDs": ids})
        self.assertEqual(self.estadisticas("tanaka")["mensajesNoLeidos"], 1)
        with database.obtener_conexion() as conexion:
            conexion.execute("DELETE FROM matriculas WHERE alumno_id = ? AND clase_id = ?",
                             (self.hana_id, self.clase_tanaka))
        # Una conversación histórica sigue siendo consultable por sus participantes.
        self.peticion("POST", ruta, json=cuerpo)
        self.leer(cid, [m["id"]], "tanaka")
        self.assertEqual(self.estadisticas("tanaka")["mensajesNoLeidos"], 0)

    def test_28_persistencia_reinicio_servidor(self):
        cid = self.crear(self.tanaka_id)["id"]
        otra = self.crear(self.yuki_id)["id"]
        cuerpo = {"texto": "こんにちは — prueba de persistencia", "idMensaje": str(uuid4())}
        ruta = f"/conversaciones/{cid}/mensajes"
        enviado = self.peticion("POST", ruta, codigo=201, json=cuerpo)
        leido = self.enviar(cid, "Respuesta de Tanaka", "tanaka")
        pendiente = self.enviar(otra, "Todavía sin leer", "yuki")
        self.leer(cid, [leido["id"]])
        antes = {u: (self.peticion("GET", "/conversaciones", u), self.estadisticas(u))
                 for u in ("hana", "tanaka", "yuki")}
        historial = self.historial(cid)
        self.assertEqual(self.estadisticas()["mensajesNoLeidos"], 1)
        self.assertIsNotNone(historial["mensajes"][-1]["fechaLectura"])
        for _ in range(2):
            self.ciclo_servidor.close()
            self.cliente = self.ciclo_servidor.enter_context(TestClient(app))
            self.tokens.clear()
            for usuario, (conversaciones, estadisticas) in antes.items():
                self.assertEqual(self.peticion("GET", "/conversaciones", usuario), conversaciones)
                self.assertEqual(self.estadisticas(usuario), estadisticas)
            self.assertEqual(self.historial(cid), historial)
            self.assertEqual(self.historial(otra)["mensajes"][0], pendiente)
            self.assertEqual(self.crear(self.tanaka_id, codigo=200)["id"], cid)
            self.assertEqual(self.peticion("POST", ruta, codigo=201, json=cuerpo), enviado)
            self.assertEqual(self.contar_conversaciones(), 2)
            self.assertEqual(self.contar_mensajes(), 3)
            self.assertTrue(database.comprobar_base_datos())

    def test_29_reasignacion_profesor_desde_api(self):
        cid = self.crear(self.tanaka_id)["id"]
        mensaje = self.enviar(cid, "Antes del cambio de profesor")
        headers = self.autenticar("admin")
        ruta = f"/clases/{self.clase_tanaka}"
        for profesor, permitido in [(self.sato_id, False), (self.tanaka_id, True)]:
            respuesta = self.cliente.put(ruta, headers=headers,
                json={"nombre": "N5", "descripcion": "", "profesorID": profesor})
            self.assertEqual(respuesta.status_code, 200, respuesta.text)
            for usuario, contacto in [("hana", self.tanaka_id), ("tanaka", self.hana_id)]:
                self.assertEqual(self.peticion("GET", f"/conversaciones/{cid}", usuario)["puedeEnviar"], permitido)
                self.assertEqual(contacto in {x["id"] for x in self.peticion("GET", "/contactos", usuario)}, permitido)
                if not permitido:
                    self.crear(contacto, usuario, 403)
                    self.peticion("POST", f"/conversaciones/{cid}/mensajes", usuario, 403, json={"texto": "No autorizado"})
                else:
                    self.assertEqual(self.crear(contacto, usuario, 200)["id"], cid)
            self.assertEqual(self.historial(cid)["mensajes"][0], mensaje)
            self.assertEqual(self.contar_mensajes(), 1)
        self.enviar(cid, "Permiso recuperado", "tanaka")

    def test_31_adjunto_idempotente_historial_y_descarga(self):
        cid = self.crear(self.tanaka_id)["id"]
        mid = str(uuid4())
        ruta = f"/conversaciones/{cid}/adjuntos/{mid}"
        contenido = b"%PDF-1.4\nprueba"
        for _ in range(2):
            dato = self.peticion("POST", ruta, codigo=201, files={"archivo": ("ejercicio.pdf", contenido)})
            self.assertEqual(dato["adjuntoNombre"], "ejercicio.pdf")
            self.assertEqual(dato["adjuntoTamano"], len(contenido))
        self.assertEqual(self.contar_mensajes(), 1)
        historial = self.historial(cid, usuario="tanaka")
        self.assertEqual(historial["mensajes"][0]["id"], mid)
        respuesta = self.cliente.get(self.ruta + ruta, headers=self.autenticar("tanaka"))
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(respuesta.content, contenido)
        self.assertEqual(respuesta.headers["cache-control"], "no-store")
        self.peticion("GET", ruta, usuario="yuki", codigo=404)
        self.peticion("POST", ruta, codigo=409, files={"archivo": ("ejercicio.pdf", b"%PDF-otro")})
        self.peticion("POST", f"/conversaciones/{cid}/mensajes", codigo=409, json={"idMensaje": mid, "texto": "ejercicio.pdf"})

    def test_32_adjunto_formato_y_permisos(self):
        cid = self.crear(self.tanaka_id)["id"]
        ruta = f"/conversaciones/{cid}/adjuntos/{uuid4()}"
        self.peticion("POST", ruta, codigo=415, files={"archivo": ("mal.pdf", b"no pdf")})
        self.peticion("POST", ruta, codigo=400, files={"archivo": ("vacio.pdf", b"")})
        self.peticion("POST", ruta, codigo=413, files={"archivo": ("grande.pdf", b"%PDF-" + b"a" * 10485760)})
        self.peticion("POST", ruta, codigo=201, files={"archivo": ("bien.txt", b"hola")})
        with database.obtener_conexion() as con:
            con.execute("DELETE FROM matriculas WHERE alumno_id=? AND clase_id=?", (self.hana_id, self.clase_tanaka))
        self.peticion("POST", f"/conversaciones/{cid}/adjuntos/{uuid4()}", codigo=403, files={"archivo": ("bien.txt", b"hola")})
        self.assertEqual(self.cliente.get(self.ruta + ruta, headers=self.autenticar("hana")).content, b"hola")

    def test_33_migracion_aditiva_y_persistencia_adjuntos(self):
        cid = self.crear(self.tanaka_id)["id"]
        texto = self.enviar(cid, "Mensaje anterior a la migración")
        self.leer(cid, [texto["id"]], "tanaka")
        with database.obtener_conexion() as con:
            con.execute("DROP TABLE adjuntos_mensajes")
        self.ciclo_servidor.close()
        self.cliente = self.ciclo_servidor.enter_context(TestClient(app))
        self.tokens.clear()
        historial = self.historial(cid)["mensajes"]
        self.assertEqual(historial[0]["id"], texto["id"])
        self.assertIsNotNone(historial[0]["fechaLectura"])
        self.assertIsNone(historial[0]["adjuntoNombre"])
        ruta = f"/conversaciones/{cid}/adjuntos/{uuid4()}"
        contenido = "日本語".encode("utf-8")
        adjunto = self.peticion("POST", ruta, codigo=201, files={"archivo": ("日本語.txt", contenido)})
        self.ciclo_servidor.close()
        self.cliente = self.ciclo_servidor.enter_context(TestClient(app))
        self.tokens.clear()
        self.assertEqual(self.historial(cid)["mensajes"][-1], adjunto)
        self.assertEqual(self.cliente.get(self.ruta + ruta, headers=self.autenticar("tanaka")).content, contenido)
        self.assertTrue(database.comprobar_base_datos())

    def test_34_adjunto_con_texto_y_reintento(self):
        cid = self.crear(self.tanaka_id)["id"]
        mid = str(uuid4())
        ruta = f"/conversaciones/{cid}/adjuntos/{mid}"
        contenido = b"%PDF-1.4\nprueba"
        archivos = {"archivo": ("hiragana_spanish.pdf", contenido, "application/octet-stream")}
        texto = "  Aquí tienes el PDF. 日本語\nEjercicios  "
        for _ in range(2):
            resultado = self.peticion("POST", ruta, codigo=201, files=archivos, data={"texto": texto})
            self.assertEqual(resultado["texto"], texto.strip())
            self.assertEqual(resultado["adjuntoNombre"], "hiragana_spanish.pdf")
        self.assertEqual(self.contar_mensajes(), 1)
        self.assertEqual(self.historial(cid, usuario="tanaka")["mensajes"], [resultado])
        self.assertEqual(self.cliente.get(self.ruta + ruta, headers=self.autenticar("tanaka")).content, contenido)
        self.peticion("POST", ruta, codigo=409, files=archivos, data={"texto": "Otro texto"})
        self.peticion("POST", ruta, codigo=409, files=archivos)
        self.assertEqual(self.estadisticas("tanaka")["mensajesNoLeidos"], 1)
        self.leer(cid, [mid], "tanaka")
        self.assertEqual(self.estadisticas("tanaka")["mensajesNoLeidos"], 0)

    def test_35_adjunto_sin_texto_y_texto_invalido(self):
        cid = self.crear(self.tanaka_id)["id"]
        ruta = f"/conversaciones/{cid}/adjuntos/{uuid4()}"
        archivos = {"archivo": ("hiragana_spanish.pdf", b"%PDF-1.4\nprueba", "application/octet-stream")}
        for texto in ("x" * 4001, "hola\x00mundo"):
            self.peticion("POST", ruta, codigo=422, files=archivos, data={"texto": texto})
        self.assertEqual(self.contar_mensajes(), 0)
        resultado = self.peticion("POST", ruta, codigo=201, files=archivos, data={"texto": ""})
        self.assertEqual(resultado["texto"], "hiragana_spanish.pdf")
        self.assertEqual(self.contar_mensajes(), 1)

    def test_30_sesion_revocada(self):
        cid = self.crear(self.tanaka_id)["id"]
        mensaje = self.enviar(cid, "Mensaje previo", "tanaka")
        headers = self.autenticar("hana")
        respuesta = self.cliente.post("/auth/logout", headers=headers)
        self.assertEqual(respuesta.status_code, 200, respuesta.text)
        base = f"/conversaciones/{cid}"
        operaciones = [("GET", "/contactos", {}), ("GET", "/conversaciones", {}),
            ("POST", "/conversaciones", {"json": {"destinatarioID": self.tanaka_id}}),
            ("GET", base, {}), ("GET", base + "/mensajes", {}),
            ("POST", base + "/mensajes", {"json": {"texto": "No autorizado"}}),
            ("POST", base + "/lectura", {"json": {"mensajeIDs": [mensaje["id"]]}}),
            ("POST", base + "/estado-mensajes", {"json": {"mensajeIDs": [mensaje["id"]]}}),
            ("GET", "/estadisticas", {})]
        for metodo, ruta, argumentos in operaciones:
            with self.subTest(metodo=metodo, ruta=ruta):
                self.peticion(metodo, ruta, codigo=401, **argumentos)
        self.tokens.pop("hana")
        self.assertEqual(self.historial(cid)["mensajes"], [mensaje])
        self.assertEqual(self.estadisticas()["mensajesNoLeidos"], 1)
        self.assertEqual(self.contar_mensajes(), 1)

    def test_37_videos_validos_con_texto_y_privacidad(self):
        import base64
        cid = self.crear(self.tanaka_id)["id"]
        # Dos vídeos H.264 reales de un segundo, generados para esta prueba.
        for extension, b64 in [("mp4", "AAAAIGZ0eXBpc29tAAACAGlzb21pc28yYXZjMW1wNDEAAAMxbW9vdgAAAGxtdmhkAAAAAAAAAAAAAAAAAAAD6AAAA+gAAQAAAQAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgAAAlx0cmFrAAAAXHRraGQAAAADAAAAAAAAAAAAAAABAAAAAAAAA+gAAAAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAACAAAAAgAAAAAAAkZWR0cwAAABxlbHN0AAAAAAAAAAEAAAPoAAAAAAABAAAAAAHUbWRpYQAAACBtZGhkAAAAAAAAAAAAAAAAAABAAAAAQABVxAAAAAAALWhkbHIAAAAAAAAAAHZpZGUAAAAAAAAAAAAAAABWaWRlb0hhbmRsZXIAAAABf21pbmYAAAAUdm1oZAAAAAEAAAAAAAAAAAAAACRkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAAAT9zdGJsAAAAv3N0c2QAAAAAAAAAAQAAAK9hdmMxAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAACAAIABIAAAASAAAAAAAAAABFUxhdmM2MS4xOS4xMDEgbGlieDI2NAAAAAAAAAAAAAAAGP//AAAANWF2Y0MBZAAK/+EAGGdkAAqs2UlsBEAAAAMAQAAAAwEDxIllgAEABmjr48siwP34+AAAAAAQcGFzcAAAAAEAAAABAAAAFGJ0cnQAAAAAAAAWuAAAAAAAAAAYc3R0cwAAAAAAAAABAAAAAgAAIAAAAAAUc3RzcwAAAAAAAAABAAAAAQAAABxzdHNjAAAAAAAAAAEAAAABAAAAAgAAAAEAAAAcc3RzegAAAAAAAAAAAAAAAgAAAsoAAAANAAAAFHN0Y28AAAAAAAAAAQAAA2EAAABhdWR0YQAAAFltZXRhAAAAAAAAACFoZGxyAAAAAAAAAABtZGlyYXBwbAAAAAAAAAAAAAAAACxpbHN0AAAAJKl0b28AAAAcZGF0YQAAAAEAAAAATGF2ZjYxLjcuMTAzAAAACGZyZWUAAALfbWRhdAAAAq0GBf//qdxF6b3m2Ui3lizYINkj7u94MjY0IC0gY29yZSAxNjQgcjMxMDggMzFlMTlmOSAtIEguMjY0L01QRUctNCBBVkMgY29kZWMgLSBDb3B5bGVmdCAyMDAzLTIwMjMgLSBodHRwOi8vd3d3LnZpZGVvbGFuLm9yZy94MjY0Lmh0bWwgLSBvcHRpb25zOiBjYWJhYz0xIHJlZj0zIGRlYmxvY2s9MTowOjAgYW5hbHlzZT0weDM6MHgxMTMgbWU9aGV4IHN1Ym1lPTcgcHN5PTEgcHN5X3JkPTEuMDA6MC4wMCBtaXhlZF9yZWY9MSBtZV9yYW5nZT0xNiBjaHJvbWFfbWU9MSB0cmVsbGlzPTEgOHg4ZGN0PTEgY3FtPTAgZGVhZHpvbmU9MjEsMTEgZmFzdF9wc2tpcD0xIGNocm9tYV9xcF9vZmZzZXQ9LTIgdGhyZWFkcz0xIGxvb2thaGVhZF90aHJlYWRzPTEgc2xpY2VkX3RocmVhZHM9MCBucj0wIGRlY2ltYXRlPTEgaW50ZXJsYWNlZD0wIGJsdXJheV9jb21wYXQ9MCBjb25zdHJhaW5lZF9pbnRyYT0wIGJmcmFtZXM9MyBiX3B5cmFtaWQ9MiBiX2FkYXB0PTEgYl9iaWFzPTAgZGlyZWN0PTEgd2VpZ2h0Yj0xIG9wZW5fZ29wPTAgd2VpZ2h0cD0yIGtleWludD0yNTAga2V5aW50X21pbj0yIHNjZW5lY3V0PTQwIGludHJhX3JlZnJlc2g9MCByY19sb29rYWhlYWQ9NDAgcmM9Y3JmIG1idHJlZT0xIGNyZj0yMy4wIHFjb21wPTAuNjAgcXBtaW49MCBxcG1heD02OSBxcHN0ZXA9NCBpcF9yYXRpbz0xLjQwIGFxPTE6MS4wMACAAAAAFWWIhAAU//73x0/ApurcIsucSQB/4QAAAAlBmiFsQS/+tcA="), ("mov", "AAAAFGZ0eXBxdCAgAAACAHF0ICAAAAAId2lkZQAAAt9tZGF0AAACrQYF//+p3EXpvebZSLeWLNgg2SPu73gyNjQgLSBjb3JlIDE2NCByMzEwOCAzMWUxOWY5IC0gSC4yNjQvTVBFRy00IEFWQyBjb2RlYyAtIENvcHlsZWZ0IDIwMDMtMjAyMyAtIGh0dHA6Ly93d3cudmlkZW9sYW4ub3JnL3gyNjQuaHRtbCAtIG9wdGlvbnM6IGNhYmFjPTEgcmVmPTMgZGVibG9jaz0xOjA6MCBhbmFseXNlPTB4MzoweDExMyBtZT1oZXggc3VibWU9NyBwc3k9MSBwc3lfcmQ9MS4wMDowLjAwIG1peGVkX3JlZj0xIG1lX3JhbmdlPTE2IGNocm9tYV9tZT0xIHRyZWxsaXM9MSA4eDhkY3Q9MSBjcW09MCBkZWFkem9uZT0yMSwxMSBmYXN0X3Bza2lwPTEgY2hyb21hX3FwX29mZnNldD0tMiB0aHJlYWRzPTEgbG9va2FoZWFkX3RocmVhZHM9MSBzbGljZWRfdGhyZWFkcz0wIG5yPTAgZGVjaW1hdGU9MSBpbnRlcmxhY2VkPTAgYmx1cmF5X2NvbXBhdD0wIGNvbnN0cmFpbmVkX2ludHJhPTAgYmZyYW1lcz0zIGJfcHlyYW1pZD0yIGJfYWRhcHQ9MSBiX2JpYXM9MCBkaXJlY3Q9MSB3ZWlnaHRiPTEgb3Blbl9nb3A9MCB3ZWlnaHRwPTIga2V5aW50PTI1MCBrZXlpbnRfbWluPTIgc2NlbmVjdXQ9NDAgaW50cmFfcmVmcmVzaD0wIHJjX2xvb2thaGVhZD00MCByYz1jcmYgbWJ0cmVlPTEgY3JmPTIzLjAgcWNvbXA9MC42MCBxcG1pbj0wIHFwbWF4PTY5IHFwc3RlcD00IGlwX3JhdGlvPTEuNDAgYXE9MToxLjAwAIAAAAAVZYiEABT//vfHT8Cm6twiy5xJAH/hAAAACUGaIWxBL/61wAAAAwhtb292AAAAbG12aGQAAAAAAAAAAAAAAAAAAAPoAAAD6AABAAABAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACAAACdHRyYWsAAABcdGtoZAAAAAMAAAAAAAAAAAAAAAEAAAAAAAAD6AAAAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAEAAAAAAIAAAACAAAAAAACRlZHRzAAAAHGVsc3QAAAAAAAAAAQAAA+gAAAAAAAEAAAAAAextZGlhAAAAIG1kaGQAAAAAAAAAAAAAAAAAAEAAAABAAH//AAAAAAAtaGRscgAAAABtaGxydmlkZQAAAAAAAAAAAAAAAAxWaWRlb0hhbmRsZXIAAAGXbWluZgAAABR2bWhkAAAAAQAAAAAAAAAAAAAALGhkbHIAAAAAZGhscnVybCAAAAAAAAAAAAAAAAALRGF0YUhhbmRsZXIAAAAkZGluZgAAABxkcmVmAAAAAAAAAAEAAAAMdXJsIAAAAAEAAAErc3RibAAAAKtzdHNkAAAAAAAAAAEAAACbYXZjMQAAAAAAAAABAAAAAEZGTVAAAAIAAAACAAAgACAASAAAAEgAAAAAAAAAARVMYXZjNjEuMTkuMTAxIGxpYngyNjQAAAAAAAAAAAAAABj//wAAADVhdmNDAWQACv/hABhnZAAKrNlJbARAAAADAEAAAAMBA8SJZYABAAZo6+PLIsD9+PgAAAAAEHBhc3AAAAABAAAAAQAAABhzdHRzAAAAAAAAAAEAAAACAAAgAAAAABRzdHNzAAAAAAAAAAEAAAABAAAAHHN0c2MAAAAAAAAAAQAAAAEAAAACAAAAAQAAABxzdHN6AAAAAAAAAAAAAAACAAACygAAAA0AAAAUc3RjbwAAAAAAAAABAAAAJAAAACB1ZHRhAAAAGKlzd3IADFXETGF2ZjYxLjcuMTAz")]:
            datos = base64.b64decode(b64)
            ruta = f"/conversaciones/{cid}/adjuntos/{uuid4()}"
            for _ in range(2):
                respuesta = self.peticion("POST", ruta, codigo=201, files={"archivo": ("video." + extension, datos)}, data={"texto": "日本語"})
                self.assertEqual(respuesta["texto"], "日本語")
            self.assertEqual(self.cliente.get(self.ruta + ruta, headers=self.autenticar("tanaka")).content, datos)
            self.peticion("GET", ruta, usuario="yuki", codigo=404)
        self.assertEqual(self.contar_mensajes(), 2)

    def test_38_videos_invalidos_y_limite(self):
        import base64
        cid = self.crear(self.tanaka_id)["id"]
        datos = base64.b64decode("AAAAIGZ0eXBpc29tAAACAGlzb21pc28yYXZjMW1wNDEAAAMxbW9vdgAAAGxtdmhkAAAAAAAAAAAAAAAAAAAD6AAAA+gAAQAAAQAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgAAAlx0cmFrAAAAXHRraGQAAAADAAAAAAAAAAAAAAABAAAAAAAAA+gAAAAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAABAAAAAAAAAAAAAAAAAABAAAAAACAAAAAgAAAAAAAkZWR0cwAAABxlbHN0AAAAAAAAAAEAAAPoAAAAAAABAAAAAAHUbWRpYQAAACBtZGhkAAAAAAAAAAAAAAAAAABAAAAAQABVxAAAAAAALWhkbHIAAAAAAAAAAHZpZGUAAAAAAAAAAAAAAABWaWRlb0hhbmRsZXIAAAABf21pbmYAAAAUdm1oZAAAAAEAAAAAAAAAAAAAACRkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAAAT9zdGJsAAAAv3N0c2QAAAAAAAAAAQAAAK9hdmMxAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAACAAIABIAAAASAAAAAAAAAABFUxhdmM2MS4xOS4xMDEgbGlieDI2NAAAAAAAAAAAAAAAGP//AAAANWF2Y0MBZAAK/+EAGGdkAAqs2UlsBEAAAAMAQAAAAwEDxIllgAEABmjr48siwP34+AAAAAAQcGFzcAAAAAEAAAABAAAAFGJ0cnQAAAAAAAAWuAAAAAAAAAAYc3R0cwAAAAAAAAABAAAAAgAAIAAAAAAUc3RzcwAAAAAAAAABAAAAAQAAABxzdHNjAAAAAAAAAAEAAAABAAAAAgAAAAEAAAAcc3RzegAAAAAAAAAAAAAAAgAAAsoAAAANAAAAFHN0Y28AAAAAAAAAAQAAA2EAAABhdWR0YQAAAFltZXRhAAAAAAAAACFoZGxyAAAAAAAAAABtZGlyYXBwbAAAAAAAAAAAAAAAACxpbHN0AAAAJKl0b28AAAAcZGF0YQAAAAEAAAAATGF2ZjYxLjcuMTAzAAAACGZyZWUAAALfbWRhdAAAAq0GBf//qdxF6b3m2Ui3lizYINkj7u94MjY0IC0gY29yZSAxNjQgcjMxMDggMzFlMTlmOSAtIEguMjY0L01QRUctNCBBVkMgY29kZWMgLSBDb3B5bGVmdCAyMDAzLTIwMjMgLSBodHRwOi8vd3d3LnZpZGVvbGFuLm9yZy94MjY0Lmh0bWwgLSBvcHRpb25zOiBjYWJhYz0xIHJlZj0zIGRlYmxvY2s9MTowOjAgYW5hbHlzZT0weDM6MHgxMTMgbWU9aGV4IHN1Ym1lPTcgcHN5PTEgcHN5X3JkPTEuMDA6MC4wMCBtaXhlZF9yZWY9MSBtZV9yYW5nZT0xNiBjaHJvbWFfbWU9MSB0cmVsbGlzPTEgOHg4ZGN0PTEgY3FtPTAgZGVhZHpvbmU9MjEsMTEgZmFzdF9wc2tpcD0xIGNocm9tYV9xcF9vZmZzZXQ9LTIgdGhyZWFkcz0xIGxvb2thaGVhZF90aHJlYWRzPTEgc2xpY2VkX3RocmVhZHM9MCBucj0wIGRlY2ltYXRlPTEgaW50ZXJsYWNlZD0wIGJsdXJheV9jb21wYXQ9MCBjb25zdHJhaW5lZF9pbnRyYT0wIGJmcmFtZXM9MyBiX3B5cmFtaWQ9MiBiX2FkYXB0PTEgYl9iaWFzPTAgZGlyZWN0PTEgd2VpZ2h0Yj0xIG9wZW5fZ29wPTAgd2VpZ2h0cD0yIGtleWludD0yNTAga2V5aW50X21pbj0yIHNjZW5lY3V0PTQwIGludHJhX3JlZnJlc2g9MCByY19sb29rYWhlYWQ9NDAgcmM9Y3JmIG1idHJlZT0xIGNyZj0yMy4wIHFjb21wPTAuNjAgcXBtaW49MCBxcG1heD02OSBxcHN0ZXA9NCBpcF9yYXRpbz0xLjQwIGFxPTE6MS4wMACAAAAAFWWIhAAU//73x0/ApurcIsucSQB/4QAAAAlBmiFsQS/+tcA=")
        ruta = f"/conversaciones/{cid}/adjuntos/{uuid4()}"
        for nombre, contenido in [("falso.mp4", b"%PDF-1.4"), ("truncado.mp4", datos[:-1]), ("falso.mov", datos)]:
            self.peticion("POST", ruta, codigo=415, files={"archivo": (nombre, contenido)})
        self.peticion("POST", ruta, codigo=413, files={"archivo": ("grande.mp4", b"x" * (10*1024*1024+1))})
        self.assertEqual(self.contar_mensajes(), 0)

if __name__ == "__main__":
    unittest.main()