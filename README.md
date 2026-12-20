# 愛理教室 — Airi Kyoshitsu

## Descripción

Airi Kyoshitsu es una aplicación móvil para iOS orientada a la gestión académica y al aprendizaje del idioma japonés.

El proyecto ha sido desarrollado como Trabajo de Fin de Grado con el objetivo de centralizar la gestión de una academia de japonés y facilitar la comunicación entre sus integrantes, incorporando herramientas complementarias para el aprendizaje del idioma.

## Funcionalidades

La aplicación dispone de tres perfiles de usuario con diferentes permisos y funcionalidades.

### Administrador

- Gestión de usuarios.
- Gestión de clases.
- Asignación de profesores y estudiantes.
- Consulta de información académica.

### Profesor

- Gestión de las clases asignadas.
- Publicación de tareas y materiales.
- Evaluación de entregas.
- Consulta del rendimiento académico.
- Comunicación con los estudiantes.

### Estudiante

- Consulta de clases y materiales.
- Realización y entrega de tareas.
- Consulta de calificaciones.
- Comunicación con otros usuarios autorizados.
- Aprendizaje mediante actividades interactivas.
- Consulta de clasificaciones.

### Funcionalidades generales

- Autenticación y gestión de sesiones.
- Control de acceso según el perfil del usuario.
- Mensajería interna.
- Envío de archivos adjuntos.
- Personalización del perfil.
- Compatibilidad con el modo claro y oscuro.
- Internacionalización en español, inglés y japonés.
- Adaptación del tamaño del texto.

## Tecnologías utilizadas

| Tecnología | Finalidad |
| --- | --- |
| Swift | Desarrollo de la aplicación iOS |
| SwiftUI | Desarrollo de la interfaz gráfica |
| Xcode | Entorno de desarrollo |
| Python | Desarrollo del servidor |
| FastAPI | Implementación de la API REST |
| Uvicorn | Ejecución del servidor |
| SQLite | Persistencia de datos |
| Postman | Validación de la API |

## Arquitectura

El sistema sigue una arquitectura cliente-servidor.

La aplicación iOS se comunica con el servidor mediante peticiones HTTP a una API REST. El servidor gestiona la lógica de negocio, la autenticación, los permisos de acceso y la persistencia de la información.

La base de datos SQLite permite almacenar la información académica, los usuarios y los datos asociados a las funcionalidades de la aplicación.

## Requisitos de ejecución

Para ejecutar la aplicación iOS es necesario disponer de un equipo con macOS y una versión compatible de Xcode.

El servidor requiere Python y las dependencias especificadas en el archivo `requirements.txt`.

### Configuración del servidor

Desde la carpeta `Backend`, crear y activar un entorno virtual:

```bash
python3 -m venv .venv
source .venv/bin/activate
```

Instalar las dependencias:

```bash
python -m pip install -r requirements.txt
```

En una instalación nueva, crear la primera cuenta administrativa de forma interactiva:

```bash
python crear_administrador.py
```

Iniciar el servidor:

```bash
uvicorn main:app --host 0.0.0.0 --port 8000
```

### Configuración de la aplicación iOS

1. Abrir el proyecto en Xcode.
2. Seleccionar un simulador o dispositivo iOS compatible.
3. Configurar la dirección del servidor en `ConfiguracionAPI.swift`.
4. Compilar y ejecutar la aplicación.

Para utilizar un dispositivo físico, será necesario configurar la firma de desarrollo y establecer la comunicación con el servidor mediante la red local.

## Seguridad y privacidad

La aplicación incorpora mecanismos de autenticación, almacenamiento seguro de contraseñas, gestión de sesiones y control de acceso a los recursos según los permisos de cada usuario.

Por motivos de privacidad, el repositorio no incluye las bases de datos locales, los archivos privados de los usuarios ni las configuraciones personales del entorno de desarrollo.

## Pruebas y validación

Durante el desarrollo se han realizado pruebas funcionales, pruebas de la API y pruebas de regresión.

La aplicación también ha sido validada mediante su ejecución en el simulador de iOS y en un dispositivo iPhone físico.

## Líneas de trabajo futuro

Se contempla la ampliación de las funcionalidades de aprendizaje mediante nuevas actividades interactivas, la incorporación de un sistema de notificaciones y el desarrollo de herramientas personales de consulta y almacenamiento de vocabulario y kanji.

## Autor

José Manuel García Llamas.
