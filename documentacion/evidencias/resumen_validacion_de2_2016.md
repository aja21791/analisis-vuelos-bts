# Resumen de validación técnica — Data Engineer 2

Fecha de cierre técnico local: 9 de diciembre de 2026 (Guatemala). Fuente de evidencia: resultados de terminal comunicados por DE2. Este resumen no sustituye los logs originales, el manifiesto ni el respaldo.

| Actividad | Resultado observado |
|---|---|
| 13.1 Repositorio | Estructura GitHub creada; publicación de cambios finales pendiente de confirmación |
| 13.2 Docker | Contenedor healthy, volumen persistente y puerto loopback |
| 13.3 PostgreSQL | PostgreSQL 18.7; autenticación y conexión local verificadas |
| 14.1–14.2 Modelo y DDL | 6 dimensiones, 1 hecho, 7 PK, 10 FK, 7 UNIQUE |
| 14.3–14.4 Carga | 5,518,856 vuelos; 184.1 s de carga; 6,714,714 registros en tablas base |
| 14.5 Integridad | Conteos, referencias, asociaciones climáticas y cobertura mensual verificados |
| 14.6 Vista detallada | 106 columnas; 0 claves faltantes y 0 diferencias en cinco variables derivadas |
| 14.7 Fuentes BI | 3 materializaciones y 3 CSV; 0 diferencias por grupo; exportación código 0 |
| 14.8 Manual y recuperación | Manual actualizado; 3 vistas materializadas restauradas con 0 diferencias, código 0 |
| 14.9 Monitoreo | 2,254 MB de base; 18 índices, 0 inválidos; CPU 0.37%, memoria 29.39% |

## Resultados de exportación

| Archivo | Filas | Bytes |
|---|---:|---:|
| indicadores_2016.csv | 178,196 | 43,027,068 |
| retrasos_2016.csv | 354,938 | 15,811,027 |
| patrones_2016.csv | 2,182,273 | 91,666,059 |
| Total | 2,715,407 | 150,504,154 |

Cada fuente cumple 95,000,000 bytes. No sumar filas para contar vuelos. Los hashes reales se encuentran en manifest.json; no se inventan aquí.

| KPI | Resultado |
|---|---:|
| K1 | 82.5346% |
| K2 | 82.7753% |
| K3 | 1.1817% |
| K4 | 0.2444% |
| K5 | 3.5777 min |
| K6 | 62.1248 min |
| K7 aerolínea | 32.6061% |
| K7 clima | 4.3837% |
| K7 NAS | 23.6489% |
| K7 seguridad | 0.1362% |
| K7 aeronave tardía | 39.2251% |
| K8 | −5.3703 min |
| K9 | 16.1763 min |
| K10 | 5,518,856 |

## Incidencias y resolución

- COPY: identificador TAIL_NUM en mayúsculas; carga posterior correcta.
- Etiquetas derivadas: guion frente a raya corta y Avión tardío frente a Aeronave tardía. Estandarización conforme al Parquet; comparación final cero diferencias.
- Restauración: 478,602 diferencias en mv_bi_retrasos al transmitir SQL sin ajuste de codificación. UTF-8 explícito en PowerShell y cliente PostgreSQL resolvió la incidencia; las tres materializaciones pasaron sin diferencias.
- BigQuery: transferencia cancelada por decisión de evitar costos variables; arquitectura final usa CSV. Eliminación de recursos cloud no confirmada.

## Evidencias que se conservan fuera de GitHub

Guardar en Drive del equipo, bajo 04_Engineering/Data_Engineer_2/: salidas originales de carga e integridad, validación de vista, exportación y manifiesto, respaldo y SHA256, validación de restauración, monitoreo y confirmación de entrega a BI2. No compartir .env ni credenciales. Este documento solo contiene resultados agregados.

## Alcance y pendientes

La implementación técnica local está validada para 2016, no para todo 2009–2019. Abril tiene cobertura incompleta. No se ha confirmado el tamaño/hash del dump en esta conversación ni la ejecución del restaurador actualizado como un único proceso. No se ha comprobado la importación real en Looker Studio, los filtros compartidos, el rendimiento concurrente, el enlace público, el PR definitivo ni la entrega efectiva a BI2. El dashboard es responsabilidad de BI2; DE2 proporciona las fuentes y documentación de conexión.
