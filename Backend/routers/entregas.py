from uuid import UUID, uuid4
from datetime import datetime, timezone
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
from schemas_tareas import (
    EntregaRespuesta,
    EntregaAlumnoRespuesta,
    TareaRespuesta,
    CalificarEntrega
)
from dependencias import (
    exigir_roles,
    obtener_usuario_actual
)
from routers.clases import puede_acceder_clase
from routers.tareas import (
    CAMPOS_ENTREGA,
    obtener_tarea_y_clase,
    buscar_entrega_alumno,
    comprobar_gestion_tareas,
    error_permisos_tarea,
    fecha_sql
)
from routers.archivos import (
    leer_archivo,
    respuesta_archivo
)
router = APIRouter(
    tags=["Entregas"]
)
def error_entrega_no_encontrada():
    return HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail="La entrega no existe"
    )
def error_permisos_entrega():
    return HTTPException(
        status_code=status.HTTP_403_FORBIDDEN,
        detail="No tienes permisos para acceder a esta entrega"
    )
def buscar_entrega(conexion, entrega_id: str):
    return conexion.execute(f"""
        SELECT {CAMPOS_ENTREGA}
        FROM entregas e
        WHERE e.id = ?
    """, (entrega_id,)).fetchone()
def comprobar_entrega_permitida(
    conexion,
    tarea,
    clase,
    alumno: UsuarioRespuesta
):
    if alumno.rol != "alumno":
        raise error_permisos_entrega()
    if not puede_acceder_clase(
        conexion,
        clase,
        alumno
    ):
        raise error_permisos_tarea()
    entrega = buscar_entrega_alumno(
        conexion,
        tarea["id"],
        str(alumno.id)
    )
    if entrega is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Ya has realizado una entrega para esta tarea"
        )
    datos_tarea = TareaRespuesta(**dict(tarea))
    fecha_actual = datetime.now(timezone.utc)
    if fecha_actual >= datos_tarea.fechaEntrega:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="El plazo de entrega de la tarea ha finalizado"
        )
    return fecha_actual
def comprobar_acceso_entrega(
    conexion,
    entrega,
    clase,
    usuario: UsuarioRespuesta
):
    if usuario.rol == "profesor":
        comprobar_gestion_tareas(
            conexion,
            clase,
            usuario
        )
        return
    if usuario.rol == "alumno":
        if entrega["alumnoID"] != str(usuario.id):
            raise error_permisos_entrega()
        if not puede_acceder_clase(
            conexion,
            clase,
            usuario
        ):
            raise error_permisos_entrega()
        return
    raise error_permisos_entrega()
