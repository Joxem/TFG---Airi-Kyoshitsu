from uuid import UUID, uuid4
from fastapi import (
    APIRouter,
    Depends,
    HTTPException,
    Response,
    status
)
from database import obtener_conexion
from auth import generar_hash_contrasena
from schemas import (
    RegistroAlumno,
    RegistroProfesor,
    ActualizarUsuario,
    UsuarioRespuesta,
    RolUsuario,
    ErrorRespuesta
)
from dependencias import (
    obtener_usuario_actual,
    exigir_roles
)
from routers.fotos_perfil import router as router_fotos_perfil
router = APIRouter(
    prefix="/usuarios",
    tags=["Usuarios"]
)
CAMPOS_USUARIO = """
    id,
    nombre,
    apellidos,
    nombre_usuario AS nombreUsuario,
    correo,
    rol,
    nivel_japones AS nivelJapones,
    fecha_creacion AS fechaCreacion,
    debe_cambiar_contrasena AS debeCambiarContrasena
"""
def buscar_usuario(conexion, usuario_id: str):
    return conexion.execute(f"""
        SELECT {CAMPOS_USUARIO}
        FROM usuarios
        WHERE id = ?
    """, (usuario_id,)).fetchone()
def error_usuario_no_encontrado():
    return HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail="El usuario no existe"
    )
def error_permisos():
    return HTTPException(
        status_code=status.HTTP_403_FORBIDDEN,
        detail="No tienes permisos para realizar esta operación"
    )
def comprobar_duplicados(
    conexion,
    correo: str,
    nombre_usuario: str,
    excluir_id: str | None = None
):
    correo_existente = conexion.execute("""
        SELECT id
        FROM usuarios
        WHERE correo = ?
        AND (? IS NULL OR id != ?)
    """, (
        correo,
        excluir_id,
        excluir_id
    )).fetchone()
    if correo_existente is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="El correo electrónico ya está registrado"
        )
    usuario_existente = conexion.execute("""
        SELECT id
        FROM usuarios
        WHERE nombre_usuario = ?
        AND (? IS NULL OR id != ?)
    """, (
        nombre_usuario,
        excluir_id,
        excluir_id
    )).fetchone()
    if usuario_existente is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="El nombre de usuario ya está registrado"
        )
def registrar_usuario(
    datos: RegistroAlumno | RegistroProfesor,
    rol: RolUsuario,
    response: Response
) -> UsuarioRespuesta:
    usuario_id = str(uuid4())
    correo = str(datos.correo)
    contrasena_hash = generar_hash_contrasena(
        datos.contrasena.get_secret_value()
    )
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        comprobar_duplicados(
            conexion,
            correo,
            datos.nombreUsuario
        )
        conexion.execute("""
            INSERT INTO usuarios (
                id,
                nombre,
                apellidos,
                nombre_usuario,
                correo,
                contrasena_hash,
                rol,
                nivel_japones,
                debe_cambiar_contrasena
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, (
            usuario_id,
            datos.nombre,
            datos.apellidos,
            datos.nombreUsuario,
            correo,
            contrasena_hash,
            rol,
            "",
            1
        ))
        usuario = buscar_usuario(
            conexion,
            usuario_id
        )
        resultado = UsuarioRespuesta(**dict(usuario))
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "",
    response_model=list[UsuarioRespuesta],
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def listar_usuarios(
    response: Response,
    rol: RolUsuario | None = None,
    administrador: UsuarioRespuesta = Depends(
        exigir_roles("administrador")
    )
):
    with obtener_conexion() as conexion:
        usuarios = conexion.execute(f"""
            SELECT {CAMPOS_USUARIO}
            FROM usuarios
            WHERE (? IS NULL OR rol = ?)
            ORDER BY
                nombre COLLATE NOCASE,
                apellidos COLLATE NOCASE,
                id
        """, (rol, rol)).fetchall()
        resultado = [
            UsuarioRespuesta(**dict(usuario))
            for usuario in usuarios
        ]
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.post(
    "/alumnos",
    response_model=UsuarioRespuesta,
    status_code=status.HTTP_201_CREATED,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        409: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def registrar_alumno(
    datos: RegistroAlumno,
    response: Response,
    administrador: UsuarioRespuesta = Depends(
        exigir_roles("administrador")
    )
):
    return registrar_usuario(
        datos,
        "alumno",
        response
    )
@router.post(
    "/profesores",
    response_model=UsuarioRespuesta,
    status_code=status.HTTP_201_CREATED,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        409: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def registrar_profesor(
    datos: RegistroProfesor,
    response: Response,
    administrador: UsuarioRespuesta = Depends(
        exigir_roles("administrador")
    )
):
    return registrar_usuario(
        datos,
        "profesor",
        response
    )
@router.get(
    "/{usuario_id}",
    response_model=UsuarioRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def consultar_usuario(
    usuario_id: UUID,
    response: Response,
    usuario_actual: UsuarioRespuesta = Depends(
        obtener_usuario_actual
    )
):
    if (
        usuario_actual.rol != "administrador"
        and usuario_actual.id != usuario_id
    ):
        raise error_permisos()
    with obtener_conexion() as conexion:
        usuario = buscar_usuario(
            conexion,
            str(usuario_id)
        )
        if usuario is None:
            raise error_usuario_no_encontrado()
        resultado = UsuarioRespuesta(**dict(usuario))
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.put(
    "/{usuario_id}",
    response_model=UsuarioRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        400: {"model": ErrorRespuesta},
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        409: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def actualizar_usuario(
    usuario_id: UUID,
    datos: ActualizarUsuario,
    response: Response,
    administrador: UsuarioRespuesta = Depends(
        exigir_roles("administrador")
    )
):
    identificador = str(usuario_id)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        usuario_original = buscar_usuario(
            conexion,
            identificador
        )
        if usuario_original is None:
            raise error_usuario_no_encontrado()
        if (
            usuario_original["rol"] == "administrador"
            and administrador.id != usuario_id
        ):
            raise error_permisos()
        if usuario_original["rol"] == "alumno":
            if (
                not datos.nombreUsuario.isascii()
                or not datos.nombreUsuario.isdigit()
            ):
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="El número de estudiante debe contener solo dígitos"
                )
        comprobar_duplicados(
            conexion,
            str(datos.correo),
            datos.nombreUsuario,
            excluir_id=identificador
        )
        conexion.execute("""
            UPDATE usuarios
            SET
                nombre = ?,
                apellidos = ?,
                nombre_usuario = ?,
                correo = ?
            WHERE id = ?
        """, (
            datos.nombre,
            datos.apellidos,
            datos.nombreUsuario,
            str(datos.correo),
            identificador
        ))
        usuario_actualizado = buscar_usuario(
            conexion,
            identificador
        )
        resultado = UsuarioRespuesta(
            **dict(usuario_actualizado)
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado

router.include_router(router_fotos_perfil)