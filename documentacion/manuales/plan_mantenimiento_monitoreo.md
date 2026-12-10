# Plan de mantenimiento y monitoreo — PostgreSQL BTS

El sistema corresponde a un conjunto histórico de datos, por lo que no requiere procesamiento continuo ni orquestación adicional. Este plan propone controles operativos; no declara que exista un servicio de monitoreo automatizado. Responsable técnico: DE2; BI2 valida disponibilidad de la fuente y dashboard; administrador del proyecto coordina accesos y evidencias.

| Control | Frecuencia propuesta | Evidencia / criterio | Acción ante desviación |
|---|---|---|---|
| Disponibilidad | Antes de cada sesión y entrega | docker compose ps; healthy | Revisar logs y conectividad; reiniciar solo si procede, sin eliminar volumen. |
| CPU/memoria | Durante cargas, transferencias o consultas exigentes | docker stats; uso respecto al límite 12 GiB local | Reducir concurrencia/lotes si hay presión sostenida; no cambiar parámetros sin prueba. |
| Almacenamiento | Antes y después de carga/respaldo/restauración; semanal durante trabajo | pg_database_size, pg_total_relation_size, espacio físico Windows y volumen; referencia final 2,254 MB de BD según pg_size_pretty (1,980 MB antes de la capa BI) | Conservar margen para WAL y duplicación temporal; revisar temporales y copias. Umbral operativo propuesto: alertar si disco físico supera 80%. |
| Integridad | Después de cambios/restauraciones; antes de entrega | 02_validar_integridad.sql, 03_validar_vista.sql y 04_validar_vistas_bi.sql, salida 0 | Bloquear publicación, preservar datos y revisar incidente. |
| Rendimiento | Si filtros o consultas se degradan | EXPLAIN (ANALYZE, BUFFERS) de consulta SELECT representativa; registrar duración, filas y plan | Revisar estadísticas e índices; no añadir índices sin evidencia. |
| Estadísticas | Después de cargas/cambios significativos/restauración | last_analyze/last_autoanalyze | ANALYZE tablas afectadas. |
| Filas muertas/autovacuum | Semanal si hay escrituras; antes del cierre | pg_stat_user_tables (estimaciones, no conteos exactos) | Conservar autovacuum; VACUUM (ANALYZE) normal si necesario, fuera de transacción. No usar VACUUM FULL rutinariamente. |
| Índices | Tras cambios y cuando se degrade rendimiento | pg_index, pg_stat_user_indexes | Revisar índices inválidos y plan; REINDEX solo por causa demostrada y ventana acordada. |
| Respaldo | Al cerrar una versión validada y antes de cambios significativos | dump, SHA256, lista de objetos; restauración de prueba con validaciones | Generar copia nueva y conservar versión anterior hasta verificar recuperación. |
| Seguridad | Antes de publicar y cuando cambien accesos | Puerto loopback, .env ignorado, SCRAM; revisar colaboradores y permisos de informes | No compartir admin; revocar accesos que ya no se necesiten; rotar credenciales comprometidas. |
| Fuente BI | Antes de entrega y tras cada publicación | Manifiesto CSV, conciliación, prueba de filtros y enlace como espectador | Revisar IDs de filtros, permisos del informe y tamaños; no habilitar acceso público a la BD. Probar el enlace en incógnito. No anexar archivos con filas superpuestas. |

## Comandos de operación

```powershell
docker compose ps
docker stats --no-stream bts-postgres
docker compose logs --tail 100 postgres
docker compose exec -T postgres df -h /var/lib/postgresql
```

Ejecutar `sql/mantenimiento/01_monitorear.sql` con la función Invoke-BtsSql del manual. Es de solo lectura y muestra tamaño, uso de índices, conexiones, estadísticas y parámetros. Comparar con mediciones originales, no asumir que las estimaciones de filas equivalen a COUNT(*).

Si se requiere diagnosticar una consulta, usar `EXPLAIN (ANALYZE, BUFFERS)` sobre un SELECT con filtros representativos. Ejecuta realmente la consulta; no utilizar sobre escrituras sin una evaluación específica. Conservar el plan y tiempos medidos. Si se requiere actualizar estadísticas: `ANALYZE public.fact_vuelo;`. En caso de mantenimiento por filas muertas, `VACUUM (ANALYZE) public.fact_vuelo;` fuera de una transacción. No se han ejecutado estas tareas adicionales ni se ha demostrado que sean necesarias para el estado actual.

