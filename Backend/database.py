import sqlite3
from pathlib import Path
from contextlib import contextmanager
DIRECTORIO_BASE = Path(__file__).resolve().parent
DIRECTORIO_DATOS = DIRECTORIO_BASE / "data"
RUTA_BASE_DATOS = DIRECTORIO_DATOS / "airi_kyoshitsu.db"
RUTA_ESQUEMA = DIRECTORIO_BASE / "schema.sql"
@contextmanager
def obtener_conexion():
    DIRECTORIO_DATOS.mkdir(parents=True, exist_ok=True)
    conexion = sqlite3.connect(RUTA_BASE_DATOS, timeout=5.0)
    try:
        conexion.row_factory = sqlite3.Row
        conexion.execute("PRAGMA foreign_keys = ON")
        with conexion:
            yield conexion
    finally:
        conexion.close()
def inicializar_base_datos():
    esquema = RUTA_ESQUEMA.read_text(encoding="utf-8")
    with obtener_conexion() as conexion:
        conexion.executescript(esquema)
def comprobar_base_datos() -> bool:
    with obtener_conexion() as conexion:
        resultado = conexion.execute("PRAGMA quick_check").fetchone()
        errores_relaciones = conexion.execute(
            "PRAGMA foreign_key_check"
        ).fetchone()
        return (
            resultado is not None
            and resultado[0] == "ok"
            and errores_relaciones is None
        )
def obtener_tablas() -> list[str]:
    with obtener_conexion() as conexion:
        tablas = conexion.execute("""
            SELECT name
            FROM sqlite_master
            WHERE type = 'table'
            AND name NOT LIKE 'sqlite_%'
            ORDER BY name
        """).fetchall()
        return [tabla["name"] for tabla in tablas]