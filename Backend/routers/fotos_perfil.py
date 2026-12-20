from io import BytesIO
from uuid import UUID
from PIL import Image, ImageOps, UnidentifiedImageError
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
from schemas import (
    UsuarioRespuesta,
    MensajeRespuesta,
    ErrorRespuesta
)
from dependencias import obtener_usuario_actual
router = APIRouter()
TAMANO_MAXIMO_FOTO = 2 * 1024 * 1024
DIMENSION_MAXIMA_ENTRADA = 2000
DIMENSION_MAXIMA_SALIDA = 800
CALIDAD_JPEG = 85
FORMATOS_PERMITIDOS = ["JPEG", "PNG"]
def error_usuario_no_encontrado():
    return HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail="El usuario no existe"
    )
def error_foto_no_encontrada():
    return HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail="El usuario no tiene fotografía de perfil"
    )
def error_permisos_foto():
    return HTTPException(
        status_code=status.HTTP_403_FORBIDDEN,
        detail="No tienes permisos para acceder a esta fotografía"
    )
def error_formato_foto():
    return HTTPException(
        status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
        detail="La fotografía debe ser una imagen JPEG o PNG válida"
    )
def validar_dimensiones(imagen: Image.Image):
    ancho, alto = imagen.size
    if (
        ancho <= 0
        or alto <= 0
        or ancho > DIMENSION_MAXIMA_ENTRADA
        or alto > DIMENSION_MAXIMA_ENTRADA
    ):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=(
                "La fotografía no puede superar "
                "los 2000 píxeles por dimensión"
            )
        )
def procesar_fotografia(contenido: bytes) -> bytes:
    try:
        with Image.open(
            BytesIO(contenido),
            formats=FORMATOS_PERMITIDOS
        ) as imagen:
            validar_dimensiones(imagen)
            if getattr(imagen, "n_frames", 1) != 1:
                raise error_formato_foto()
            imagen.verify()
        with Image.open(
            BytesIO(contenido),
            formats=FORMATOS_PERMITIDOS
        ) as imagen:
            validar_dimensiones(imagen)
            imagen.load()
            imagen_orientada = ImageOps.exif_transpose(
                imagen
            )
            imagen_orientada.thumbnail(
                (
                    DIMENSION_MAXIMA_SALIDA,
                    DIMENSION_MAXIMA_SALIDA
                ),
                Image.Resampling.LANCZOS
            )
            imagen_rgba = imagen_orientada.convert("RGBA")
            imagen_final = Image.new(
                "RGB",
                imagen_rgba.size,
                (255, 255, 255)
            )
            imagen_final.paste(
                imagen_rgba,
                (0, 0),
                imagen_rgba.getchannel("A")
            )
            salida = BytesIO()
            imagen_final.save(
                salida,
                format="JPEG",
                quality=CALIDAD_JPEG,
                optimize=True
            )
            resultado = salida.getvalue()
    except (
        UnidentifiedImageError,
        Image.DecompressionBombError,
        OSError,
        ValueError,
        SyntaxError
    ):
        raise error_formato_foto()
    if not resultado:
        raise error_formato_foto()
    if len(resultado) > TAMANO_MAXIMO_FOTO:
        raise HTTPException(
            status_code=status.HTTP_413_CONTENT_TOO_LARGE,
            detail="La fotografía procesada supera el tamaño máximo"
        )
    return resultado
def leer_fotografia(archivo: UploadFile) -> bytes:
    contenido = archivo.file.read(
        TAMANO_MAXIMO_FOTO + 1
    )
    if not contenido:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="La fotografía está vacía"
        )
    if len(contenido) > TAMANO_MAXIMO_FOTO:
        raise HTTPException(
            status_code=status.HTTP_413_CONTENT_TOO_LARGE,
            detail="La fotografía supera el tamaño máximo de 2 MiB"
        )
    return procesar_fotografia(contenido)
@router.get(
    "/{usuario_id}/foto",
    response_class=Response,
    status_code=status.HTTP_200_OK,
    responses={
        200: {
            "description": "Fotografía de perfil",
            "content": {
                "image/jpeg": {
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
def consultar_foto_perfil(
    usuario_id: UUID,
    usuario_actual: UsuarioRespuesta = Depends(
        obtener_usuario_actual
    )
):
    if (
        usuario_actual.id != usuario_id
        and usuario_actual.rol != "administrador"
    ):
        raise error_permisos_foto()
    with obtener_conexion() as conexion:
        resultado = conexion.execute("""
            SELECT foto_perfil
            FROM usuarios
            WHERE id = ?
        """, (str(usuario_id),)).fetchone()
        if resultado is None:
            raise error_usuario_no_encontrado()
        fotografia = resultado["foto_perfil"]
        if fotografia is None:
            raise error_foto_no_encontrada()
    return Response(
        content=fotografia,
        media_type="image/jpeg",
        headers={
            "Cache-Control": "no-store",
            "X-Content-Type-Options": "nosniff"
        }
    )
@router.put(
    "/me/foto",
    response_model=MensajeRespuesta,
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
def actualizar_foto_perfil(
    response: Response,
    archivo: UploadFile = File(...),
    usuario_actual: UsuarioRespuesta = Depends(
        obtener_usuario_actual
    )
):
    fotografia = leer_fotografia(archivo)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        resultado = conexion.execute("""
            UPDATE usuarios
            SET foto_perfil = ?
            WHERE id = ?
        """, (
            fotografia,
            str(usuario_actual.id)
        ))
        if resultado.rowcount != 1:
            raise error_usuario_no_encontrado()
    response.headers["Cache-Control"] = "no-store"
    return MensajeRespuesta(
        mensaje="Fotografía de perfil actualizada correctamente"
    )
@router.delete(
    "/me/foto",
    status_code=status.HTTP_204_NO_CONTENT,
    response_class=Response,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta}
    }
)
def eliminar_foto_perfil(
    usuario_actual: UsuarioRespuesta = Depends(
        obtener_usuario_actual
    )
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        resultado = conexion.execute("""
            UPDATE usuarios
            SET foto_perfil = NULL
            WHERE id = ?
        """, (str(usuario_actual.id),))
        if resultado.rowcount != 1:
            raise error_usuario_no_encontrado()
    return Response(
        status_code=status.HTTP_204_NO_CONTENT,
        headers={
            "Cache-Control": "no-store"
        }
    )