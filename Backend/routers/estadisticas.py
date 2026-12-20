from datetime import datetime, timezone
from uuid import UUID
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
    EstadisticasAcademicasRespuesta,
    EstadisticasClaseRespuesta,
    EstadisticasTareaClaseRespuesta
)
from routers.clases import (
    buscar_clase, puede_acceder_clase,
    error_clase_no_encontrada, error_permisos_clase
)
from dependencias import exigir_roles
from routers.tareas import fecha_sql
router = APIRouter(
    prefix="/estadisticas",
    tags=["Estadísticas"]
)
def calcular_estadisticas_academicas(
    conexion,
    alumno_id: str
) -> EstadisticasAcademicasRespuesta:
    fecha_actual = fecha_sql(
        datetime.now(timezone.utc)
    )
    cursos = conexion.execute("""
        SELECT COUNT(*) AS cantidad
        FROM matriculas
        WHERE alumno_id = ?
    """, (alumno_id,)).fetchone()
    tareas = conexion.execute("""
        SELECT
            COUNT(t.id) AS tareasTotales,
            COUNT(e.id) AS tareasCompletadas,
            COUNT(
                CASE
                    WHEN e.id IS NULL
                    AND julianday(t.fecha_entrega) > julianday(?)
                    THEN 1
                END
            ) AS tareasPendientes,
            COUNT(
                CASE
                    WHEN e.id IS NULL
                    AND julianday(t.fecha_entrega) <= julianday(?)
                    THEN 1
                END
            ) AS tareasVencidas,
            COUNT(e.calificacion) AS tareasCalificadas,
            ROUND(
                AVG(e.calificacion),
                2
            ) AS notaMedia
        FROM matriculas m
        INNER JOIN tareas t
            ON m.clase_id = t.clase_id
        LEFT JOIN entregas e
            ON e.tarea_id = t.id
            AND e.alumno_id = m.alumno_id
        WHERE m.alumno_id = ?
    """, (
        fecha_actual,
        fecha_actual,
        alumno_id
    )).fetchone()
    return EstadisticasAcademicasRespuesta(
        cursosMatriculados=cursos["cantidad"],
        tareasTotales=tareas["tareasTotales"],
        tareasCompletadas=tareas["tareasCompletadas"],
        tareasPendientes=tareas["tareasPendientes"],
        tareasVencidas=tareas["tareasVencidas"],
        tareasCalificadas=tareas["tareasCalificadas"],
        notaMedia=tareas["notaMedia"]
    )
@router.get(
    "/academicas",
    response_model=EstadisticasAcademicasRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta}
    }
)
def consultar_estadisticas_academicas(
    response: Response,
    alumno: UsuarioRespuesta = Depends(
        exigir_roles("alumno")
    )
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        resultado = calcular_estadisticas_academicas(
            conexion,
            str(alumno.id)
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado

@router.get(
    "/clases/{clase_id}",
    response_model=EstadisticasClaseRespuesta,
    responses={401: {"model": ErrorRespuesta}, 403: {"model": ErrorRespuesta},
               404: {"model": ErrorRespuesta}}
)
def consultar_estadisticas_clase(
    clase_id: UUID,
    response: Response,
    usuario: UsuarioRespuesta = Depends(exigir_roles("administrador", "profesor"))
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        clase = buscar_clase(conexion, str(clase_id))
        if clase is None:
            raise error_clase_no_encontrada()
        if not puede_acceder_clase(conexion, clase, usuario):
            raise error_permisos_clase()
        # Totales históricos y progreso de las matrículas activas por separado.
        filas = conexion.execute("""
            SELECT t.id AS tareaID,
                   COUNT(e.id) AS entregas,
                   COUNT(e.calificacion) AS calificadas,
                   COUNT(m.alumno_id) AS entregasMatriculados
            FROM tareas t
            LEFT JOIN entregas e ON e.tarea_id = t.id
            LEFT JOIN matriculas m ON m.clase_id = t.clase_id
                AND m.alumno_id = e.alumno_id
            WHERE t.clase_id = ?
            GROUP BY t.id
            ORDER BY t.id
        """, (str(clase_id),)).fetchall()
        resultado = EstadisticasClaseRespuesta(
            claseID=clase_id,
            tareas=[EstadisticasTareaClaseRespuesta(**dict(fila)) for fila in filas]
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado


@router.get(
    "/academicas/alumnos/{alumno_id}",
    response_model=EstadisticasAcademicasRespuesta,
    responses={401: {"model": ErrorRespuesta}, 403: {"model": ErrorRespuesta},
               404: {"model": ErrorRespuesta}}
)
def consultar_estadisticas_alumno_administracion(
    alumno_id: UUID,
    response: Response,
    administrador: UsuarioRespuesta = Depends(exigir_roles("administrador"))
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        alumno = conexion.execute(
            "SELECT id FROM usuarios WHERE id = ? AND rol = 'alumno'",
            (str(alumno_id),)
        ).fetchone()
        if alumno is None:
            raise HTTPException(
                status_code=404, detail="Alumno no encontrado",
                headers={"Cache-Control": "no-store"}
            )
        resultado = calcular_estadisticas_academicas(conexion, str(alumno_id))
    response.headers["Cache-Control"] = "no-store"
    return resultado
