# Análisis de puntualidad de vuelos — BTS (2009–2019)

Proyecto integrador de análisis de datos mediante la metodología CRISP-DM.

![Estado](https://img.shields.io/badge/Estado-En%20desarrollo-blue)
![Metodología](https://img.shields.io/badge/Metodología-CRISP--DM-orange)
![Datos](https://img.shields.io/badge/Datos-BTS-green)
![PostgreSQL](https://img.shields.io/badge/Base%20de%20datos-PostgreSQL-336791)
![Docker](https://img.shields.io/badge/Infraestructura-Docker-2496ED)
![Python](https://img.shields.io/badge/Análisis-Python-3776AB)

## 1. Descripción del proyecto

El proyecto tiene como propósito desarrollar una solución analítica
integral utilizando datos históricos del transporte aéreo doméstico
de Estados Unidos, proporcionados por el Bureau of Transportation
Statistics (BTS).

Mediante la aplicación de la metodología CRISP-DM, se busca identificar
patrones de puntualidad, retrasos, cancelaciones y desempeño operacional
de aerolíneas, aeropuertos y rutas durante el período comprendido entre
enero de 2009 y diciembre de 2019.

La solución contempla procesos de extracción, transformación y carga
de datos, almacenamiento mediante un modelo dimensional en PostgreSQL,
análisis exploratorio y predictivo, y visualización de indicadores
mediante Looker Studio.

## 2. Objetivos

### Objetivo general

Medir y explicar la puntualidad de los vuelos domésticos de Estados
Unidos, identificando las aerolíneas, aeropuertos, rutas y horarios
que concentran retrasos y cancelaciones, sus principales causas y
los factores que permitan anticipar retrasos de llegada.

### Objetivos específicos

- Comparar la puntualidad y las tasas de cancelación entre
  aerolíneas y aeropuertos.
- Identificar patrones temporales de retraso según mes, día de
  la semana y franja horaria.
- Cuantificar la participación de las diferentes causas de retraso.
- Analizar las diferencias entre los horarios programados y reales
  de salida, llegada y duración de los vuelos.
- Desarrollar un dashboard interactivo y un modelo predictivo para
  clasificar los vuelos según el indicador de retraso de llegada
  ARR_DEL15.

## 3. Fuente de datos

| Característica | Descripción |
|---|---|
| Organismo | Bureau of Transportation Statistics (BTS) |
| Plataforma | TranStats |
| Dataset | Reporting Carrier On-Time Performance |
| Fecha inicial | 1 de enero de 2009 |
| Fecha final | 31 de diciembre de 2019 |
| Cobertura temporal | 11 años |
| Períodos mensuales | 132 |
| Granularidad | Un registro por vuelo programado |
| Variables originales seleccionadas | 49 |
| Volumen definitivo | Pendiente de validación del proceso ETL |

Fuente oficial: [BTS TranStats](https://www.transtats.bts.gov/)

El conjunto de datos definitivo será obtenido mediante procesos de
extracción, limpieza, transformación, integración y validación.

Los archivos de datos no se almacenarán directamente en GitHub debido
a su volumen. Su procedencia y mecanismo de acceso se documentarán en
el archivo [datos/README.md](datos/README.md).

## 4. Metodología

El proyecto se desarrolla mediante CRISP-DM, considerando las
siguientes fases:

| Fase | Aplicación en el proyecto |
|---|---|
| Business Understanding | Definición de objetivos, preguntas de negocio, indicadores y criterios de aceptación. |
| Data Understanding | Identificación de fuentes, descripción de variables, exploración y evaluación de calidad. |
| Data Preparation | Extracción, limpieza, transformación, integración y preparación del dataset definitivo. |
| Modeling | Implementación del modelo dimensional y desarrollo de modelos predictivos. |
| Evaluation | Validación de integridad, indicadores, modelos y resultados analíticos. |
| Deployment | Implementación de infraestructura, fuentes analíticas, dashboard y documentación operativa. |

## 5. Arquitectura propuesta

La solución integra componentes de ingeniería de datos,
almacenamiento, análisis e inteligencia de negocios.

```mermaid
flowchart TD
    A["BTS TranStats"] --> C["Procesos ETL"]
    B["Catálogos de referencia"] --> C

    C --> D["Dataset limpio"]
    D --> E["Carga masiva"]

    subgraph Infraestructura["Infraestructura Docker"]
        E --> F["PostgreSQL"]
        F --> G["Modelo dimensional"]
        G --> H["Vistas y estructuras analíticas"]
    end

    D --> I["Análisis exploratorio y predictivo"]
    H --> J["Looker Studio"]

    I --> K["Resultados e insights"]
    J --> K
```

GitHub se utiliza como repositorio central de código, configuración
y documentación, proporcionando control de versiones y trazabilidad
durante el desarrollo del proyecto.

## 6. Modelo dimensional

El modelo dimensional propuesto utiliza un esquema en estrella
orientado al análisis del desempeño operacional de los vuelos.

La tabla de hechos conserva una granularidad de un registro por
vuelo programado.

| Tabla | Tipo | Descripción |
|---|---|---|
| fact_vuelo | Hecho | Medidas operacionales, retrasos, duración, distancia y estado del vuelo. |
| dim_fecha | Dimensión | Atributos del calendario comprendido entre 2009 y 2019. |
| dim_aerolinea | Dimensión | Identificación y descripción de aerolíneas. |
| dim_aeropuerto | Dimensión | Información de aeropuertos, ubicación y atributos geográficos. |
| dim_franja_horaria | Dimensión | Clasificación de bloques horarios. |
| dim_cancelacion | Dimensión | Identificación y descripción de causas de cancelación. |

La dimensión de aeropuertos desempeña los roles de origen y destino,
mientras que la dimensión de franjas horarias desempeña los roles
de salida y llegada.

La incorporación de una dimensión climática adicional estará
condicionada a la disponibilidad y validación de fuentes externas.

La vista analítica `vw_vuelos_looker` facilitará la integración
del modelo dimensional con las herramientas de inteligencia de negocios.

## 7. Indicadores de negocio

| Código | Indicador |
|---|---|
| K1 | Puntualidad de llegada (%) |
| K2 | Puntualidad de salida (%) |
| K3 | Tasa de cancelación (%) |
| K4 | Tasa de desvío (%) |
| K5 | Retraso promedio de llegada |
| K6 | Retraso promedio de vuelos retrasados |
| K7 | Participación porcentual de cada causa de retraso |
| K8 | Desviación promedio de duración |
| K9 | Taxi-out promedio |
| K10 | Volumen de vuelos |

Los indicadores se calcularán respetando las poblaciones elegibles,
las reglas de tratamiento de valores faltantes y las definiciones
establecidas en la especificación analítica del equipo.

## 8. Tecnologías

| Tecnología | Propósito |
|---|---|
| Python | Extracción, transformación y análisis de datos. |
| Jupyter Notebook | Análisis exploratorio y experimentación. |
| PostgreSQL | Almacenamiento y procesamiento del modelo dimensional. |
| SQL | Implementación, carga, validación y consultas analíticas. |
| Docker | Contenerización de la infraestructura. |
| Docker Compose | Configuración y ejecución reproducible de servicios. |
| Looker Studio | Visualización de indicadores y dashboard interactivo. |
| Git | Control de versiones. |
| GitHub | Repositorio central y colaboración. |

Las versiones definitivas de las tecnologías y dependencias se
documentarán conforme sean implementadas y validadas.

## 9. Estructura del repositorio

```text
analisis-vuelos-bts/
├── analisis/
│   ├── exploratorio/
│   ├── modelos/
│   └── resultados/
├── bi/
│   ├── dashboard/
│   └── fuentes/
├── datos/
│   ├── origen/
│   ├── procesados/
│   ├── referencia/
│   └── README.md
├── documentacion/
│   ├── arquitectura/
│   ├── calidad/
│   ├── crisp-dm/
│   ├── diccionario/
│   ├── evidencias/
│   └── manuales/
├── etl/
│   ├── extraccion/
│   └── transformacion/
├── sql/
│   ├── carga/
│   ├── dimensiones/
│   ├── esquemas/
│   ├── hechos/
│   ├── indices/
│   ├── mantenimiento/
│   ├── validaciones/
│   └── vistas/
├── .gitignore
└── README.md
```

Los directorios `datos/origen`, `datos/procesados` y `datos/referencia`
corresponden al entorno local y están excluidos del control de versiones.

Los archivos de configuración de infraestructura y dependencias se
incorporarán conforme avance la implementación.

## 10. Organización del equipo

| Rol | Responsabilidades |
|---|---|
| Data Administrator | Gobierno de datos, diccionario, calidad y documentación CRISP-DM. |
| BI Analyst 1 | Objetivos, preguntas de negocio, indicadores y diseño dimensional. |
| BI Analyst 2 | Diseño, implementación, validación y publicación del dashboard. |
| Data Analyst | Análisis exploratorio, estadístico, modelos predictivos e interpretación de resultados. |
| Data Engineer 1 | Adquisición, limpieza, transformación e integración del dataset. |
| Data Engineer 2 | Infraestructura, PostgreSQL, implementación dimensional, carga, validación y fuentes analíticas. |

## 11. Requisitos de instalación

Para reproducir los componentes del proyecto se contempla la
utilización de:

- Git.
- Docker con Docker Compose.
- Python y las dependencias correspondientes.
- Un cliente de PostgreSQL.
- Espacio de almacenamiento suficiente para los datasets y la base de datos.

Los requisitos específicos y procedimientos de instalación se
documentarán en el manual técnico.

### Clonación del repositorio

```bash
git clone https://github.com/aja21791/analisis-vuelos-bts.git

cd analisis-vuelos-bts
```

### Creación de directorios locales de datos

En Windows, mediante PowerShell:

```powershell
New-Item -ItemType Directory -Force -Path `
    "datos/origen", `
    "datos/referencia", `
    "datos/procesados"
```

En Linux o macOS:

```bash
mkdir -p datos/origen datos/referencia datos/procesados
```

Las instrucciones para iniciar la infraestructura, configurar
PostgreSQL y ejecutar los procesos de carga se incorporarán después
de validar dichos componentes.

Consulta la documentación técnica:

[Arquitectura e instalación de la infraestructura](documentacion/arquitectura/arquitectura_infraestructura.md)

## 12. Seguridad y reproducibilidad

El proyecto establece los siguientes principios:

- Mantener las credenciales fuera del repositorio público.
- Utilizar variables de entorno para configuraciones sensibles.
- Excluir archivos masivos de datos y respaldos mediante `.gitignore`.
- Versionar scripts, configuraciones y documentación técnica.
- Documentar la procedencia y las transformaciones de los datos.
- Validar la integridad y consistencia del modelo dimensional.
- Proporcionar mecanismos reproducibles de instalación y carga.
- Revisar los archivos antes de publicarlos en GitHub.

## 13. Estado del proyecto

El proyecto se encuentra en desarrollo.

| Componente | Estado |
|---|---|
| Objetivos y preguntas de negocio | Definidos |
| Indicadores K1–K10 | Definidos |
| Selección de variables | Definida |
| Diseño del modelo dimensional | Disponible |
| Repositorio y estructura inicial | En configuración |
| Infraestructura Docker | Implementada y validada localmente |
| Configuración de PostgreSQL | Pendiente de implementación |
| Dataset definitivo | Pendiente de confirmación |
| Implementación y carga dimensional | Pendiente |
| Validación de integridad | Pendiente |
| Fuente analítica para Looker Studio | Pendiente |

Esta sección se actualizará conforme se completen y validen
los componentes del proyecto.

## 14. Contexto académico

Proyecto integrador de Introducción al Análisis de Datos.

Maestría en Ingeniería para la Industria — Ciencias de la Computación.

Universidad de San Carlos de Guatemala.

## 15. Referencias

- Bureau of Transportation Statistics. TranStats Data Library.
  https://www.transtats.bts.gov/
- Kimball, R., & Ross, M. (2013). The Data Warehouse Toolkit:
  The Definitive Guide to Dimensional Modeling (3rd ed.). Wiley.
- PostgreSQL Documentation. https://www.postgresql.org/docs/
- Docker Documentation. https://docs.docker.com/
- Python Documentation. https://docs.python.org/
- Looker Studio Documentation.
  https://cloud.google.com/looker/docs/studio
