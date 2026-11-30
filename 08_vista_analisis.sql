-- =====================================================================
-- 08_vista_analisis.sql
-- Etapa 4: vista con atributos ENRIQUECIDOS para el analisis.
-- Se construye sobre el esquema normalizado (vuelo + aeropuerto + ruta ...).
--
-- Atributos calculados a partir de los naturales:
--   nombre_dia, fin_de_semana     <- fecha_vuelo
--   hora_salida_prog, franja      <- crs_dep_time
--   categoria_retraso             <- arr_delay
--   velocidad_mph                 <- distancia y air_time
--   retrasado_salida/llegada      <- indicadores de 15 minutos o mas
-- =====================================================================
SET search_path = normalizado, public;

CREATE OR REPLACE VIEW v_vuelo_analisis AS
SELECT
    v.vuelo_id,
    v.fecha_vuelo,
    extract(isodow FROM v.fecha_vuelo)::int AS dia_semana,           -- 1 = lunes
    (ARRAY['Lunes','Martes','Miercoles','Jueves','Viernes','Sabado','Domingo'])
        [extract(isodow FROM v.fecha_vuelo)::int] AS nombre_dia,
    extract(isodow FROM v.fecha_vuelo) >= 6 AS fin_de_semana,
    v.codigo_aerolinea,
    v.matricula,
    v.numero_vuelo,
    v.origen_id,
    ao.codigo_iata   AS origen,
    ao.nombre_ciudad AS ciudad_origen,
    ao.estado_abr    AS estado_origen,
    v.destino_id,
    ad.codigo_iata   AS destino,
    r.distancia,
    v.crs_dep_time,
    (left(lpad(v.crs_dep_time, 4, '0'), 2)::int % 24) AS hora_salida_prog,
    CASE
        WHEN left(lpad(v.crs_dep_time, 4, '0'), 2)::int % 24 < 6  THEN '1 Madrugada (0-5)'
        WHEN left(lpad(v.crs_dep_time, 4, '0'), 2)::int % 24 < 12 THEN '2 Manana (6-11)'
        WHEN left(lpad(v.crs_dep_time, 4, '0'), 2)::int % 24 < 18 THEN '3 Tarde (12-17)'
        ELSE '4 Noche (18-23)'
    END AS franja,
    v.dep_delay,
    v.arr_delay,
    v.taxi_out,
    v.air_time,
    v.cancelado,
    v.desviado,
    v.codigo_cancelacion,
    v.carrier_delay, v.weather_delay, v.nas_delay, v.security_delay, v.late_aircraft_delay,
    (v.dep_delay >= 15) AS retrasado_salida,
    (v.arr_delay >= 15) AS retrasado_llegada,
    CASE
        WHEN v.arr_delay IS NULL  THEN 'Sin dato (cancelado/desviado)'
        WHEN v.arr_delay < 15     THEN '1 A tiempo (<15)'
        WHEN v.arr_delay < 45     THEN '2 Leve (15-44)'
        WHEN v.arr_delay < 120    THEN '3 Moderado (45-119)'
        ELSE                           '4 Severo (120+)'
    END AS categoria_retraso,
    round(r.distancia / nullif(v.air_time, 0) * 60.0, 0) AS velocidad_mph
FROM vuelo v
JOIN ruta       r  ON r.origen_id = v.origen_id AND r.destino_id = v.destino_id
JOIN aeropuerto ao ON ao.aeropuerto_id = v.origen_id
JOIN aeropuerto ad ON ad.aeropuerto_id = v.destino_id;
