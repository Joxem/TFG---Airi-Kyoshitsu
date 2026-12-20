from datetime import datetime, timedelta, timezone
from threading import Lock
from uuid import UUID
from fastapi import (
    APIRouter,
    Depends,
    HTTPException,
    Query,
    Request,
    Response,
    status
)
from database import obtener_conexion
from schemas import UsuarioRespuesta, ErrorRespuesta
from schemas_juegos import (
    ModalidadKana,
    IniciarPartidaKana,
    PartidaActivaRespuesta,
    ResponderPreguntaKana,
    ResultadoPreguntaKanaRespuesta,
    RegistroPartidaKanaRespuesta,
    EstadisticasJuegosRespuesta
)
from dependencias import exigir_roles
from motor_kana import (
    PartidaKana,
    ErrorPartida,
    crear_partida,
    responder_pregunta
)
from routers.tareas import fecha_sql
router = APIRouter(
    prefix="/juegos/kana",
    tags=["Juegos"]
)
DURACION_MAXIMA_PARTIDA_MINUTOS = 30
CAMPOS_PARTIDA = """
    id,
    alumno_id AS alumnoID,
    modalidad,
    fecha,
    aciertos,
    errores,
    puntos
"""
class GestorPartidasKana:
    def __init__(self):
        self.partidas: dict[UUID, PartidaKana] = {}
        self.bloqueo = Lock()
    def limpiar_caducadas(self):
        ahora = datetime.now(timezone.utc)
        duracion_maxima = timedelta(
            minutes=DURACION_MAXIMA_PARTIDA_MINUTOS
        )
        caducadas = [
            alumno_id
            for alumno_id, partida in self.partidas.items()
            if ahora >= partida.fecha_inicio + duracion_maxima
        ]
        for alumno_id in caducadas:
            del self.partidas[alumno_id]
def obtener_gestor(
    request: Request
) -> GestorPartidasKana:
    return request.app.state.gestor_kana
def error_partida_activa_no_encontrada():
    return HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail="No existe ninguna partida activa con ese identificador"
    )
def buscar_partida_activa(
    gestor: GestorPartidasKana,
    alumno_id: UUID,
    partida_id: UUID
) -> PartidaKana:
    partida = gestor.partidas.get(alumno_id)
    if partida is None or partida.id != partida_id:
        raise error_partida_activa_no_encontrada()
    return partida
def buscar_registro_partida(
    conexion,
    partida_id: UUID,
    alumno_id: UUID
):
    return conexion.execute(f"""
        SELECT {CAMPOS_PARTIDA}
        FROM partidas
        WHERE id = ?
            AND alumno_id = ?
    """, (
        str(partida_id),
        str(alumno_id)
    )).fetchone()
def guardar_partida(
    registro: RegistroPartidaKanaRespuesta
):
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        conexion.execute("""
            INSERT INTO partidas (
                id,
                alumno_id,
                modalidad,
                fecha,
                aciertos,
                errores,
                puntos
            )
            VALUES (?, ?, ?, ?, ?, ?, ?)
        """, (
            str(registro.id),
            str(registro.alumnoID),
            registro.modalidad,
            fecha_sql(registro.fecha),
            registro.aciertos,
            registro.errores,
            registro.puntos
        ))
def calcular_estadisticas_juegos(
    conexion,
    alumno_id: UUID
) -> EstadisticasJuegosRespuesta:
    estadisticas = conexion.execute("""
        SELECT
            COUNT(*) AS numeroPartidas,
            COALESCE(SUM(puntos), 0) AS puntosAcumulados,
            COALESCE(MAX(puntos), 0) AS mejorPuntuacion,
            COALESCE(ROUND(AVG(puntos), 2), 0.0) AS puntuacionMedia,
            COALESCE(SUM(aciertos), 0) AS aciertosTotales,
            COALESCE(SUM(errores), 0) AS erroresTotales
        FROM partidas
        WHERE alumno_id = ?
    """, (str(alumno_id),)).fetchone()
    aciertos = estadisticas["aciertosTotales"]
    errores = estadisticas["erroresTotales"]
    total_respuestas = aciertos + errores
    porcentaje_aciertos = (
        round(aciertos / total_respuestas * 100, 2)
        if total_respuestas > 0
        else 0.0
    )
    return EstadisticasJuegosRespuesta(
        **dict(estadisticas),
        porcentajeAciertos=porcentaje_aciertos
    )
