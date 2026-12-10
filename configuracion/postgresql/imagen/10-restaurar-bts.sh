#!/bin/sh
set -eu
[ "$POSTGRES_DB" = vuelos_bts ] || { echo 'POSTGRES_DB debe ser vuelos_bts' >&2; exit 1; }
export PGPASSWORD="$POSTGRES_PASSWORD" PGCLIENTENCODING=UTF8
# El servidor temporal de la imagen oficial escucha por socket Unix.
pg_restore -w -h /var/run/postgresql -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
  --no-owner --no-privileges --exit-on-error --single-transaction \
  /opt/bts/vuelos_bts_2016.dump
psql -X -w -h /var/run/postgresql -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
  -v ON_ERROR_STOP=1 -c 'ANALYZE;'
echo 'BTS 2016: inicializacion completada.'
