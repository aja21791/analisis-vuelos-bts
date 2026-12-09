# Arquitectura de infraestructura de datos

## 1. Objetivo

Implementar una infraestructura de almacenamiento y procesamiento
de datos mediante PostgreSQL y Docker Compose, proporcionando
un entorno reproducible, configurable y persistente para el
proyecto de análisis de vuelos BTS (2009–2019).

## 2. Tecnologías utilizadas

| Componente | Versión validada |
|---|---|
| Docker Desktop | 4.87.0 |
| Docker Engine | 29.7.2 |
| Docker Compose | 5.4.0 |
| WSL | 2.7.11.0 |
| PostgreSQL | 18.7 |
| Imagen Docker | postgres:18.7-trixie |
| Distribución base | Debian Trixie |
| Arquitectura validada | Linux AMD64 |

Las versiones de Docker corresponden al entorno donde se realizó
la validación inicial y no constituyen requisitos de versión exacta
para todos los integrantes.

## 3. Arquitectura física

```mermaid
flowchart TD

    subgraph Host["Equipo anfitrión"]
        A["Repositorio Git"]
        B["Python / Jupyter"]
        C["Cliente SQL"]
        D["Dataset local"]
    end

    A --> E["Docker Compose"]

    subgraph Docker["Docker Desktop / WSL 2"]
        E --> F["PostgreSQL 18.7"]
        F --> G[("Volumen postgres_datos")]
    end

    B --> F
    C --> F
    D --> B

    F -.-> H["Fuentes analíticas para BI"]
```

El motor PostgreSQL se ejecuta dentro de un contenedor Linux,
mientras que el almacenamiento se mantiene en un volumen
administrado por Docker.

La integración con las herramientas de inteligencia de negocios
corresponde a una fase posterior.

## 4. Identificación de componentes

| Componente | Identificador |
|---|---|
| Proyecto Compose | analisis-vuelos-bts |
| Servicio | postgres |
| Contenedor | bts-postgres |
| Base de datos | vuelos_bts |
| Usuario administrador inicial | bts_admin |
| Volumen lógico | postgres_datos |
| Volumen físico | analisis-vuelos-bts_postgres_datos |
| Red | analisis-vuelos-bts_default |
| Dirección publicada | 127.0.0.1 |
| Puerto predeterminado | 5432 |
| Punto de montaje | /var/lib/postgresql |
| Directorio de datos | /var/lib/postgresql/18/docker |

## 5. Organización lógica prevista

La base de datos se organizará mediante tres esquemas:

| Esquema | Propósito |
|---|---|
| staging | Recepción, preparación y validación de datos. |
| dimensional | Implementación del modelo en estrella. |
| analitica | Vistas y estructuras para inteligencia de negocios. |

Estos esquemas corresponden al diseño previsto y todavía no
han sido implementados.

## 6. Recursos del entorno de validación

| Recurso | Capacidad identificada |
|---|---|
| Procesador | Intel Core Ultra 7 255HX |
| Procesadores lógicos | 20 |
| Memoria física reconocida | 31.43 GiB |
| Memoria visible para Docker | 15.34 GiB |
| Almacenamiento libre en Windows | 709.90 GiB |
| Almacenamiento virtual libre en Docker | 951 GiB |

La capacidad virtual de Docker no sustituye la disponibilidad
real de almacenamiento físico.

## 7. Configuración de recursos

Los recursos se parametrizan mediante el archivo .env,
permitiendo adaptar la infraestructura a cada computadora.

| Parámetro | 8 GiB RAM | 16 GiB RAM | 32 GiB RAM |
|---|---:|---:|---:|
| POSTGRES_CPUS | 2.0 | 4.0 | 8.0 |
| POSTGRES_MEM_LIMIT | 2g | 5g | 12g |
| POSTGRES_SHM_SIZE | 256m | 512m | 1g |
| POSTGRES_SHARED_BUFFERS | 512MB | 1GB | 3GB |
| POSTGRES_EFFECTIVE_CACHE_SIZE | 1GB | 3GB | 8GB |
| POSTGRES_WORK_MEM | 8MB | 16MB | 32MB |
| POSTGRES_MAINTENANCE_WORK_MEM | 128MB | 256MB | 512MB |
| POSTGRES_MAX_WAL_SIZE | 2GB | 4GB | 8GB |
| POSTGRES_MAX_CONNECTIONS | 30 | 30 | 30 |

Los perfiles son orientativos. Deben ajustarse a los recursos
efectivamente disponibles en Docker.

Únicamente el perfil de 12 GiB y 8 CPU ha sido validado en el
entorno inicial. Los demás perfiles todavía no han sido
evaluados mediante cargas reales.

## 8. Instalación y ejecución

### 8.1. Requisitos

- Git.
- Docker con soporte para contenedores Linux.
- Docker Compose.
- Espacio de almacenamiento suficiente.
- Puerto TCP disponible para PostgreSQL.

### 8.2. Clonar el repositorio

```bash
git clone https://github.com/aja21791/analisis-vuelos-bts.git
cd analisis-vuelos-bts
```

### 8.3. Crear la configuración local

En Windows, mediante PowerShell:

```powershell
if (-not (Test-Path ".env")) {
    Copy-Item ".env.example" ".env"
}
```

En Linux o macOS:

```bash
test -f .env || cp .env.example .env
```

Editar el archivo .env, establecer una contraseña segura e
independiente y ajustar los recursos disponibles.

No compartir ni versionar el archivo .env.

### 8.4. Validar la configuración

```bash
docker compose config --quiet
```

### 8.5. Descargar la imagen

```bash
docker compose pull postgres
```

### 8.6. Iniciar la infraestructura

```bash
docker compose up -d --wait --wait-timeout 120
```

### 8.7. Verificar el funcionamiento

```bash
docker compose ps
```

El servicio deberá alcanzar el estado healthy.

## 9. Conexión a PostgreSQL

| Parámetro | Valor predeterminado |
|---|---|
| Host | 127.0.0.1 |
| Puerto | 5432 |
| Base de datos | vuelos_bts |
| Usuario | bts_admin |
| Contraseña | Valor configurado localmente |

Los valores deben coincidir con la configuración efectiva
del archivo .env.

Para ingresar mediante el cliente integrado:

```bash
docker compose exec postgres sh -c 'PGPASSWORD=$POSTGRES_PASSWORD exec psql -X -h postgres -U $POSTGRES_USER -d $POSTGRES_DB'
```

Ejecutar la siguiente consulta:

```sql
SELECT current_database(), current_user, version();
```

Para salir del cliente:

```text
\q
```

## 10. Operaciones habituales

| Operación | Comando |
|---|---|
| Iniciar servicio | docker compose up -d |
| Detener servicio | docker compose stop |
| Reiniciar servicio | docker compose restart |
| Consultar estado | docker compose ps |
| Consultar registros | docker compose logs --tail 100 postgres |
| Consultar consumo | docker stats --no-stream bts-postgres |
| Eliminar contenedor y red | docker compose down |

Los comandos anteriores conservan el volumen nombrado.

No ejecutar docker compose down -v durante la operación habitual,
puesto que elimina los volúmenes administrados por el proyecto
y puede provocar la pérdida de los datos almacenados.

## 11. Persistencia de almacenamiento

El volumen postgres_datos mantiene la información de PostgreSQL
independientemente del ciclo de vida del contenedor.

Se realizó una prueba de persistencia mediante la creación de
una tabla de control, la inserción de un registro y la recreación
forzada del contenedor.

La prueba permitió confirmar la conservación del volumen,
del registro y de su contenido.

El volumen persistente no constituye un respaldo de la base
de datos.

## 12. Resultados de validación

Fecha de ejecución: 9 de diciembre de 2026.

| Indicador | Resultado |
|---|---|
| Descarga de imagen | Exitosa |
| Tiempo de descarga | 19.2 segundos |
| Inicialización del contenedor | 6.4 segundos |
| Estado del servicio | Healthy |
| Límite de memoria | 12 GiB |
| Límite de CPU | 8 |
| Memoria compartida | 1 GiB |
| Consumo inicial de memoria | 109.3 MiB |
| Utilización inicial de CPU | 0.03% |
| Tamaño inicial de PostgreSQL | 47 MiB |
| Conectividad TCP desde Windows | Exitosa |
| Conexión SQL | Exitosa |
| Recreación del contenedor | 6.2 segundos |
| Conservación del volumen | Confirmada |
| Integridad del registro | Confirmada |
| Rechazo de contraseña incorrecta por red Docker | Confirmado |
| Limpieza de objetos de prueba | Exitosa |

Las mediciones corresponden a la infraestructura inicial,
sin el dataset definitivo ni cargas analíticas reales.

### Identificación de la imagen

Etiqueta:

`postgres:18.7-trixie`

Digest reportado:

`sha256:64c8b0d31e4ab6ea665e8426ea406a94bf52de3c05b3a4a8bf713704eefa9328`

### Evidencia de persistencia

| Indicador | Valor |
|---|---|
| Contenedor inicial | af823c3c319d |
| Contenedor recreado | b54d79c8ece4 |
| Registro | BTS-PERSISTENCIA-001 |
| Hash inicial | 8cf9c70c8ffd017c7ff499108c76c7a6 |
| Hash final | 8cf9c70c8ffd017c7ff499108c76c7a6 |

## 13. Seguridad

- Publicación del puerto restringida a localhost.
- Contraseñas independientes por integrante.
- Exclusión del archivo .env mediante .gitignore.
- Rotación de registros del contenedor.
- Autenticación SCRAM-SHA-256 para conexiones no locales.
- Revisión de credenciales antes de publicar archivos.

Se identificaron reglas trust para conexiones locales y
loopback dentro de PostgreSQL. Estas reglas serán revisadas
durante la configuración de seguridad del motor.

La infraestructura actual está destinada a desarrollo local
y no constituye un despliegue de producción.

## 14. Portabilidad y distribución de datos

Docker Compose permite reproducir el entorno tecnológico en
distintos equipos, ajustando los recursos mediante .env.

Los volúmenes son locales a cada instalación de Docker.
Clonar el repositorio no implica obtener los datos contenidos
en el volumen de PostgreSQL.

Para reproducir el modelo completo, cada integrante deberá
ejecutar los scripts de implementación y carga o restaurar
un respaldo compatible proporcionado por el equipo.

## 15. Actividades pendientes

- Configuración específica y seguridad de PostgreSQL.
- Creación de esquemas y roles.
- Implementación del modelo dimensional.
- Carga del dataset definitivo.
- Validación de integridad y rendimiento.
- Configuración de fuentes analíticas.
- Integración con Looker Studio.
- Estrategia de respaldo y mantenimiento.

## 16. Referencias

- Docker Compose:
  https://docs.docker.com/compose/

- Imagen oficial de PostgreSQL:
  https://hub.docker.com/_/postgres

- Documentación de PostgreSQL 18:
  https://www.postgresql.org/docs/18/
