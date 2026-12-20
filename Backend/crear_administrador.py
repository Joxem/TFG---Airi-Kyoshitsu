import sqlite3
from uuid import uuid4
from getpass import getpass
from pydantic import ValidationError
from database import (
    inicializar_base_datos,
    obtener_conexion
)
from auth import generar_hash_contrasena
from schemas import RegistroAdministrador
def crear_administrador():
    inicializar_base_datos()
    with obtener_conexion() as conexion:
        administrador = conexion.execute("""
            SELECT id
            FROM usuarios
            WHERE rol = 'administrador'
            LIMIT 1
        """).fetchone()
        if administrador is not None:
            print("Ya existe una cuenta administrativa.")
            return
    print("====================================")
    print("Airi Kyoshitsu - Administrador")
    print("愛理教室")
    print("====================================")
    nombre = input("Nombre: ")
    apellidos = input("Apellidos: ")
    nombre_usuario = input("Nombre de usuario: ")
    correo = input("Correo electrónico: ")
    contrasena = getpass("Contraseña: ")
    repetir_contrasena = getpass("Repetir contraseña: ")
    if contrasena != repetir_contrasena:
        print("Error: las contraseñas no coinciden.")
        return
    try:
        datos = RegistroAdministrador(
            nombre=nombre,
            apellidos=apellidos,
            nombreUsuario=nombre_usuario,
            correo=correo,
            contrasena=contrasena
        )
    except ValidationError as error:
        print("Error de validación:")
        for detalle in error.errors(include_input=False):
            campo = ".".join(map(str, detalle["loc"]))
            print(f"- Revisa el campo: {campo}")
        return
    administrador_id = str(uuid4())
    contrasena_hash = generar_hash_contrasena(
        datos.contrasena.get_secret_value()
    )
    try:
        with obtener_conexion() as conexion:
            conexion.execute("BEGIN IMMEDIATE")
            administrador = conexion.execute("""
                SELECT id
                FROM usuarios
                WHERE rol = 'administrador'
                LIMIT 1
            """).fetchone()
            if administrador is not None:
                print("Ya existe una cuenta administrativa.")
                return
            conexion.execute("""
                INSERT INTO usuarios (
                    id,
                    nombre,
                    apellidos,
                    nombre_usuario,
                    correo,
                    contrasena_hash,
                    rol,
                    nivel_japones
                )
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """, (
                administrador_id,
                datos.nombre,
                datos.apellidos,
                datos.nombreUsuario,
                str(datos.correo),
                contrasena_hash,
                "administrador",
                ""
            ))
    except sqlite3.IntegrityError:
        print("Error: los datos están duplicados o no son válidos.")
        return
    print("====================================")
    print("Administrador creado correctamente.")
    print(f"ID: {administrador_id}")
    print(f"Usuario: {datos.nombreUsuario}")
    print(f"Correo: {datos.correo}")
    print("Rol: administrador")
    print("====================================")
if __name__ == "__main__":
    try:
        crear_administrador()
    except (KeyboardInterrupt, EOFError):
        print("\nOperación cancelada.")
    except (sqlite3.Error, OSError):
        print("Error al acceder a la base de datos.")