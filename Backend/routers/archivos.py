from pathlib import PurePath
from urllib.parse import quote
from unicodedata import category
from uuid import UUID
from fastapi import (
    APIRouter,
    Depends,
    File,
    HTTPException,
    Response,
    UploadFile,
    status
)
from database import obtener_conexion
from schemas import UsuarioRespuesta, ErrorRespuesta
from schemas_tareas import TareaRespuesta
from dependencias import (
    exigir_roles,
    obtener_usuario_actual
)
from routers.clases import puede_acceder_clase
from routers.tareas import (
    obtener_tarea_y_clase,
    comprobar_gestion_tareas,
    error_permisos_tarea,
    buscar_tarea
)
router = APIRouter(
    tags=["Archivos"]
)
TAMANO_MAXIMO_ARCHIVO = 10 * 1024 * 1024
EXTENSIONES_PERMITIDAS = {
    ".pdf",
    ".png",
    ".jpg",
    ".jpeg",
    ".txt"
}
def error_archivo_no_encontrado():
    return HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail="No existe ningún archivo adjunto"
    )
def error_formato_archivo():
    return HTTPException(
        status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
        detail="El formato del archivo no está permitido"
    )
def validar_nombre_archivo(nombre: str) -> str:
    nombre = nombre.strip()
    if (
        not nombre
        or len(nombre) > 180
        or nombre in {".", ".."}
        or "/" in nombre
        or "\\" in nombre
        or ":" in nombre
        or any(
            category(caracter).startswith("C")
            for caracter in nombre
        )
    ):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El nombre del archivo no es válido"
        )
    extension = PurePath(nombre).suffix.lower()
    if extension not in EXTENSIONES_PERMITIDAS:
        raise error_formato_archivo()
    return nombre
def validar_contenido_archivo(
    nombre: str,
    contenido: bytes
):
    extension = PurePath(nombre).suffix.lower()
    if extension == ".pdf":
        if not contenido.startswith(b"%PDF-"):
            raise error_formato_archivo()
    elif extension == ".png":
        if not contenido.startswith(b"\x89PNG\r\n\x1a\n"):
            raise error_formato_archivo()
    elif extension in {".jpg", ".jpeg"}:
        if not contenido.startswith(b"\xff\xd8\xff"):
            raise error_formato_archivo()
    elif extension == ".txt":
        try:
            texto = contenido.decode("utf-8")
        except UnicodeDecodeError:
            raise error_formato_archivo()
        if "\x00" in texto:
            raise error_formato_archivo()
    else:
        raise error_formato_archivo()
def leer_archivo(archivo: UploadFile) -> tuple[str, bytes]:
    nombre = validar_nombre_archivo(
        archivo.filename or ""
    )
    contenido = archivo.file.read(
        TAMANO_MAXIMO_ARCHIVO + 1
    )
    if not contenido:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El archivo está vacío"
        )
    if len(contenido) > TAMANO_MAXIMO_ARCHIVO:
        raise HTTPException(
            status_code=status.HTTP_413_CONTENT_TOO_LARGE,
            detail="El archivo supera el tamaño máximo de 10 MiB"
        )
    validar_contenido_archivo(
        nombre,
        contenido
    )
    return nombre, contenido
def respuesta_archivo(
    nombre: str,
    contenido: bytes
) -> Response:
    nombre_codificado = quote(
        nombre,
        safe=""
    )
    extension = PurePath(nombre).suffix.lower()
    return Response(
        content=contenido,
        media_type="application/octet-stream",
        headers={
            "Content-Disposition": (
                f'attachment; filename="archivo{extension}"; '
                f"filename*=UTF-8''{nombre_codificado}"
            ),
            "Cache-Control": "no-store",
            "X-Content-Type-Options": "nosniff"
        }
    )
@router.put(
    "/tareas/{tarea_id}/archivo",
    response_model=TareaRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        400: {"model": ErrorRespuesta},
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        413: {"model": ErrorRespuesta},
        415: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def subir_archivo_tarea(
    tarea_id: UUID,
    response: Response,
    archivo: UploadFile = File(...),
    profesor: UsuarioRespuesta = Depends(
        exigir_roles("profesor")
    )
):
    identificador = str(tarea_id)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        tarea, clase = obtener_tarea_y_clase(
            conexion,
            identificador
        )
        comprobar_gestion_tareas(
            conexion,
            clase,
            profesor
        )
    nombre, contenido = leer_archivo(
        archivo
    )
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        tarea, clase = obtener_tarea_y_clase(
            conexion,
            identificador
        )
        comprobar_gestion_tareas(
            conexion,
            clase,
            profesor
        )
        conexion.execute("""
            UPDATE tareas
            SET
                nombre_archivo = ?,
                contenido_archivo = ?
            WHERE id = ?
        """, (
            nombre,
            contenido,
            identificador
        ))
        tarea_actualizada = buscar_tarea(
            conexion,
            identificador
        )
        resultado = TareaRespuesta(
            **dict(tarea_actualizada)
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "/tareas/{tarea_id}/archivo",
    response_class=Response,
    status_code=status.HTTP_200_OK,
    responses={
        200: {
            "description": "Contenido del archivo",
            "content": {
                "application/octet-stream": {
                    "schema": {
                        "type": "string",
                        "format": "binary"
                    }
                }
            }
        },
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def descargar_archivo_tarea(
    tarea_id: UUID,
    usuario: UsuarioRespuesta = Depends(
        obtener_usuario_actual
    )
):
    identificador = str(tarea_id)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        tarea, clase = obtener_tarea_y_clase(
            conexion,
            identificador
        )
        if not puede_acceder_clase(
            conexion,
            clase,
            usuario
        ):
            raise error_permisos_tarea()
        archivo = conexion.execute("""
            SELECT
                nombre_archivo,
                contenido_archivo
            FROM tareas
            WHERE id = ?
        """, (identificador,)).fetchone()
        if (
            archivo is None
            or archivo["nombre_archivo"] is None
            or archivo["contenido_archivo"] is None
        ):
            raise error_archivo_no_encontrado()
        nombre = archivo["nombre_archivo"]
        contenido = archivo["contenido_archivo"]
    return respuesta_archivo(
        nombre,
        contenido
    )
@router.delete(
    "/tareas/{tarea_id}/archivo",
    status_code=status.HTTP_204_NO_CONTENT,
    response_class=Response,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def eliminar_archivo_tarea(
    tarea_id: UUID,
    profesor: UsuarioRespuesta = Depends(
        exigir_roles("profesor")
    )
):
    identificador = str(tarea_id)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        tarea, clase = obtener_tarea_y_clase(
            conexion,
            identificador
        )
        comprobar_gestion_tareas(
            conexion,
            clase,
            profesor
        )
        if tarea["nombreArchivo"] is None:
            raise error_archivo_no_encontrado()
        conexion.execute("""
            UPDATE tareas
            SET
                nombre_archivo = NULL,
                contenido_archivo = NULL
            WHERE id = ?
        """, (identificador,))
    return Response(
        status_code=status.HTTP_204_NO_CONTENT,
        headers={"Cache-Control": "no-store"}
    )