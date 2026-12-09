# Guía de colaboración

## Propósito

Establecer las convenciones de trabajo colaborativo y control de
versiones del proyecto de análisis de vuelos BTS (2009–2019).

## Estrategia de ramas

El proyecto utiliza GitHub Flow.

La rama `main` contiene los componentes integrados y validados.
Cada actividad deberá desarrollarse en una rama temporal.

## Nomenclatura de ramas

Formato:

`componente/descripcion-actividad`

Prefijos permitidos:

- infraestructura/
- etl/
- sql/
- analisis/
- bi/
- documentacion/
- correccion/
- repositorio/

## Convención de commits

Formato:

`tipo(alcance): descripcion del cambio`

Tipos permitidos:

- feat: nueva funcionalidad.
- fix: corrección de errores.
- docs: documentación.
- chore: configuración y mantenimiento.
- refactor: reestructuración de código.
- perf: optimización de rendimiento.
- test: pruebas y validaciones.
- build: infraestructura y dependencias.

## Procedimiento de colaboración

1. Actualizar la rama principal.
2. Crear una rama para la actividad.
3. Implementar los cambios correspondientes.
4. Validar los archivos y resultados.
5. Realizar commits descriptivos.
6. Publicar la rama en GitHub.
7. Crear un Pull Request hacia main.
8. Revisar e integrar los cambios.
9. Eliminar la rama cuando corresponda.

## Ejemplo de trabajo

```bash
git switch main
git pull --ff-only origin main

git switch -c sql/crear-modelo-dimensional

# Implementar y validar los cambios.

git status
git add sql/
git diff --cached --check
git commit -m "feat(sql): implementar modelo dimensional"
git push -u origin sql/crear-modelo-dimensional
```

## Responsabilidades por componente

| Directorio | Responsable principal |
|---|---|
| etl/ | Data Engineer 1 |
| sql/ | Data Engineer 2 |
| analisis/ | Data Analyst |
| bi/ | BI Analysts y Data Engineer 2 |
| documentacion/ | Todos los integrantes |

## Seguridad

- No publicar credenciales, contraseñas ni tokens.
- No incorporar archivos .env con valores reales.
- No publicar datasets masivos ni respaldos de bases de datos.
- Revisar los archivos antes de realizar commits.
- Utilizar cuentas individuales de GitHub.
- Evitar publicar información personal o documentación interna.

## Convenciones de archivos

Los nombres de archivos y directorios deberán utilizar minúsculas,
sin espacios ni tildes, conservando las denominaciones técnicas
estándar cuando corresponda.

Los archivos SQL y Python utilizarán snake_case.

Se conservarán los nombres originales de los campos BTS y los
identificadores establecidos en el modelo dimensional.

Los archivos de texto utilizarán UTF-8 y las reglas de saltos
de línea definidas en .gitattributes.

## Integración de cambios

Los Pull Requests deberán describir el propósito de los cambios,
los componentes afectados y las validaciones realizadas.

Se priorizarán cambios pequeños, verificables y relacionados
con una actividad específica del proyecto.
