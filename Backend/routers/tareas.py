from uuid import UUID, uuid4
from datetime import datetime, timezone
from fastapi import (
    APIRouter,
    Depends,
    HTTPException,
    Response,
    status
)
from database import obtener_conexion
from schemas import UsuarioRespuesta, ErrorRespuesta
from schemas_tareas import (
    CrearTarea,
    ActualizarTarea,
    TareaRespuesta,
    TareaAlumnoRespuesta,
    EntregaRespuesta,
    EstadoTarea
)
from dependencias import (
    exigir_roles,
    obtener_usuario_actual
)
from routers.clases import (
    buscar_clase,
    error_clase_no_encontrada,
    error_permisos_clase,
    puede_acceder_clase
)
router = APIRouter(
    tags=["Tareas"]
)
TareaConsultaRespuesta = TareaAlumnoRespuesta | TareaRespuesta
CAMPOS_TAREA = """
    t.id,
    t.clase_id AS claseID,
    t.titulo,
    t.descripcion,
    t.fecha_publicacion AS fechaPublicacion,
    t.fecha_entrega AS fechaEntrega,
    t.nombre_archivo AS nombreArchivo
"""
CAMPOS_ENTREGA = """
    e.id,
    e.tarea_id AS tareaID,
    e.alumno_id AS alumnoID,
    e.fecha_entrega AS fechaEntrega,
    e.nombre_archivo AS nombreArchivo,
    e.calificacion,
    e.comentario_profesor AS comentarioProfesor,
    e.fecha_calificacion AS fechaCalificacion
"""
def fecha_sql(fecha: datetime) -> str:
    return fecha.astimezone(
        timezone.utc
    ).isoformat(
        timespec="milliseconds"
    ).replace("+00:00", "Z")
def error_tarea_no_encontrada():
    return HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail="La tarea no existe"
    )
def error_permisos_tarea():
    return HTTPException(
        status_code=status.HTTP_403_FORBIDDEN,
        detail="No tienes permisos para acceder a esta tarea"
    )
def buscar_tarea(conexion, tarea_id: str):
    return conexion.execute(f"""
        SELECT {CAMPOS_TAREA}
        FROM tareas t
        WHERE t.id = ?
    """, (tarea_id,)).fetchone()
def buscar_entrega_alumno(
    conexion,
    tarea_id: str,
    alumno_id: str
):
    return conexion.execute(f"""
        SELECT {CAMPOS_ENTREGA}
        FROM entregas e
        WHERE e.tarea_id = ?
            AND e.alumno_id = ?
    """, (
        tarea_id,
        alumno_id
    )).fetchone()
def obtener_tarea_y_clase(
    conexion,
    tarea_id: str
):
    tarea = buscar_tarea(
        conexion,
        tarea_id
    )
    if tarea is None:
        raise error_tarea_no_encontrada()
    clase = buscar_clase(
        conexion,
        tarea["claseID"]
    )
    if clase is None:
        raise error_clase_no_encontrada()
    return tarea, clase
def comprobar_fecha_entrega(
    fecha_entrega: datetime,
    fecha_publicacion: datetime
):
    if fecha_sql(fecha_entrega) <= fecha_sql(fecha_publicacion):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="La fecha de entrega debe ser posterior a la fecha de publicación"
        )
def comprobar_nueva_fecha_entrega(
    fecha_original: datetime,
    nueva_fecha: datetime,
    fecha_publicacion: datetime
):
    comprobar_fecha_entrega(
        nueva_fecha,
        fecha_publicacion
    )
    if fecha_sql(nueva_fecha) == fecha_sql(fecha_original):
        return
    if fecha_sql(nueva_fecha) <= fecha_sql(datetime.now(timezone.utc)):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="La nueva fecha de entrega debe ser futura"
        )
def comprobar_gestion_tareas(
    conexion,
    clase,
    usuario: UsuarioRespuesta
):
    if usuario.rol != "profesor":
        raise error_permisos_clase()
    if not puede_acceder_clase(
        conexion,
        clase,
        usuario
    ):
        raise error_permisos_clase()
def calcular_estado_tarea(
    fecha_entrega: datetime,
    entrega: EntregaRespuesta | None,
    fecha_actual: datetime
) -> EstadoTarea:
    if entrega is not None:
        return "terminada"
    if fecha_actual >= fecha_entrega:
        return "vencida"
    return "pendiente"
def construir_respuesta_tarea(
    conexion,
    tarea,
    usuario: UsuarioRespuesta,
    fecha_actual: datetime
) -> TareaConsultaRespuesta:
    datos_tarea = TareaRespuesta(**dict(tarea))
    if usuario.rol != "alumno":
        return datos_tarea
    registro_entrega = buscar_entrega_alumno(
        conexion,
        str(datos_tarea.id),
        str(usuario.id)
    )
    entrega = (
        EntregaRespuesta(**dict(registro_entrega))
        if registro_entrega is not None
        else None
    )
    estado = calcular_estado_tarea(
        datos_tarea.fechaEntrega,
        entrega,
        fecha_actual
    )
    return TareaAlumnoRespuesta(
        **datos_tarea.model_dump(),
        estado=estado,
        entrega=entrega
    )
@router.get(
    "/tareas",
    response_model=list[TareaConsultaRespuesta],
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta}
    }
)
def listar_tareas(
    response: Response,
    usuario: UsuarioRespuesta = Depends(
        obtener_usuario_actual
    )
):
    usuario_id = str(usuario.id)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        fecha_actual = datetime.now(timezone.utc)
        if usuario.rol == "administrador":
            tareas = conexion.execute(f"""
                SELECT {CAMPOS_TAREA}
                FROM tareas t
                ORDER BY
                    julianday(t.fecha_entrega),
                    t.id
            """).fetchall()
        elif usuario.rol == "profesor":
            tareas = conexion.execute(f"""
                SELECT {CAMPOS_TAREA}
                FROM tareas t
                INNER JOIN clases c
                    ON t.clase_id = c.id
                WHERE c.profesor_id = ?
                ORDER BY
                    julianday(t.fecha_entrega),
                    t.id
            """, (usuario_id,)).fetchall()
        elif usuario.rol == "alumno":
            tareas = conexion.execute(f"""
                SELECT {CAMPOS_TAREA}
                FROM tareas t
                INNER JOIN matriculas m
                    ON t.clase_id = m.clase_id
                WHERE m.alumno_id = ?
                ORDER BY
                    julianday(t.fecha_entrega),
                    t.id
            """, (usuario_id,)).fetchall()
        else:
            raise error_permisos_tarea()
        resultado = [
            construir_respuesta_tarea(
                conexion,
                tarea,
                usuario,
                fecha_actual
            )
            for tarea in tareas
        ]
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "/clases/{clase_id}/tareas",
    response_model=list[TareaConsultaRespuesta],
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def listar_tareas_clase(
    clase_id: UUID,
    response: Response,
    usuario: UsuarioRespuesta = Depends(
        obtener_usuario_actual
    )
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        clase = buscar_clase(
            conexion,
            str(clase_id)
        )
        if clase is None:
            raise error_clase_no_encontrada()
        if not puede_acceder_clase(
            conexion,
            clase,
            usuario
        ):
            raise error_permisos_clase()
        fecha_actual = datetime.now(timezone.utc)
        tareas = conexion.execute(f"""
            SELECT {CAMPOS_TAREA}
            FROM tareas t
            WHERE t.clase_id = ?
            ORDER BY
                julianday(t.fecha_entrega),
                t.id
        """, (str(clase_id),)).fetchall()
        resultado = [
            construir_respuesta_tarea(
                conexion,
                tarea,
                usuario,
                fecha_actual
            )
            for tarea in tareas
        ]
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.post(
    "/clases/{clase_id}/tareas",
    response_model=TareaRespuesta,
    status_code=status.HTTP_201_CREATED,
    responses={
        400: {"model": ErrorRespuesta},
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def crear_tarea(
    clase_id: UUID,
    datos: CrearTarea,
    response: Response,
    profesor: UsuarioRespuesta = Depends(
        exigir_roles("profesor")
    )
):
    tarea_id = str(uuid4())
    identificador_clase = str(clase_id)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        clase = buscar_clase(
            conexion,
            identificador_clase
        )
        if clase is None:
            raise error_clase_no_encontrada()
        comprobar_gestion_tareas(
            conexion,
            clase,
            profesor
        )
        fecha_publicacion = datetime.now(timezone.utc)
        comprobar_fecha_entrega(
            datos.fechaEntrega,
            fecha_publicacion
        )
        conexion.execute("""
            INSERT INTO tareas (
                id,
                clase_id,
                titulo,
                descripcion,
                fecha_publicacion,
                fecha_entrega,
                nombre_archivo,
                contenido_archivo
            )
            VALUES (?, ?, ?, ?, ?, ?, NULL, NULL)
        """, (
            tarea_id,
            identificador_clase,
            datos.titulo,
            datos.descripcion,
            fecha_sql(fecha_publicacion),
            fecha_sql(datos.fechaEntrega)
        ))
        tarea = buscar_tarea(
            conexion,
            tarea_id
        )
        resultado = TareaRespuesta(
            **dict(tarea)
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "/tareas/{tarea_id}",
    response_model=TareaConsultaRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def consultar_tarea(
    tarea_id: UUID,
    response: Response,
    usuario: UsuarioRespuesta = Depends(
        obtener_usuario_actual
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
            usuario
        ):
            raise error_permisos_tarea()
        resultado = construir_respuesta_tarea(
            conexion,
            tarea,
            usuario,
            datetime.now(timezone.utc)
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.put(
    "/tareas/{tarea_id}",
    response_model=TareaRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        400: {"model": ErrorRespuesta},
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def actualizar_tarea(
    tarea_id: UUID,
    datos: ActualizarTarea,
    response: Response,
    profesor: UsuarioRespuesta = Depends(
        exigir_roles("profesor")
    )
):
    identificador = str(tarea_id)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        tarea_original, clase = obtener_tarea_y_clase(
            conexion,
            identificador
        )
        comprobar_gestion_tareas(
            conexion,
            clase,
            profesor
        )
        datos_originales = TareaRespuesta(
            **dict(tarea_original)
        )
        comprobar_nueva_fecha_entrega(
            datos_originales.fechaEntrega,
            datos.fechaEntrega,
            datos_originales.fechaPublicacion
        )
        conexion.execute("""
            UPDATE tareas
            SET
                titulo = ?,
                descripcion = ?,
                fecha_entrega = ?
            WHERE id = ?
        """, (
            datos.titulo,
            datos.descripcion,
            fecha_sql(datos.fechaEntrega),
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
@router.delete(
    "/tareas/{tarea_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    response_class=Response,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def eliminar_tarea(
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
        conexion.execute("""
            DELETE FROM tareas
            WHERE id = ?
        """, (identificador,))
    return Response(
        status_code=status.HTTP_204_NO_CONTENT,
        headers={"Cache-Control": "no-store"}
    )