@router.post(
    "/tareas/{tarea_id}/entregas",
    response_model=EntregaRespuesta,
    status_code=status.HTTP_201_CREATED,
    responses={
        400: {"model": ErrorRespuesta},
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        409: {"model": ErrorRespuesta},
        413: {"model": ErrorRespuesta},
        415: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def entregar_tarea(
    tarea_id: UUID,
    response: Response,
    archivo: UploadFile = File(...),
    alumno: UsuarioRespuesta = Depends(
        exigir_roles("alumno")
    )
):
    identificador_tarea = str(tarea_id)
    identificador_alumno = str(alumno.id)
    entrega_id = str(uuid4())
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        tarea, clase = obtener_tarea_y_clase(
            conexion,
            identificador_tarea
        )
        comprobar_entrega_permitida(
            conexion,
            tarea,
            clase,
            alumno
        )
    nombre, contenido = leer_archivo(
        archivo
    )
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        tarea, clase = obtener_tarea_y_clase(
            conexion,
            identificador_tarea
        )
        fecha_entrega = comprobar_entrega_permitida(
            conexion,
            tarea,
            clase,
            alumno
        )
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
            VALUES (?, ?, ?, ?, ?, ?, NULL, NULL, NULL)
        """, (
            entrega_id,
            identificador_tarea,
            identificador_alumno,
            fecha_sql(fecha_entrega),
            nombre,
            contenido
        ))
        entrega = buscar_entrega(
            conexion,
            entrega_id
        )
        resultado = EntregaRespuesta(
            **dict(entrega)
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "/tareas/{tarea_id}/mi-entrega",
    response_model=EntregaRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def consultar_mi_entrega(
    tarea_id: UUID,
    response: Response,
    alumno: UsuarioRespuesta = Depends(
        exigir_roles("alumno")
    )
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        tarea, clase = obtener_tarea_y_clase(
            conexion,
            str(tarea_id)
        )
        if not puede_acceder_clase(
            conexion,
            clase,
            alumno
        ):
            raise error_permisos_tarea()
        entrega = buscar_entrega_alumno(
            conexion,
            str(tarea_id),
            str(alumno.id)
        )
        if entrega is None:
            raise error_entrega_no_encontrada()
        resultado = EntregaRespuesta(
            **dict(entrega)
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "/tareas/{tarea_id}/entregas",
    response_model=list[EntregaAlumnoRespuesta],
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def listar_entregas(
    tarea_id: UUID,
    response: Response,
    profesor: UsuarioRespuesta = Depends(
        exigir_roles("profesor")
    )
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        tarea, clase = obtener_tarea_y_clase(
            conexion,
            str(tarea_id)
        )
        comprobar_gestion_tareas(
            conexion,
            clase,
            profesor
        )
        entregas = conexion.execute(f"""
            SELECT
                {CAMPOS_ENTREGA},
                u.nombre || ' ' || u.apellidos AS nombreAlumno
            FROM entregas e
            INNER JOIN usuarios u
                ON e.alumno_id = u.id
            WHERE e.tarea_id = ?
            ORDER BY
                julianday(e.fecha_entrega),
                e.id
        """, (str(tarea_id),)).fetchall()
        resultado = [
            EntregaAlumnoRespuesta(**dict(entrega))
            for entrega in entregas
        ]
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "/entregas/{entrega_id}/archivo",
    response_class=Response,
    status_code=status.HTTP_200_OK,
    responses={
        200: {
            "description": "Contenido del archivo entregado",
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
def descargar_archivo_entrega(
    entrega_id: UUID,
    usuario: UsuarioRespuesta = Depends(
        obtener_usuario_actual
    )
):
    identificador = str(entrega_id)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        entrega = buscar_entrega(
            conexion,
            identificador
        )
        if entrega is None:
            raise error_entrega_no_encontrada()
        tarea, clase = obtener_tarea_y_clase(
            conexion,
            entrega["tareaID"]
        )
        comprobar_acceso_entrega(
            conexion,
            entrega,
            clase,
            usuario
        )
        archivo = conexion.execute("""
            SELECT
                nombre_archivo,
                contenido_archivo
            FROM entregas
            WHERE id = ?
        """, (identificador,)).fetchone()
        if archivo is None:
            raise error_entrega_no_encontrada()
        nombre = archivo["nombre_archivo"]
        contenido = archivo["contenido_archivo"]
    return respuesta_archivo(
        nombre,
        contenido
    )
@router.put(
    "/entregas/{entrega_id}/calificacion",
    response_model=EntregaRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def calificar_entrega(
    entrega_id: UUID,
    datos: CalificarEntrega,
    response: Response,
    profesor: UsuarioRespuesta = Depends(
        exigir_roles("profesor")
    )
):
    identificador = str(entrega_id)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        entrega = buscar_entrega(
            conexion,
            identificador
        )
        if entrega is None:
            raise error_entrega_no_encontrada()
        tarea, clase = obtener_tarea_y_clase(
            conexion,
            entrega["tareaID"]
        )
        comprobar_gestion_tareas(
            conexion,
            clase,
            profesor
        )
        fecha_calificacion = datetime.now(timezone.utc)
        conexion.execute("""
            UPDATE entregas
            SET
                calificacion = ?,
                comentario_profesor = ?,
                fecha_calificacion = ?
            WHERE id = ?
        """, (
            datos.calificacion,
            datos.comentarioProfesor,
            fecha_sql(fecha_calificacion),
            identificador
        ))
        entrega_actualizada = buscar_entrega(
            conexion,
            identificador
        )
        resultado = EntregaRespuesta(
            **dict(entrega_actualizada)
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado