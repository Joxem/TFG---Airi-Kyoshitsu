import Foundation

struct Tareas {
    static func clasesDelAlumno(
        alumnoID: UUID,
        clases: [Clase]
    ) -> [Clase] {
        clases.filter {
            $0.alumnosIDs.contains(alumnoID)
        }
    }

    static func tareasDelAlumno(
        alumnoID: UUID,
        clases: [Clase],
        tareas: [Tarea]
    ) -> [Tarea] {
        let clasesAlumno = clasesDelAlumno(
            alumnoID: alumnoID,
            clases: clases
        )
        let clasesIDs = Set(clasesAlumno.map { $0.id })
        return tareas.filter {
            clasesIDs.contains($0.claseID)
        }
    }

    static func entregasDelAlumno(
        alumnoID: UUID,
        entregas: [EntregaTarea]
    ) -> [EntregaTarea] {
        entregas.filter {
            $0.alumnoID == alumnoID
        }
    }

    static func entregaDelAlumno(
        alumnoID: UUID,
        tareaID: UUID,
        entregas: [EntregaTarea]
    ) -> EntregaTarea? {
        entregas.first {
            $0.alumnoID == alumnoID &&
            $0.tareaID == tareaID
        }
    }

    static func estadoTarea(
        alumnoID: UUID,
        tarea: Tarea,
        entregas: [EntregaTarea]
    ) -> EstadoTarea {
        if entregaDelAlumno(
            alumnoID: alumnoID,
            tareaID: tarea.id,
            entregas: entregas
        ) != nil {
            return .terminada
        }
        if tarea.plazoVencido {
            return .vencida
        }
        return .pendiente
    }

    static func puedeEntregar(
        alumnoID: UUID,
        tarea: Tarea,
        entregas: [EntregaTarea]
    ) -> Bool {
        estadoTarea(
            alumnoID: alumnoID,
            tarea: tarea,
            entregas: entregas
        ) == .pendiente
    }

    static func clasesDelProfesor(
        profesorID: UUID,
        clases: [Clase]
    ) -> [Clase] {
        clases.filter {
            $0.profesorID == profesorID
        }
    }

    static func tareasDelProfesor(
        profesorID: UUID,
        clases: [Clase],
        tareas: [Tarea]
    ) -> [Tarea] {
        let clasesProfesor = clasesDelProfesor(
            profesorID: profesorID,
            clases: clases
        )
        let clasesIDs = Set(clasesProfesor.map { $0.id })
        return tareas.filter {
            clasesIDs.contains($0.claseID)
        }
    }

    static func entregasDeTarea(
        tareaID: UUID,
        entregas: [EntregaTarea]
    ) -> [EntregaTarea] {
        entregas.filter {
            $0.tareaID == tareaID
        }
    }
}
