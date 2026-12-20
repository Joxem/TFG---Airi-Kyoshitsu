from uuid import UUID, uuid4
from fastapi import (
    APIRouter,
    Depends,
    HTTPException,
    Response,
    status
)
from database import obtener_conexion
from schemas import UsuarioRespuesta, ErrorRespuesta
from schemas_clases import (
    CrearClase,
    ActualizarClase,
    ClaseRespuesta,
    MatricularAlumno,
    MatriculaRespuesta,
    AlumnoMatriculadoRespuesta
)
from dependencias import (
    exigir_roles,
    obtener_usuario_actual
)
router = APIRouter(
    prefix="/clases",
    tags=["Clases"]
)
CAMPOS_CLASE = """
    c.id,
    c.nombre,
    c.descripcion,
    c.profesor_id AS profesorID,
    u.nombre || ' ' || u.apellidos AS profesor,
    c.fecha_creacion AS fechaCreacion
"""
def comprobar_profesor(conexion, profesor_id: str):
    profesor = conexion.execute("""
        SELECT id, nombre, apellidos, rol
        FROM usuarios
        WHERE id = ?
    """, (profesor_id,)).fetchone()
    if profesor is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="El profesor no existe"
        )
    if profesor["rol"] != "profesor":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El usuario seleccionado no es un profesor"
        )
    return profesor
def comprobar_alumno(conexion, alumno_id: str):
    alumno = conexion.execute("""
        SELECT id, nombre, apellidos, rol
        FROM usuarios
        WHERE id = ?
    """, (alumno_id,)).fetchone()
    if alumno is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="El alumno no existe"
        )
    if alumno["rol"] != "alumno":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El usuario seleccionado no es un alumno"
        )
    return alumno
def comprobar_clase_duplicada(
    conexion,
    nombre: str,
    profesor_id: str,
    excluir_id: str | None = None
):
    clases = conexion.execute("""
        SELECT id, nombre
        FROM clases
        WHERE profesor_id = ?
            AND (? IS NULL OR id != ?)
    """, (
        profesor_id,
        excluir_id,
        excluir_id
    )).fetchall()
    for clase in clases:
        if clase["nombre"].casefold() == nombre.casefold():
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="El profesor ya tiene una clase con ese nombre"
            )
def error_clase_no_encontrada():
    return HTTPException(
        status_code=status.HTTP_404_NOT_FOUND,
        detail="La clase no existe"
    )
def error_permisos_clase():
    return HTTPException(
        status_code=status.HTTP_403_FORBIDDEN,
        detail="No tienes permisos para acceder a esta clase"
    )
def buscar_clase(conexion, clase_id: str):
    return conexion.execute(f"""
        SELECT {CAMPOS_CLASE}
        FROM clases c
        INNER JOIN usuarios u
            ON c.profesor_id = u.id
        WHERE c.id = ?
    """, (clase_id,)).fetchone()
def buscar_matricula(
    conexion,
    clase_id: str,
    alumno_id: str
):
    return conexion.execute("""
        SELECT
            alumno_id AS alumnoID,
            clase_id AS claseID,
            fecha_matricula AS fechaMatricula
        FROM matriculas
        WHERE clase_id = ?
            AND alumno_id = ?
    """, (
        clase_id,
        alumno_id
    )).fetchone()
def construir_respuesta_clase(conexion, clase):
    alumnos = conexion.execute("""
        SELECT alumno_id
        FROM matriculas
        WHERE clase_id = ?
        ORDER BY alumno_id
    """, (clase["id"],)).fetchall()
    return ClaseRespuesta(
        **dict(clase),
        alumnosIDs=[
            alumno["alumno_id"]
            for alumno in alumnos
        ]
    )
def puede_acceder_clase(
    conexion,
    clase,
    usuario: UsuarioRespuesta
) -> bool:
    usuario_id = str(usuario.id)
    if usuario.rol == "administrador":
        return True
    if usuario.rol == "profesor":
        return clase["profesorID"] == usuario_id
    if usuario.rol == "alumno":
        matricula = buscar_matricula(
            conexion,
            clase["id"],
            usuario_id
        )
        return matricula is not None
    return False
