# Fuentes BI — BTS 2016 (CSV agregados)

Arquitectura definitiva: PostgreSQL local → `vw_vuelos_looker` → tres vistas materializadas → CSV → conector de subida de archivos de Looker Studio (Data Studio). No se utiliza BigQuery ni se abre el puerto 5432. No se exporta una segunda copia detallada del Parquet. DE2 entrega archivos y evidencias; BI2 construye y publica el dashboard.

## Generación

Desde la raíz del repositorio, con PostgreSQL activo y el entorno Python que realizó la carga. No repetir DDL ni carga inicial.

```powershell
Invoke-BtsSql 'sql/vistas/02_crear_vistas_materializadas_bi.sql'
python -u bi/fuentes/exportar_agregados_bi.py --version v1
```

La primera instrucción se ejecuta una sola vez. El exportador utiliza Psycopg y python-dotenv ya instalados, valida las tres vistas por grupo contra la vista de detalle, comprueba los indicadores conocidos de 2016, calcula K1–K10 y exporta desde una sola transacción de lectura repetible. Si ya existen las vistas, no recrearlas; si se modificó el detalle, refrescar las tres en una transacción (REFRESH MATERIALIZED VIEW). Si ya existe csv_v1 usar --version v2. No anexar un CSV nuevo a un dataset viejo con datos superpuestos. Los archivos solo quedan publicados localmente si todos pasan las pruebas de conteo, cabecera y tamaño.

## Contrato de fuentes

Todas preservan año, mes, código de aerolínea, origen, destino, estado geográfico de origen/destino y estado operativo (`estado_vuelo`). El filtro temporal global es por año y mes (no fecha individual). El campo `periodo` de la fuente principal representa el primer día de cada mes. No usarlo como filtro diario. La fuente principal añade nombres y coordenadas redondeadas a 6 decimales para mapas, y ruta. Los campos `origen_geo` y `destino_geo` son latitud,longitud. Los códigos de origen/destino se mantienen separados. No unir las tres fuentes entre sí: sus granularidades son distintas y podría multiplicarse el volumen.

| CSV | Grano | Gráficos |
|---|---|---|
| indicadores_2016.csv | Mes, aerolínea, origen, destino, estados y estado operativo | R1, R2, R3, R5, R6; causas R4 |
| retrasos_2016.csv | Mismos filtros + rango de retraso | R4, histograma; excluir nulos de ARR_DELAY_NEW |
| patrones_2016.csv | Mismos filtros + día de semana + franja de salida, solo operados | R7, puntualidad por franja y día |

`franja_id`: 0 = 0001-0559; 1..18 = 0600-0659 hasta 2300-2359 (hora inicial = id + 5). Para mapa de calor usar `dia_semana` (1=lunes, 7=domingo) y `franja_id` o etiquetas calculadas. El orden es numérico. En la fuente de retrasos, ordenar por `orden_rango` 0..5 ascendente. El histograma tiene como denominador los vuelos con rango conocido. No se conservan aquí detalle por vuelo, filtros diarios arbitrarios ni análisis exploratorio meteorológico individual; permanecen disponibles en PostgreSQL y el Parquet original.

## Fórmulas de Looker Studio

Configurar dimensiones como no agregadas y métricas numéricas como SUM. No usar Record Count para contar vuelos. Las tasas devuelven fracciones, formatear como porcentaje; no multiplicar por 100 en Looker. Los promedios se muestran en minutos. Si el denominador es cero devolver nulo (CASE WHEN SUM(denominador)>0 THEN SUM(numerador)/SUM(denominador) END). K7 usa minutos y no frecuencia de la causa principal.

| KPI | Numerador | Denominador |
|---|---|---|
| K1 | SUM(puntuales_llegada) | SUM(operados) |
| K2 | SUM(puntuales_salida) | SUM(no_cancelados) |
| K3 | SUM(cancelados) | SUM(vuelos) |
| K4 | SUM(desviados) | SUM(vuelos) |
| K5 | SUM(suma_retraso_llegada) | SUM(n_retraso_llegada) |
| K6 | SUM(suma_retraso_retrasados) | SUM(n_retraso_retrasados) |
| K7 | SUM(min_aerolinea) o SUM(min_clima), SUM(min_nas), SUM(min_seguridad), SUM(min_aeronave_tardia) | SUM(min_aerolinea)+SUM(min_clima)+SUM(min_nas)+SUM(min_seguridad)+SUM(min_aeronave_tardia) |
| K8 | SUM(suma_desviacion) | SUM(n_desviacion) |
| K9 | SUM(suma_taxi_out) | SUM(n_taxi_out) |
| K10 | SUM(vuelos) | — |