## Recuperación

1. Registrar incidente, hora, versión del código, pasos, salida y efecto.
2. Ante error de carga, verificar conteos tras rollback; no recrear infraestructura ni truncar datos automáticamente.
3. Ante corrupción/pérdida, no escribir más sobre el volumen afectado. Restaurar el último dump íntegro en una base nueva; verificar SHA256, integridad, vista detallada y materializaciones. No sustituir la base original hasta que el equipo apruebe el cambio.
4. Entregar copia validada, documentar datos recuperados y actualizar la fuente BI si procede.

Propuesta de recuperación para datos históricos: conservar al menos la última copia validada y la versión anterior durante la entrega. El punto recuperable es la última versión de respaldo; el tiempo de recuperación debe medirse mediante una restauración real, no inferirse del tiempo de carga. Evitar credenciales y datos en GitHub; restringir Drive a colaboradores autorizados. No se utiliza `docker compose down -v` como operación habitual.

## Registro de incidencias

Campos: ID, fecha/hora, componente, descripción, severidad, evidencia, diagnóstico, acción aplicada, resultado y responsable. Incidencia ya observada: discrepancia de mayúsculas del identificador TAIL_NUM en COPY; se corrigió el cargador, se reejecutó la carga y las conciliaciones finalizaron correctamente. Registrar hash de la versión realmente ejecutada. La reversión del primer intento no fue aportada como evidencia independiente; la carga final sí está confirmada.

## Publicación de CSV agregados

No se programa actualización continua para datos históricos. Ante cambios aprobados en el detalle, refrescar las tres vistas materializadas en una transacción, validar y exportar una nueva versión sin sobrescribir la anterior. BI2 cambia las fuentes solo después de comprobar todos los filtros y KPIs. Conservar el manifiesto y SHA256 de cada versión. No usar BigQuery en la arquitectura seleccionada ni reactivar facturación para este flujo. La cancelación de un cargador no elimina automáticamente recursos cloud: el propietario revisa jobs, tablas y otros recursos antes de retirar los que sean exclusivos del intento abandonado.

## Resultados del diagnóstico final

Medición del 9 de diciembre de 2026 (hora de Guatemala; PostgreSQL registra UTC).

| Indicador | Resultado observado |
|---|---|
| Estado | healthy; puerto 127.0.0.1:5432 |
| CPU / memoria | 0.37% / 3.527 GiB de 12 GiB (29.39%) |
| Base de datos | 2,254 MB según pg_size_pretty; incremento aproximado de 274 MB (13.84%) |
| Materializaciones | 286,441,472 bytes (273.17 MiB) |
| Sistema de archivos virtual | 2% usado; 944G disponibles reportados por df |
| Índices | 18; 0 inválidos |
| Conexiones | 1 activa en la consulta de monitoreo |
| Autovacuum | on |
| Filas muertas estimadas | 0 en hecho, clima y materializaciones; 36 en tres dimensiones pequeñas |
| Restauración de materializaciones | 0 diferencias en las tres; código 0 |

No se justifica VACUUM FULL, REINDEX ni nuevos índices con la evidencia disponible. Las estadísticas son estimaciones; el hecho contiene 5,518,856 vuelos según conteo exacto validado, no los 5,518,970 estimados en el monitoreo. El índice ix_fact_aerolinea registra cero usos y los índices de destino, fecha y origen 74 cada uno; conservarlos, sin inferir su utilidad futura de una sola medición. La capacidad física del host y el rendimiento bajo concurrencia no se midieron en este diagnóstico.

## Incidencia resuelta: validación de la base restaurada

El SQL de validación enviado desde PowerShell sin ajuste de codificación produjo 478,602 diferencias en mv_bi_retrasos, con código 3. Se repitió la validación configurando OutputEncoding y PGCLIENTENCODING en UTF-8: las tres vistas obtuvieron cero diferencias y código 0. Se incorpora la misma configuración y el archivo 04_validar_vistas_bi.sql al restaurador para futuras ejecuciones. No se modificaron las tablas ni se reconstruyeron vistas.
