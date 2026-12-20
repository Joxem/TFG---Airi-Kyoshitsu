from datetime import datetime, timezone
from decimal import Decimal, ROUND_HALF_UP
from uuid import UUID
from fastapi import (
    APIRouter,
    Depends,
    HTTPException,
    Query,
    Response,
    status
)
from database import obtener_conexion
from schemas import UsuarioRespuesta, ErrorRespuesta
from schemas_ranking import (
    EntradaRankingAcademico,
    RankingAcademicoRespuesta,
    EntradaRankingJuegos,
    RankingJuegosRespuesta,
    EntradaRankingCombinado,
    RankingCombinadoRespuesta
)
from dependencias import exigir_roles
from routers.clases import (
    buscar_clase,
    puede_acceder_clase,
    error_clase_no_encontrada,
    error_permisos_clase
)
from routers.tareas import fecha_sql
router = APIRouter(
    prefix="/ranking",
    tags=["Ranking"]
)
PESO_ACADEMICO = 0.70
PESO_JUEGOS = 0.30
def redondear_puntuacion(valor: Decimal) -> float:
    return float(
        valor.quantize(
            Decimal("0.01"),
            rounding=ROUND_HALF_UP
        )
    )
def comprobar_acceso_ranking(
    conexion,
    usuario: UsuarioRespuesta,
    clase_id: UUID | None
):
    if usuario.rol not in ("alumno", "profesor"):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="No tienes permisos para consultar el ranking"
        )
    if clase_id is None:
        if usuario.rol != "alumno":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="El ranking general está reservado a los alumnos"
            )
        return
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
def obtener_base_academica(
    conexion,
    clase_id: UUID | None,
    fecha_actual: datetime
):
    identificador_clase = (
        str(clase_id)
        if clase_id is not None
        else None
    )
    return conexion.execute("""
        WITH alumnos AS (
            SELECT
                u.id AS alumnoID,
                u.nombre || ' ' || u.apellidos AS nombre
            FROM usuarios u
            WHERE u.rol = 'alumno'
                AND (
                    ? IS NULL
                    OR EXISTS (
                        SELECT 1
                        FROM matriculas m
                        WHERE m.alumno_id = u.id
                            AND m.clase_id = ?
                    )
                )
        ),
        evaluaciones AS (
            SELECT
                m.alumno_id AS alumnoID,
                CASE
                    WHEN e.calificacion IS NOT NULL
                        THEN e.calificacion
                    WHEN e.id IS NULL
                        AND julianday(t.fecha_entrega) <= julianday(?)
                        THEN 0.0
                    ELSE NULL
                END AS nota
            FROM matriculas m
            INNER JOIN alumnos a
                ON a.alumnoID = m.alumno_id
            INNER JOIN tareas t
                ON t.clase_id = m.clase_id
            LEFT JOIN entregas e
                ON e.tarea_id = t.id
                AND e.alumno_id = m.alumno_id
            WHERE (
                ? IS NULL
                OR m.clase_id = ?
            )
            AND (
                julianday(t.fecha_publicacion)
                    >= julianday(m.fecha_matricula)
                OR e.id IS NOT NULL
            )
        )
        SELECT
            a.alumnoID,
            a.nombre,
            COUNT(ev.nota) AS tareasEvaluables,
            ROUND(
                AVG(ev.nota) * 10,
                2
            ) AS puntuacionAcademica
        FROM alumnos a
        LEFT JOIN evaluaciones ev
            ON ev.alumnoID = a.alumnoID
        GROUP BY a.alumnoID, a.nombre
        ORDER BY
            puntuacionAcademica IS NULL,
            puntuacionAcademica DESC,
            a.nombre COLLATE NOCASE,
            a.alumnoID
    """, (
        identificador_clase,
        identificador_clase,
        fecha_sql(fecha_actual),
        identificador_clase,
        identificador_clase
    )).fetchall()
def obtener_base_juegos(
    conexion,
    clase_id: UUID | None
):
    identificador_clase = (
        str(clase_id)
        if clase_id is not None
        else None
    )
    return conexion.execute("""
        SELECT
            u.id AS alumnoID,
            u.nombre || ' ' || u.apellidos AS nombre,
            COUNT(p.id) AS numeroPartidas,
            ROUND(
                AVG(p.puntos),
                2
            ) AS puntuacionJuegos
        FROM usuarios u
        LEFT JOIN partidas p
            ON p.alumno_id = u.id
        WHERE u.rol = 'alumno'
            AND (
                ? IS NULL
                OR EXISTS (
                    SELECT 1
                    FROM matriculas m
                    WHERE m.alumno_id = u.id
                        AND m.clase_id = ?
                )
            )
        GROUP BY u.id, u.nombre, u.apellidos
        ORDER BY
            puntuacionJuegos IS NULL,
            puntuacionJuegos DESC,
            nombre COLLATE NOCASE,
            u.id
    """, (
        identificador_clase,
        identificador_clase
    )).fetchall()
