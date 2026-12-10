FROM postgres:18.7-trixie

LABEL org.opencontainers.image.source="https://github.com/aja21791/analisis-vuelos-bts" \
      org.opencontainers.image.description="BTS 2016 - PostgreSQL con inicializacion automatica"

RUN mkdir -p /opt/bts

COPY --chmod=0444 vuelos_bts_2016.dump /opt/bts/vuelos_bts_2016.dump

COPY --chmod=0555 10-restaurar-bts.sh /docker-entrypoint-initdb.d/10-restaurar-bts.sh

RUN chmod 0755 /opt /opt/bts \
    && chmod 0444 /opt/bts/vuelos_bts_2016.dump \
    && gosu postgres test -r /opt/bts/vuelos_bts_2016.dump