@router.get(
    "/partidas",
    response_model=list[RegistroPartidaKanaRespuesta],
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def listar_partidas(
    response: Response,
    modalidad: ModalidadKana | None = Query(default=None),
    limite: int = Query(default=50, ge=1, le=100),
    desplazamiento: int = Query(default=0, ge=0, le=2147483647),
    alumno: UsuarioRespuesta = Depends(
        exigir_roles("alumno")
    )
):
    with obtener_conexion() as conexion:
        partidas = conexion.execute(f"""
            SELECT {CAMPOS_PARTIDA}
            FROM partidas
            WHERE alumno_id = ?
                AND (? IS NULL OR modalidad = ?)
            ORDER BY fecha DESC, id DESC
            LIMIT ? OFFSET ?
        """, (
            str(alumno.id),
            modalidad,
            modalidad,
            limite,
            desplazamiento
        )).fetchall()
        resultado = [
            RegistroPartidaKanaRespuesta(**dict(partida))
            for partida in partidas
        ]
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "/estadisticas",
    response_model=EstadisticasJuegosRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta}
    }
)
def consultar_estadisticas_juegos(
    response: Response,
    alumno: UsuarioRespuesta = Depends(
        exigir_roles("alumno")
    )
):
    with obtener_conexion() as conexion:
        resultado = calcular_estadisticas_juegos(
            conexion,
            alumno.id
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.post(
    "/partidas",
    response_model=PartidaActivaRespuesta,
    status_code=status.HTTP_201_CREATED,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        409: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def iniciar_partida(
    datos: IniciarPartidaKana,
    response: Response,
    alumno: UsuarioRespuesta = Depends(
        exigir_roles("alumno")
    ),
    gestor: GestorPartidasKana = Depends(
        obtener_gestor
    )
):
    with gestor.bloqueo:
        gestor.limpiar_caducadas()
        if alumno.id in gestor.partidas:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Ya tienes una partida activa"
            )
        partida = crear_partida(
            alumno.id,
            datos.modalidad
        )
        resultado = partida.respuesta_publica()
        gestor.partidas[alumno.id] = partida
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "/partidas/activa",
    response_model=PartidaActivaRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta}
    }
)
def consultar_partida_activa(
    response: Response,
    alumno: UsuarioRespuesta = Depends(
        exigir_roles("alumno")
    ),
    gestor: GestorPartidasKana = Depends(
        obtener_gestor
    )
):
    with gestor.bloqueo:
        gestor.limpiar_caducadas()
        partida = gestor.partidas.get(alumno.id)
        if partida is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="No tienes ninguna partida activa"
            )
        resultado = partida.respuesta_publica()
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.post(
    "/partidas/{partida_id}/respuestas",
    response_model=ResultadoPreguntaKanaRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        409: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def responder_partida(
    partida_id: UUID,
    datos: ResponderPreguntaKana,
    response: Response,
    alumno: UsuarioRespuesta = Depends(
        exigir_roles("alumno")
    ),
    gestor: GestorPartidasKana = Depends(
        obtener_gestor
    )
):
    with gestor.bloqueo:
        gestor.limpiar_caducadas()
        partida = buscar_partida_activa(
            gestor,
            alumno.id,
            partida_id
        )
        try:
            partida_actualizada, resultado = responder_pregunta(
                partida,
                datos
            )
        except ErrorPartida as error:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=str(error)
            ) from error
        if partida_actualizada.finalizada:
            registro = resultado.registro
            if registro is None:
                raise RuntimeError(
                    "No se ha generado el registro final de la partida"
                )
            guardar_partida(registro)
            del gestor.partidas[alumno.id]
        else:
            gestor.partidas[alumno.id] = partida_actualizada
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.delete(
    "/partidas/{partida_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    response_class=Response,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def abandonar_partida(
    partida_id: UUID,
    alumno: UsuarioRespuesta = Depends(
        exigir_roles("alumno")
    ),
    gestor: GestorPartidasKana = Depends(
        obtener_gestor
    )
):
    with gestor.bloqueo:
        gestor.limpiar_caducadas()
        buscar_partida_activa(
            gestor,
            alumno.id,
            partida_id
        )
        del gestor.partidas[alumno.id]
    return Response(
        status_code=status.HTTP_204_NO_CONTENT,
        headers={"Cache-Control": "no-store"}
    )
@router.get(
    "/partidas/{partida_id}",
    response_model=RegistroPartidaKanaRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def consultar_partida_finalizada(
    partida_id: UUID,
    response: Response,
    alumno: UsuarioRespuesta = Depends(
        exigir_roles("alumno")
    )
):
    with obtener_conexion() as conexion:
        registro = buscar_registro_partida(
            conexion,
            partida_id,
            alumno.id
        )
        if registro is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="La partida finalizada no existe"
            )
        resultado = RegistroPartidaKanaRespuesta(
            **dict(registro)
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado