# Cierre técnico DE2 — BTS 2016

Arquitectura definitiva: PostgreSQL local → vista detallada → tres vistas materializadas → CSV → Looker Studio. Conservar toda la infraestructura, scripts de carga, SQL y fuentes ya validados. BigQuery no forma parte de la solución.

Este paquete sustituye exclusivamente documentación y el restaurador; añade un resumen de evidencia y un verificador de entregables. No recrear tablas, materializaciones ni la base restaurada existente. No repetir la exportación v1 ni sobrescribir respaldo.

## Cierre

1. Extraer el paquete en la raíz del repositorio.
2. Ejecutar `& .\scripts\verificar_entregables.ps1` desde PowerShell. Verifica el respaldo y SHA256, manifiesto y SHA256 de cada CSV contra los resultados observados; no carga datos ni altera PostgreSQL.
3. Entregar a BI2 los tres CSV, manifest.json y bi/fuentes/README.md mediante Drive; respaldos y hash mediante almacenamiento compartido del equipo.
4. Revisar `git status --short`, `git diff --stat`, `git branch --show-current` y `git log -5 --oneline`. Revisar cambios antes de preparar commit; no subir datasets, dumps, credenciales o logs sensibles. Publicar PR a main y registrar commit y enlace reales después de confirmarlos.
5. Confirmar aceptación BI (importación, indicadores, filtros y enlace público en incógnito) y revisión de recursos abandonados de BigQuery.

La implementación local se verificó en 2016; el objetivo global era 2009–2019. Abril de 2016 tiene cobertura incompleta. Consultar `documentacion/evidencias/resumen_validacion_de2_2016.md` para resultados y pendientes. No se afirma que la publicación GitHub o la aceptación BI estén completas.
