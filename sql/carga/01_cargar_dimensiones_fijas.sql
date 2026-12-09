-- Diseño y catálogos: Álvaro Socop (BI Analyst 1), v1.0.
-- Adaptación de ejecución: Data Engineer 2, actividad 14.3.
-- Ejecutar mediante el cargador; no ejecutar por separado.

INSERT INTO public.dim_cancelacion (cancelacion_key, codigo, descripcion) VALUES
  (0, 'N/A', 'No cancelado'),
  (1, 'A',   'Aerolínea'),
  (2, 'B',   'Clima'),
  (3, 'C',   'Sistema Nacional de Aviación (NAS)'),
  (4, 'D',   'Seguridad');

INSERT INTO public.dim_franja_horaria (franja_key, bloque, hora_inicio, periodo_dia)
SELECT 0, '0001-0559', 0, 'Madrugada'
UNION ALL
SELECT h - 5,
       lpad(h::text, 2, '0') || '00-' || lpad(h::text, 2, '0') || '59',
       h,
       CASE WHEN h < 12 THEN 'Mañana' WHEN h < 18 THEN 'Tarde' ELSE 'Noche' END
FROM generate_series(6, 23) AS h;

INSERT INTO public.dim_fecha (fecha_key, fecha, anio, trimestre, mes, nombre_mes, dia_mes, dia_semana, nombre_dia, es_fin_de_semana)
SELECT to_char(d, 'YYYYMMDD')::INTEGER,
       d::DATE,
       EXTRACT(YEAR    FROM d),
       EXTRACT(QUARTER FROM d),
       EXTRACT(MONTH   FROM d),
       (ARRAY['Enero','Febrero','Marzo','Abril','Mayo','Junio','Julio',
              'Agosto','Septiembre','Octubre','Noviembre','Diciembre'])[EXTRACT(MONTH FROM d)::INTEGER],
       EXTRACT(DAY     FROM d),
       EXTRACT(ISODOW  FROM d),
       (ARRAY['Lunes','Martes','Miércoles','Jueves','Viernes','Sábado','Domingo'])[EXTRACT(ISODOW FROM d)::INTEGER],
       EXTRACT(ISODOW  FROM d) IN (6, 7)
FROM generate_series('2009-01-01'::TIMESTAMP, '2019-12-31'::TIMESTAMP, INTERVAL '1 day') AS d;
