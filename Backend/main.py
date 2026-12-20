import sqlite3
import logging
from contextlib import asynccontextmanager
from fastapi import FastAPI, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from database import (
    inicializar_base_datos,
    comprobar_base_datos,
    obtener_tablas
)
from datos_kana import comprobar_catalogo
from routers import (
    autenticacion,
    usuarios,
    clases,
    tareas,
    archivos,
    entregas,
    estadisticas,
    juegos,
    ranking,
    mensajeria
)
logger = logging.getLogger("uvicorn.error")
@asynccontextmanager
async def ciclo_vida(app: FastAPI):
    inicializar_base_datos()
    if not comprobar_base_datos():
        raise RuntimeError(
            "La base de datos no supera la comprobación de integridad"
        )
    if not comprobar_catalogo():
        raise RuntimeError(
            "El catálogo de caracteres kana no es válido"
        )
    app.state.gestor_kana = juegos.GestorPartidasKana()
    logger.info("Base de datos SQLite inicializada correctamente")
    logger.info("Tablas disponibles: %s", ", ".join(obtener_tablas()))
    logger.info("Motor de Kana Quiz inicializado correctamente")
    yield
    logger.info("Servidor de Airi Kyoshitsu detenido")
app = FastAPI(
    title="Airi Kyoshitsu API",
    description="API REST para la gestión de la academia de japonés Airi Kyoshitsu.",
    version="1.0.0",
    lifespan=ciclo_vida
)
@app.middleware("http")
async def proteger_cache_respuestas(request: Request, call_next):
    respuesta = await call_next(request)
    respuesta.headers["Cache-Control"] = "no-store"
    return respuesta

app.include_router(autenticacion.router)
app.include_router(usuarios.router)
app.include_router(clases.router)
app.include_router(tareas.router)
app.include_router(archivos.router)
app.include_router(entregas.router)
app.include_router(estadisticas.router)
app.include_router(juegos.router)
app.include_router(ranking.router)
app.include_router(mensajeria.router)
@app.exception_handler(RequestValidationError)
async def error_validacion(
    request: Request,
    error: RequestValidationError
):
    return JSONResponse(
        status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        content={
            "detail": "Los datos proporcionados no son válidos"
        }
    )
@app.get("/", status_code=status.HTTP_200_OK, tags=["Sistema"])
def inicio():
    return {
        "aplicacion": "Airi Kyoshitsu",
        "nombreJapones": "愛理教室",
        "version": "1.0.0",
        "mensaje": "Bienvenido a la API de Airi Kyoshitsu"
    }
@app.get(
    "/health",
    status_code=status.HTTP_200_OK,
    tags=["Sistema"],
    responses={
        503: {"description": "Base de datos no disponible"}
    }
)
def comprobar_servidor():
    try:
        tablas_esperadas = {
            "usuarios",
            "clases",
            "matriculas",
            "tareas",
            "entregas",
            "partidas",
            "conversaciones",
            "mensajes",
            "adjuntos_mensajes",
            "sesiones"
        }
        tablas = set(obtener_tablas())
        base_datos_activa = (
            comprobar_base_datos()
            and tablas_esperadas.issubset(tablas)
        )
    except (sqlite3.Error, OSError):
        logger.exception("Error al comprobar la base de datos")
        base_datos_activa = False
    if not base_datos_activa:
        return JSONResponse(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            content={
                "estado": "error",
                "servidor": "activo",
                "baseDatos": "no disponible"
            }
        )
    return {
        "estado": "ok",
        "servidor": "activo",
        "baseDatos": "conectada",
        "motorBaseDatos": "SQLite",
        "numeroTablas": len(tablas)
    }