def puede_ver_puntuacion_academica(
    usuario: UsuarioRespuesta,
    alumno_id: str
) -> bool:
    if usuario.rol == "profesor":
        return True
    return str(usuario.id) == alumno_id
def construir_ranking_academico(
    conexion,
    usuario: UsuarioRespuesta,
    clase_id: UUID | None
) -> RankingAcademicoRespuesta:
    registros = obtener_base_academica(
        conexion,
        clase_id,
        datetime.now(timezone.utc)
    )
    entradas = []
    posicion = None
    puntuacion_anterior = None
    alumnos_clasificados = 0
    for registro in registros:
        puntuacion = registro["puntuacionAcademica"]
        provisional = puntuacion is None
        if provisional:
            posicion_actual = None
        else:
            alumnos_clasificados += 1
            if puntuacion != puntuacion_anterior:
                posicion = alumnos_clasificados
                puntuacion_anterior = puntuacion
            posicion_actual = posicion
        mostrar_puntuacion = puede_ver_puntuacion_academica(
            usuario,
            registro["alumnoID"]
        )
        entrada = EntradaRankingAcademico(
            alumnoID=registro["alumnoID"],
            nombre=registro["nombre"],
            posicion=posicion_actual,
            puntuacionAcademica=(
                puntuacion
                if mostrar_puntuacion
                else None
            ),
            tareasEvaluables=(
                registro["tareasEvaluables"]
                if mostrar_puntuacion
                else None
            ),
            provisional=provisional
        )
        entradas.append(entrada)
    return RankingAcademicoRespuesta(
        claseID=clase_id,
        numeroAlumnos=len(entradas),
        alumnosClasificados=alumnos_clasificados,
        entradas=entradas
    )
def construir_ranking_juegos(
    conexion,
    clase_id: UUID | None
) -> RankingJuegosRespuesta:
    registros = obtener_base_juegos(
        conexion,
        clase_id
    )
    entradas = []
    posicion = None
    puntuacion_anterior = None
    alumnos_clasificados = 0
    for registro in registros:
        puntuacion = registro["puntuacionJuegos"]
        provisional = puntuacion is None
        if provisional:
            posicion_actual = None
        else:
            alumnos_clasificados += 1
            if puntuacion != puntuacion_anterior:
                posicion = alumnos_clasificados
                puntuacion_anterior = puntuacion
            posicion_actual = posicion
        entrada = EntradaRankingJuegos(
            alumnoID=registro["alumnoID"],
            nombre=registro["nombre"],
            posicion=posicion_actual,
            puntuacionJuegos=puntuacion,
            numeroPartidas=registro["numeroPartidas"],
            provisional=provisional
        )
        entradas.append(entrada)
    return RankingJuegosRespuesta(
        claseID=clase_id,
        numeroAlumnos=len(entradas),
        alumnosClasificados=alumnos_clasificados,
        entradas=entradas
    )
def calcular_puntuacion_combinada(
    puntuacion_academica: float | None,
    puntuacion_juegos: float | None
) -> tuple[float | None, float, float | None]:
    peso_academico = Decimal(str(PESO_ACADEMICO))
    peso_juegos = Decimal(str(PESO_JUEGOS))
    puntos_juegos = Decimal(
        str(
            puntuacion_juegos
            if puntuacion_juegos is not None
            else 0
        )
    )
    aportacion_juegos = puntos_juegos * peso_juegos
    # Sin actividad en ninguno de los componentes no existe clasificación.
    if puntuacion_academica is None and puntuacion_juegos is None:
        return None, 0.0, None
    # La ausencia de una nota no impide clasificar por juegos.
    # Se mantienen los pesos originales: no se renormalizan.
    aportacion_academica = (
        Decimal(str(puntuacion_academica)) * peso_academico
        if puntuacion_academica is not None
        else None
    )
    puntuacion_combinada = (
        (aportacion_academica if aportacion_academica is not None else Decimal(0))
        + aportacion_juegos
    )
    return (
        redondear_puntuacion(aportacion_academica)
        if aportacion_academica is not None else None,
        redondear_puntuacion(aportacion_juegos),
        redondear_puntuacion(puntuacion_combinada)
    )
def construir_ranking_combinado(
    conexion,
    usuario: UsuarioRespuesta,
    clase_id: UUID | None
) -> RankingCombinadoRespuesta:
    registros_academicos = obtener_base_academica(
        conexion,
        clase_id,
        datetime.now(timezone.utc)
    )
    registros_juegos = obtener_base_juegos(
        conexion,
        clase_id
    )
    juegos_por_alumno = {
        registro["alumnoID"]: registro
        for registro in registros_juegos
    }
    registros_combinados = []
    for academico in registros_academicos:
        juegos = juegos_por_alumno[
            academico["alumnoID"]
        ]
        puntuacion_academica = academico[
            "puntuacionAcademica"
        ]
        puntuacion_juegos = juegos[
            "puntuacionJuegos"
        ]
        aportacion_academica, aportacion_juegos, combinada = (
            calcular_puntuacion_combinada(
                puntuacion_academica,
                puntuacion_juegos
            )
        )
        registros_combinados.append({
            "alumnoID": academico["alumnoID"],
            "nombre": academico["nombre"],
            "puntuacionAcademica": puntuacion_academica,
            "puntuacionJuegos": puntuacion_juegos,
            "puntuacionCombinada": combinada,
            "aportacionAcademica": aportacion_academica,
            "aportacionJuegos": aportacion_juegos,
            "tareasEvaluables": academico["tareasEvaluables"],
            "numeroPartidas": juegos["numeroPartidas"]
        })
    registros_combinados.sort(
        key=lambda registro: (
            registro["puntuacionCombinada"] is None,
            -(
                registro["puntuacionCombinada"]
                if registro["puntuacionCombinada"] is not None
                else 0
            ),
            registro["nombre"].casefold(),
            registro["alumnoID"]
        )
    )
    entradas = []
    posicion = None
    puntuacion_anterior = None
    alumnos_clasificados = 0
    for registro in registros_combinados:
        puntuacion = registro["puntuacionCombinada"]
        provisional = (
            registro["puntuacionAcademica"] is None
            or registro["puntuacionJuegos"] is None
        )
        if puntuacion is None:
            posicion_actual = None
        else:
            alumnos_clasificados += 1
            if puntuacion != puntuacion_anterior:
                posicion = alumnos_clasificados
                puntuacion_anterior = puntuacion
            posicion_actual = posicion
        mostrar_puntuacion = puede_ver_puntuacion_academica(
            usuario,
            registro["alumnoID"]
        )
        entrada = EntradaRankingCombinado(
            alumnoID=registro["alumnoID"],
            nombre=registro["nombre"],
            posicion=posicion_actual,
            puntuacionAcademica=(
                registro["puntuacionAcademica"]
                if mostrar_puntuacion
                else None
            ),
            puntuacionJuegos=registro["puntuacionJuegos"],
            puntuacionCombinada=(
                puntuacion
                if mostrar_puntuacion
                else None
            ),
            aportacionAcademica=(
                registro["aportacionAcademica"]
                if mostrar_puntuacion
                else None
            ),
            aportacionJuegos=registro["aportacionJuegos"],
            tareasEvaluables=(
                registro["tareasEvaluables"]
                if mostrar_puntuacion
                else None
            ),
            numeroPartidas=registro["numeroPartidas"],
            provisional=provisional
        )
        entradas.append(entrada)
    return RankingCombinadoRespuesta(
        claseID=clase_id,
        numeroAlumnos=len(entradas),
        alumnosClasificados=alumnos_clasificados,
        pesoAcademico=PESO_ACADEMICO,
        pesoJuegos=PESO_JUEGOS,
        entradas=entradas
    )
@router.get(
    "/academico",
    response_model=RankingAcademicoRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def consultar_ranking_academico(
    response: Response,
    clase_id: UUID | None = Query(default=None),
    usuario: UsuarioRespuesta = Depends(
        exigir_roles("alumno", "profesor")
    )
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        comprobar_acceso_ranking(
            conexion,
            usuario,
            clase_id
        )
        resultado = construir_ranking_academico(
            conexion,
            usuario,
            clase_id
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "/juegos",
    response_model=RankingJuegosRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def consultar_ranking_juegos(
    response: Response,
    clase_id: UUID | None = Query(default=None),
    usuario: UsuarioRespuesta = Depends(
        exigir_roles("alumno", "profesor")
    )
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        comprobar_acceso_ranking(
            conexion,
            usuario,
            clase_id
        )
        resultado = construir_ranking_juegos(
            conexion,
            clase_id
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "/combinado",
    response_model=RankingCombinadoRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def consultar_ranking_combinado(
    response: Response,
    clase_id: UUID | None = Query(default=None),
    usuario: UsuarioRespuesta = Depends(
        exigir_roles("alumno", "profesor")
    )
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        comprobar_acceso_ranking(
            conexion,
            usuario,
            clase_id
        )
        resultado = construir_ranking_combinado(
            conexion,
            usuario,
            clase_id
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado