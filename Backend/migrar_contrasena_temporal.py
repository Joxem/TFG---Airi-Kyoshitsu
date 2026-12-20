import sqlite3
from datetime import datetime
from contextlib import closing
from database import RUTA_BASE_DATOS
def migrar_base_datos():
    if not RUTA_BASE_DATOS.is_file():
        raise FileNotFoundError("No se encuentra la base de datos.")
    with closing(sqlite3.connect(RUTA_BASE_DATOS)) as conexion:
        conexion.execute("PRAGMA foreign_keys = ON")
        columnas = conexion.execute(
            "PRAGMA table_info(usuarios)"
        ).fetchall()
        nombres_columnas = {columna[1] for columna in columnas}
        if not columnas:
            raise RuntimeError("No existe la tabla usuarios.")
        if "debe_cambiar_contrasena" in nombres_columnas:
            print("La migración ya se ha realizado anteriormente.")
            return
        integridad = conexion.execute(
            "PRAGMA quick_check"
        ).fetchone()
        if integridad is None or integridad[0] != "ok":
            raise RuntimeError("La base de datos presenta errores de integridad.")
        numero_usuarios = conexion.execute(
            "SELECT COUNT(*) FROM usuarios"
        ).fetchone()[0]
        fecha = datetime.now().strftime("%Y%m%d_%H%M%S_%f")
        ruta_copia = RUTA_BASE_DATOS.parent / f"copia_seguridad_{fecha}.db"
        with closing(sqlite3.connect(ruta_copia)) as copia:
            conexion.backup(copia)
        print(f"Copia de seguridad creada: {ruta_copia}")
        with conexion:
            conexion.execute("BEGIN IMMEDIATE")
            conexion.execute("""
                ALTER TABLE usuarios
                ADD COLUMN debe_cambiar_contrasena
                INTEGER NOT NULL DEFAULT 0
                CHECK (debe_cambiar_contrasena IN (0, 1))
            """)
            numero_usuarios_actual = conexion.execute(
                "SELECT COUNT(*) FROM usuarios"
            ).fetchone()[0]
            if numero_usuarios_actual != numero_usuarios:
                raise RuntimeError("El número de usuarios ha cambiado.")
            errores = conexion.execute(
                "PRAGMA foreign_key_check"
            ).fetchall()
            if errores:
                raise RuntimeError("Se han detectado errores en las relaciones.")
            integridad = conexion.execute(
                "PRAGMA quick_check"
            ).fetchone()
            if integridad is None or integridad[0] != "ok":
                raise RuntimeError("La migración no supera la comprobación de integridad.")
        print("Migración realizada correctamente.")
        print(f"Usuarios conservados: {numero_usuarios}")
        print("Nueva columna: debe_cambiar_contrasena")
        print("Valor inicial de los usuarios existentes: 0")
if __name__ == "__main__":
    migrar_base_datos()