Para R5: retraso de salida SUM(suma_retraso_salida)/SUM(n_retraso_salida) sobre no cancelados; retraso de llegada K5; duración programada y real SUM(suma_duracion_programada)/SUM(n_duracion), SUM(suma_duracion_real)/SUM(n_duracion), ambas sobre operados con ambas duraciones presentes. Para R4 usar SUM(vuelos_rango); K7 se puede mostrar como cinco series de métricas de participación en una barra apilada. Para rankings aplicar filtro de métrica agregada SUM(vuelos)>=1000 (umbral de vuelos programados propuesto; confirmar universo con BI1), ordenar por K1 ascendente y mostrar top 10. Para mapa de calor usar K1 sobre la fuente patrones. Los vuelos cancelados/desviados no pertenecen a su universo. Los KPIs en el manifiesto SQL se expresan en porcentaje para K1–K4 y K7, minutos para promedios, volumen para K10.

## Carga en Looker Studio y pruebas de aceptación

1. Entregar los tres CSV y manifest.json de la misma versión a BI2. Cada CSV debe pesar <=95,000,000 bytes (margen conservador frente a 100 MB del conector). Verificar además la cuota disponible de almacenamiento de la cuenta (2 GB total por usuario). No usar Google Cloud Storage ni BigQuery como conector.
2. En Looker Studio crear tres fuentes mediante «Subir archivos CSV» / File Upload, un dataset por archivo. Verificar codificación UTF-8, separador coma, tipos y conteos. Cada conjunto nuevo debe estar vacío para evitar duplicados al importar. Si falla el límite, no publicar ni eliminar filtros silenciosamente; evaluar granularidad con BI1/BI2.
3. Configurar identificadores comunes de campo en el informe (no basta con tener el mismo nombre): año, mes, aerolinea_codigo, origen, destino, origen_estado, destino_estado y estado_vuelo. En el menú del informe: Recurso > Gestionar nombres e IDs de campos > Añadir sustitución de campo; asignar el mismo ID a cada campo equivalente en las tres fuentes, preferiblemente antes de crear gráficos (cambiar un ID ya usado exige volver a seleccionar el campo en el gráfico). Verificar tipo compatible y alcance de los controles en cada fuente. Si la cuenta no permite unificar IDs, usar controles específicos por página/fuente y acordar la limitación con BI1/BI2; no declarar filtros globales funcionales sin probarlos.
4. Verificar K10=5,518,856, K1=82.53% (aprox.), K5=3.5777 min y demás KPIs del manifiesto; repetir pruebas con mes, aerolínea, ambos aeropuertos y estado seleccionados simultáneamente. Confirmar que cada gráfico afectado cambia según el mismo universo. Comparar con PostgreSQL filtrando las mismas dimensiones. No mezclar fuentes por joins.
5. Compartir informe como lector con cualquier persona con el enlace si la cuenta lo permite. Probar desde incógnito y comprobar que no solicita acceso a una base de datos local. Confirmar acceso a datos y restricciones de descarga acordadas por el equipo. El enlace depende de la disponibilidad y permisos del servicio de Looker Studio, no de Docker.

Abril 2016 tiene cobertura incompleta; conservar los registros, añadir advertencia y excluir de comparaciones que requieran cobertura comparable. No presentar datos de 2009–2019 como disponibles; el calendario histórico no implica vuelos cargados.

Referencias oficiales: https://docs.cloud.google.com/data-studio/upload-csv-files ; https://docs.cloud.google.com/data-studio/use-controls-across-data-sources .

## Resultados de la exportación v1

| CSV | Filas | Bytes |
|---|---:|---:|
| indicadores_2016.csv | 178,196 | 43,027,068 |
| retrasos_2016.csv | 354,938 | 15,811,027 |
| patrones_2016.csv | 2,182,273 | 91,666,059 |

Exportación validada localmente con cero diferencias por grupo y código 0. Total: 150,504,154 bytes sin manifiesto. Patrones cumple el límite preventivo con un margen de 3,333,941 bytes; probar importación y rendimiento especialmente en esta fuente. Valores de referencia sin filtros: K1 82.5346%, K2 82.7753%, K3 1.1817%, K4 0.2444%, K5 3.5777 min, K6 62.1248 min, K8 −5.3703 min, K9 16.1763 min, K10 5,518,856 vuelos. K7: aerolínea 32.6061%, clima 4.3837%, NAS 23.6489%, seguridad 0.1362%, aeronave tardía 39.2251%. La importación y los filtros efectivos en Looker Studio no están certificados aún. No ejecutar nuevamente la exportación v1 si ya existe.