def comprobar_eliminacion_clase(
    conexion,
    clase_id: str
):
    matricula = conexion.execute("""
        SELECT 1
        FROM matriculas
        WHERE clase_id = ?
        LIMIT 1
    """, (clase_id,)).fetchone()
    if matricula is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="No se puede eliminar una clase con alumnos matriculados"
        )
    tarea = conexion.execute("""
        SELECT 1
        FROM tareas
        WHERE clase_id = ?
        LIMIT 1
    """, (clase_id,)).fetchone()
    if tarea is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="No se puede eliminar una clase con tareas asociadas"
        )
@router.get(
    "",
    response_model=list[ClaseRespuesta],
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta}
    }
)
def listar_clases(
    response: Response,
    usuario: UsuarioRespuesta = Depends(
        obtener_usuario_actual
    )
):
    usuario_id = str(usuario.id)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN")
        if usuario.rol == "administrador":
            clases = conexion.execute(f"""
                SELECT {CAMPOS_CLASE}
                FROM clases c
                INNER JOIN usuarios u
                    ON c.profesor_id = u.id
                ORDER BY c.nombre COLLATE NOCASE, c.id
            """).fetchall()
        elif usuario.rol == "profesor":
            clases = conexion.execute(f"""
                SELECT {CAMPOS_CLASE}
                FROM clases c
                INNER JOIN usuarios u
                    ON c.profesor_id = u.id
                WHERE c.profesor_id = ?
                ORDER BY c.nombre COLLATE NOCASE, c.id
            """, (usuario_id,)).fetchall()
        elif usuario.rol == "alumno":
            clases = conexion.execute(f"""
                SELECT {CAMPOS_CLASE}
                FROM clases c
                INNER JOIN usuarios u
                    ON c.profesor_id = u.id
                INNER JOIN matriculas m
                    ON c.id = m.clase_id
                WHERE m.alumno_id = ?
                ORDER BY c.nombre COLLATE NOCASE, c.id
            """, (usuario_id,)).fetchall()
        else:
            raise error_permisos_clase()
        resultado = [
            construir_respuesta_clase(
                conexion,
                clase
            )
            for clase in clases
        ]
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.post(
    "",
    response_model=ClaseRespuesta,
    status_code=status.HTTP_201_CREATED,
    responses={
        400: {"model": ErrorRespuesta},
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        409: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def crear_clase(
    datos: CrearClase,
    response: Response,
    administrador: UsuarioRespuesta = Depends(
        exigir_roles("administrador")
    )
):
    clase_id = str(uuid4())
    profesor_id = str(datos.profesorID)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        comprobar_profesor(
            conexion,
            profesor_id
        )
        comprobar_clase_duplicada(
            conexion,
            datos.nombre,
            profesor_id
        )
        conexion.execute("""
            INSERT INTO clases (
                id,
                profesor_id,
                nombre,
                descripcion
            )
            VALUES (?, ?, ?, ?)
        """, (
            clase_id,
            profesor_id,
            datos.nombre,
            datos.descripcion
        ))
        clase = buscar_clase(
            conexion,
            clase_id
        )
        resultado = construir_respuesta_clase(
            conexion,
            clase
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.get(
    "/{clase_id}",
    response_model=ClaseRespuesta,
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def consultar_clase(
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
        resultado = construir_respuesta_clase(
            conexion,
            clase
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.put(
    "/{clase_id}",
    response_model=ClaseRespuesta,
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
def actualizar_clase(
    clase_id: UUID,
    datos: ActualizarClase,
    response: Response,
    administrador: UsuarioRespuesta = Depends(
        exigir_roles("administrador")
    )
):
    identificador = str(clase_id)
    profesor_id = str(datos.profesorID)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        clase_original = buscar_clase(
            conexion,
            identificador
        )
        if clase_original is None:
            raise error_clase_no_encontrada()
        comprobar_profesor(
            conexion,
            profesor_id
        )
        comprobar_clase_duplicada(
            conexion,
            datos.nombre,
            profesor_id,
            excluir_id=identificador
        )
        conexion.execute("""
            UPDATE clases
            SET
                nombre = ?,
                descripcion = ?,
                profesor_id = ?
            WHERE id = ?
        """, (
            datos.nombre,
            datos.descripcion,
            profesor_id,
            identificador
        ))
        clase_actualizada = buscar_clase(
            conexion,
            identificador
        )
        resultado = construir_respuesta_clase(
            conexion,
            clase_actualizada
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.delete(
    "/{clase_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    response_class=Response,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        409: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def eliminar_clase(
    clase_id: UUID,
    administrador: UsuarioRespuesta = Depends(
        exigir_roles("administrador")
    )
):
    identificador = str(clase_id)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        clase = buscar_clase(
            conexion,
            identificador
        )
        if clase is None:
            raise error_clase_no_encontrada()
        comprobar_eliminacion_clase(
            conexion,
            identificador
        )
        conexion.execute("""
            DELETE FROM clases
            WHERE id = ?
        """, (identificador,))
    return Response(
        status_code=status.HTTP_204_NO_CONTENT,
        headers={"Cache-Control": "no-store"}
    )
@router.post(
    "/{clase_id}/matriculas",
    response_model=MatriculaRespuesta,
    status_code=status.HTTP_201_CREATED,
    responses={
        400: {"model": ErrorRespuesta},
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        409: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def matricular_alumno(
    clase_id: UUID,
    datos: MatricularAlumno,
    response: Response,
    administrador: UsuarioRespuesta = Depends(
        exigir_roles("administrador")
    )
):
    identificador_clase = str(clase_id)
    identificador_alumno = str(datos.alumnoID)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        clase = buscar_clase(
            conexion,
            identificador_clase
        )
        if clase is None:
            raise error_clase_no_encontrada()
        comprobar_alumno(
            conexion,
            identificador_alumno
        )
        matricula = buscar_matricula(
            conexion,
            identificador_clase,
            identificador_alumno
        )
        if matricula is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="El alumno ya está matriculado en esta clase"
            )
        conexion.execute("""
            INSERT INTO matriculas (
                alumno_id,
                clase_id
            )
            VALUES (?, ?)
        """, (
            identificador_alumno,
            identificador_clase
        ))
        matricula = buscar_matricula(
            conexion,
            identificador_clase,
            identificador_alumno
        )
        resultado = MatriculaRespuesta(
            **dict(matricula)
        )
    response.headers["Cache-Control"] = "no-store"
    return resultado
@router.delete(
    "/{clase_id}/matriculas/{alumno_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    response_class=Response,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def dar_de_baja_alumno(
    clase_id: UUID,
    alumno_id: UUID,
    administrador: UsuarioRespuesta = Depends(
        exigir_roles("administrador")
    )
):
    identificador_clase = str(clase_id)
    identificador_alumno = str(alumno_id)
    with obtener_conexion() as conexion:
        conexion.execute("BEGIN IMMEDIATE")
        clase = buscar_clase(
            conexion,
            identificador_clase
        )
        if clase is None:
            raise error_clase_no_encontrada()
        matricula = buscar_matricula(
            conexion,
            identificador_clase,
            identificador_alumno
        )
        if matricula is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="El alumno no está matriculado en esta clase"
            )
        conexion.execute("""
            DELETE FROM matriculas
            WHERE clase_id = ?
                AND alumno_id = ?
        """, (
            identificador_clase,
            identificador_alumno
        ))
    return Response(
        status_code=status.HTTP_204_NO_CONTENT,
        headers={"Cache-Control": "no-store"}
    )
@router.get(
    "/{clase_id}/alumnos",
    response_model=list[AlumnoMatriculadoRespuesta],
    status_code=status.HTTP_200_OK,
    responses={
        401: {"model": ErrorRespuesta},
        403: {"model": ErrorRespuesta},
        404: {"model": ErrorRespuesta},
        422: {"model": ErrorRespuesta}
    }
)
def listar_alumnos_matriculados(
    clase_id: UUID,
    response: Response,
    usuario: UsuarioRespuesta = Depends(
        exigir_roles("administrador", "profesor")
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
        alumnos = conexion.execute("""
            SELECT
                u.id,
                u.nombre,
                u.apellidos,
                u.nombre_usuario AS nombreUsuario,
                m.fecha_matricula AS fechaMatricula
            FROM matriculas m
            INNER JOIN usuarios u
                ON m.alumno_id = u.id
            WHERE m.clase_id = ?
            ORDER BY
                u.nombre COLLATE NOCASE,
                u.apellidos COLLATE NOCASE,
                u.id
        """, (str(clase_id),)).fetchall()
        resultado = [
            AlumnoMatriculadoRespuesta(**dict(alumno))
            for alumno in alumnos
        ]
    response.headers["Cache-Control"] = "no-store"
    return resultado