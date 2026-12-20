import unittest
from io import BytesIO
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
from uuid import uuid4
from PIL import Image
from fastapi.testclient import TestClient
import database
from main import app
from auth import generar_hash_contrasena
class TestFotosPerfil(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.contrasena = "FotografiaPrueba2026!"
        cls.contrasena_hash = generar_hash_contrasena(
            cls.contrasena
        )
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
        self.cliente = self.enterContext(
            TestClient(app)
        )
        self.admin_id = str(uuid4())
        self.alumno_id = str(uuid4())
        self.profesor_id = str(uuid4())
        self.alumno_temporal_id = str(uuid4())
        self.admin_correo = "admin@example.com"
        self.alumno_correo = "hana@example.com"
        self.profesor_correo = "tanaka@example.com"
        self.alumno_temporal_correo = "akira@example.com"
        self.crear_usuario(
            self.admin_id,
            "Administrador",
            "Prueba",
            "admin",
            self.admin_correo,
            "administrador"
        )
        self.crear_usuario(
            self.alumno_id,
            "Hana",
            "Suzuki",
            "12345678",
            self.alumno_correo,
            "alumno"
        )
        self.crear_usuario(
            self.profesor_id,
            "Kenta",
            "Tanaka",
            "tanaka",
            self.profesor_correo,
            "profesor"
        )
        self.crear_usuario(
            self.alumno_temporal_id,
            "Akira",
            "Nakamura",
            "87654321",
            self.alumno_temporal_correo,
            "alumno",
            cambio_pendiente=True
        )
        self.ruta_foto_propia = "/usuarios/me/foto"
        self.ruta_foto_alumno = (
            f"/usuarios/{self.alumno_id}/foto"
        )
    def crear_usuario(
        self,
        usuario_id,
        nombre,
        apellidos,
        nombre_usuario,
        correo,
        rol,
        cambio_pendiente=False
    ):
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
                usuario_id,
                nombre,
                apellidos,
                nombre_usuario,
                correo,
                self.contrasena_hash,
                rol,
                int(cambio_pendiente)
            ))
    def iniciar_sesion(self, correo):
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
        return {
            "Authorization": (
                f"Bearer {respuesta.json()['access_token']}"
            )
        }
    def generar_imagen(
        self,
        formato="JPEG",
        dimensiones=(300, 300),
        color=(180, 120, 90),
        exif=None
    ):
        imagen = Image.new(
            "RGB",
            dimensiones,
            color
        )
        salida = BytesIO()
        opciones = {}
        if exif is not None:
            opciones["exif"] = exif
        imagen.save(
            salida,
            format=formato,
            **opciones
        )
        imagen.close()
        return salida.getvalue()
    def subir_foto(
        self,
        cabeceras,
        contenido=None,
        nombre="perfil.jpg",
        tipo="image/jpeg"
    ):
        if contenido is None:
            contenido = self.generar_imagen()
        return self.cliente.put(
            self.ruta_foto_propia,
            headers=cabeceras,
            files={
                "archivo": (
                    nombre,
                    contenido,
                    tipo
                )
            }
        )
    def obtener_foto_bd(self, usuario_id):
        with database.obtener_conexion() as conexion:
            registro = conexion.execute("""
                SELECT foto_perfil
                FROM usuarios
                WHERE id = ?
            """, (usuario_id,)).fetchone()
        self.assertIsNotNone(registro)
        return registro["foto_perfil"]
    def comprobar_jpeg(self, contenido):
        self.assertIsInstance(contenido, bytes)
        self.assertGreater(len(contenido), 0)
        with Image.open(BytesIO(contenido)) as imagen:
            self.assertEqual(imagen.format, "JPEG")
            imagen.verify()
    def test_01_subir_fotografia_jpeg(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        respuesta = self.subir_foto(cabeceras)
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.json()["mensaje"],
            "Fotografía de perfil actualizada correctamente"
        )
        self.assertEqual(
            respuesta.headers.get("Cache-Control"),
            "no-store"
        )
        fotografia = self.obtener_foto_bd(
            self.alumno_id
        )
        self.comprobar_jpeg(fotografia)
    def test_02_convertir_png(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        contenido = self.generar_imagen(
            formato="PNG"
        )
        respuesta = self.subir_foto(
            cabeceras,
            contenido,
            nombre="perfil.png",
            tipo="image/png"
        )
        self.assertEqual(respuesta.status_code, 200)
        self.comprobar_jpeg(
            self.obtener_foto_bd(self.alumno_id)
        )
    def test_03_reducir_resolucion(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        contenido = self.generar_imagen(
            dimensiones=(1600, 1200)
        )
        respuesta = self.subir_foto(
            cabeceras,
            contenido
        )
        self.assertEqual(respuesta.status_code, 200)
        fotografia = self.obtener_foto_bd(
            self.alumno_id
        )
        with Image.open(BytesIO(fotografia)) as imagen:
            self.assertEqual(
                imagen.size,
                (800, 600)
            )
    def test_04_eliminar_metadatos(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        exif = Image.Exif()
        exif[270] = "Fotografia privada de prueba"
        exif[315] = "Autor de prueba"
        exif[274] = 6
        contenido = self.generar_imagen(
            dimensiones=(300, 200),
            exif=exif
        )
        respuesta = self.subir_foto(
            cabeceras,
            contenido
        )
        self.assertEqual(respuesta.status_code, 200)
        fotografia = self.obtener_foto_bd(
            self.alumno_id
        )
        with Image.open(BytesIO(fotografia)) as imagen:
            self.assertEqual(
                len(imagen.getexif()),
                0
            )
            self.assertEqual(
                imagen.size,
                (200, 300)
            )
    def test_05_consultar_fotografia(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        respuesta = self.subir_foto(cabeceras)
        self.assertEqual(respuesta.status_code, 200)
        respuesta = self.cliente.get(
            self.ruta_foto_alumno,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.headers.get("Content-Type"),
            "image/jpeg"
        )
        self.assertEqual(
            respuesta.headers.get("Cache-Control"),
            "no-store"
        )
        self.assertEqual(
            respuesta.headers.get(
                "X-Content-Type-Options"
            ),
            "nosniff"
        )
        self.assertEqual(
            respuesta.content,
            self.obtener_foto_bd(self.alumno_id)
        )
    def test_06_sustituir_fotografia(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        primera = self.generar_imagen(
            color=(255, 0, 0)
        )
        segunda = self.generar_imagen(
            color=(0, 0, 255)
        )
        respuesta = self.subir_foto(
            cabeceras,
            primera
        )
        self.assertEqual(respuesta.status_code, 200)
        fotografia_original = self.obtener_foto_bd(
            self.alumno_id
        )
        respuesta = self.subir_foto(
            cabeceras,
            segunda
        )
        self.assertEqual(respuesta.status_code, 200)
        fotografia_actualizada = self.obtener_foto_bd(
            self.alumno_id
        )
        self.assertNotEqual(
            fotografia_original,
            fotografia_actualizada
        )
        respuesta = self.cliente.get(
            self.ruta_foto_alumno,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.content,
            fotografia_actualizada
        )
    def test_07_persistencia_fotografia(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        respuesta = self.subir_foto(cabeceras)
        self.assertEqual(respuesta.status_code, 200)
        fotografia_original = self.obtener_foto_bd(
            self.alumno_id
        )
        respuesta = self.cliente.post(
            "/auth/logout",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 200)
        respuesta = self.cliente.get(
            self.ruta_foto_alumno,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 401)
        nuevas_cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        respuesta = self.cliente.get(
            self.ruta_foto_alumno,
            headers=nuevas_cabeceras
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.content,
            fotografia_original
        )
    def test_08_eliminar_fotografia(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        respuesta = self.subir_foto(cabeceras)
        self.assertEqual(respuesta.status_code, 200)
        respuesta = self.cliente.delete(
            self.ruta_foto_propia,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 204)
        self.assertEqual(respuesta.content, b"")
        self.assertIsNone(
            self.obtener_foto_bd(self.alumno_id)
        )
        respuesta = self.cliente.get(
            self.ruta_foto_alumno,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 404)
    def test_09_eliminacion_idempotente(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        respuesta = self.subir_foto(cabeceras)
        self.assertEqual(respuesta.status_code, 200)
        for _ in range(2):
            respuesta = self.cliente.delete(
                self.ruta_foto_propia,
                headers=cabeceras
            )
            self.assertEqual(
                respuesta.status_code,
                204
            )
        self.assertIsNone(
            self.obtener_foto_bd(self.alumno_id)
        )
    def test_10_fotografia_inexistente(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        respuesta = self.cliente.get(
            self.ruta_foto_alumno,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 404)
        self.assertEqual(
            respuesta.json()["detail"],
            "El usuario no tiene fotografía de perfil"
        )
    def test_11_usuario_inexistente(self):
        cabeceras = self.iniciar_sesion(
            self.admin_correo
        )
        respuesta = self.cliente.get(
            f"/usuarios/{uuid4()}/foto",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 404)
        self.assertEqual(
            respuesta.json()["detail"],
            "El usuario no existe"
        )
    def test_12_formato_incorrecto(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        respuesta = self.subir_foto(cabeceras)
        self.assertEqual(respuesta.status_code, 200)
        fotografia_original = self.obtener_foto_bd(
            self.alumno_id
        )
        archivos = [
            (
                "prueba.txt",
                b"Contenido de texto",
                "text/plain"
            ),
            (
                "falso.jpg",
                b"Esto no es una imagen",
                "image/jpeg"
            ),
            (
                "imagen.gif",
                self.generar_imagen(formato="GIF"),
                "image/gif"
            )
        ]
        for nombre, contenido, tipo in archivos:
            with self.subTest(archivo=nombre):
                respuesta = self.subir_foto(
                    cabeceras,
                    contenido,
                    nombre=nombre,
                    tipo=tipo
                )
                self.assertEqual(
                    respuesta.status_code,
                    415
                )
        respuesta = self.cliente.put(
            self.ruta_foto_propia,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 422)
        self.assertEqual(
            self.obtener_foto_bd(self.alumno_id),
            fotografia_original
        )
    def test_13_archivo_vacio(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        respuesta = self.subir_foto(
            cabeceras,
            b""
        )
        self.assertEqual(respuesta.status_code, 400)
        self.assertIsNone(
            self.obtener_foto_bd(self.alumno_id)
        )
    def test_14_tamano_excesivo(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        contenido = b"A" * (2 * 1024 * 1024 + 1)
        respuesta = self.subir_foto(
            cabeceras,
            contenido
        )
        self.assertEqual(respuesta.status_code, 413)
        self.assertIsNone(
            self.obtener_foto_bd(self.alumno_id)
        )
    def test_15_dimensiones_excesivas(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_correo
        )
        contenido = self.generar_imagen(
            dimensiones=(2001, 1000)
        )
        respuesta = self.subir_foto(
            cabeceras,
            contenido
        )
        self.assertEqual(respuesta.status_code, 400)
        self.assertIsNone(
            self.obtener_foto_bd(self.alumno_id)
        )
    def test_16_acceso_no_autenticado(self):
        for cabeceras in [
            {},
            {"Authorization": "Bearer token_invalido"},
            {"Authorization": f"Bearer {'A' * 43}"}
        ]:
            with self.subTest(cabeceras=cabeceras):
                respuesta = self.cliente.get(
                    self.ruta_foto_alumno,
                    headers=cabeceras
                )
                self.assertEqual(
                    respuesta.status_code,
                    401
                )
                respuesta = self.subir_foto(
                    cabeceras
                )
                self.assertEqual(
                    respuesta.status_code,
                    401
                )
                respuesta = self.cliente.delete(
                    self.ruta_foto_propia,
                    headers=cabeceras
                )
                self.assertEqual(
                    respuesta.status_code,
                    401
                )
        self.assertIsNone(
            self.obtener_foto_bd(self.alumno_id)
        )
    def test_17_permisos_por_rol(self):
        cabeceras_alumno = self.iniciar_sesion(
            self.alumno_correo
        )
        cabeceras_profesor = self.iniciar_sesion(
            self.profesor_correo
        )
        cabeceras_admin = self.iniciar_sesion(
            self.admin_correo
        )
        usuarios = [
            (
                self.alumno_id,
                cabeceras_alumno,
                (255, 0, 0)
            ),
            (
                self.profesor_id,
                cabeceras_profesor,
                (0, 255, 0)
            ),
            (
                self.admin_id,
                cabeceras_admin,
                (0, 0, 255)
            )
        ]
        for usuario_id, cabeceras, color in usuarios:
            respuesta = self.subir_foto(
                cabeceras,
                self.generar_imagen(color=color)
            )
            self.assertEqual(respuesta.status_code, 200)
            respuesta = self.cliente.get(
                f"/usuarios/{usuario_id}/foto",
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 200)
            self.assertEqual(
                respuesta.content,
                self.obtener_foto_bd(usuario_id)
            )
        fotografia_alumno = self.obtener_foto_bd(
            self.alumno_id
        )
        respuesta = self.cliente.get(
            self.ruta_foto_alumno,
            headers=cabeceras_profesor
        )
        self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.get(
            f"/usuarios/{self.profesor_id}/foto",
            headers=cabeceras_alumno
        )
        self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.get(
            self.ruta_foto_alumno,
            headers=cabeceras_admin
        )
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(
            respuesta.content,
            fotografia_alumno
        )
        for cabeceras in [
            cabeceras_profesor,
            cabeceras_admin
        ]:
            respuesta = self.cliente.put(
                self.ruta_foto_alumno,
                headers=cabeceras,
                files={
                    "archivo": (
                        "perfil.jpg",
                        self.generar_imagen(),
                        "image/jpeg"
                    )
                }
            )
            self.assertEqual(respuesta.status_code, 405)
            respuesta = self.cliente.delete(
                self.ruta_foto_alumno,
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 405)
        for usuario_id, cabeceras, _ in usuarios[1:]:
            respuesta = self.cliente.delete(
                self.ruta_foto_propia,
                headers=cabeceras
            )
            self.assertEqual(respuesta.status_code, 204)
            self.assertIsNone(
                self.obtener_foto_bd(usuario_id)
            )
        self.assertEqual(
            self.obtener_foto_bd(self.alumno_id),
            fotografia_alumno
        )
    def test_18_contrasena_temporal(self):
        cabeceras = self.iniciar_sesion(
            self.alumno_temporal_correo
        )
        respuesta = self.cliente.get(
            f"/usuarios/{self.alumno_temporal_id}/foto",
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 403)
        respuesta = self.subir_foto(cabeceras)
        self.assertEqual(respuesta.status_code, 403)
        respuesta = self.cliente.delete(
            self.ruta_foto_propia,
            headers=cabeceras
        )
        self.assertEqual(respuesta.status_code, 403)
        self.assertIsNone(
            self.obtener_foto_bd(
                self.alumno_temporal_id
            )
        )
if __name__ == "__main__":
    unittest.main()