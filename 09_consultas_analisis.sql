-- =====================================================================
-- 09_consultas_analisis.sql
-- Etapa 4: consultas avanzadas sobre el esquema normalizado.
-- Requiere 08_vista_analisis.sql. Cada consulta responde una pregunta
-- del proyecto y usa filtros, agrupamiento, agregaciones y funciones de
-- ventana (RANK, ROW_NUMBER, NTILE, LAG, AVG/SUM OVER).
--
-- Definiciones:
--   "retrasado" = llegada con 15 min o mas de retraso (criterio de BTS).
--   Las tasas de retraso se calculan sobre vuelos con dato de llegada
--   (no cancelados ni desviados), para no distorsionar los promedios.
-- =====================================================================
SET search_path = normalizado, public;

-- ---------------------------------------------------------------------
-- Q1. Panorama general del mes
-- ---------------------------------------------------------------------
SELECT count(*)                                              AS vuelos,
       round(100.0 * avg(cancelado), 2)                      AS pct_cancelados,
       round(100.0 * avg(desviado), 2)                       AS pct_desviados,
       round(100.0 * count(*) FILTER (WHERE retrasado_salida)
             / nullif(count(dep_delay), 0), 2)               AS pct_retraso_salida,
       round(100.0 * count(*) FILTER (WHERE retrasado_llegada)
             / nullif(count(arr_delay), 0), 2)               AS pct_retraso_llegada,
       round(avg(arr_delay), 1)                              AS retraso_llegada_promedio_min,
       round((percentile_cont(0.5) WITHIN GROUP (ORDER BY arr_delay))::numeric, 1)
                                                             AS retraso_llegada_mediana_min
FROM v_vuelo_analisis;

-- ---------------------------------------------------------------------
-- Q2. Ranking de aerolineas por puntualidad (RANK, ventana sobre agregados)
--     Solo aerolineas con al menos 1000 vuelos.
-- ---------------------------------------------------------------------
SELECT RANK() OVER (ORDER BY pct_retraso_llegada)  AS puesto_puntualidad,
       codigo_aerolinea, vuelos, pct_retraso_llegada, pct_cancelados,
       round(pct_retraso_llegada - avg(pct_retraso_llegada) OVER (), 2) AS dif_vs_promedio_aerolineas
FROM (
    SELECT codigo_aerolinea,
           count(*) AS vuelos,
           round(100.0 * count(*) FILTER (WHERE retrasado_llegada)
                 / nullif(count(arr_delay), 0), 2) AS pct_retraso_llegada,
           round(100.0 * avg(cancelado), 2)         AS pct_cancelados
    FROM v_vuelo_analisis
    GROUP BY codigo_aerolinea
    HAVING count(*) >= 1000
) t
ORDER BY puesto_puntualidad;

-- ---------------------------------------------------------------------
-- Q3. Aeropuertos de origen con mas retraso en la salida (RANK)
--     Solo aeropuertos con al menos 2000 salidas.
-- ---------------------------------------------------------------------
SELECT RANK() OVER (ORDER BY pct_retraso_salida DESC) AS puesto,
       origen, ciudad_origen, estado_origen, salidas, pct_retraso_salida,
       retraso_salida_promedio_min
FROM (
    SELECT origen, ciudad_origen, estado_origen,
           count(*) AS salidas,
           round(100.0 * count(*) FILTER (WHERE retrasado_salida)
                 / nullif(count(dep_delay), 0), 2) AS pct_retraso_salida,
           round(avg(dep_delay), 1) AS retraso_salida_promedio_min
    FROM v_vuelo_analisis
    GROUP BY origen, ciudad_origen, estado_origen
    HAVING count(*) >= 2000
) t
ORDER BY puesto
LIMIT 15;

-- ---------------------------------------------------------------------
-- Q4. Los 3 aeropuertos mas retrasados de cada aerolinea (ROW_NUMBER)
--     Aeropuerto-aerolinea con al menos 300 salidas.
-- ---------------------------------------------------------------------
SELECT codigo_aerolinea, posicion, origen, salidas, pct_retraso_salida
FROM (
    SELECT codigo_aerolinea, origen, count(*) AS salidas,
           round(100.0 * count(*) FILTER (WHERE retrasado_salida)
                 / nullif(count(dep_delay), 0), 2) AS pct_retraso_salida,
           ROW_NUMBER() OVER (PARTITION BY codigo_aerolinea
                              ORDER BY 100.0 * count(*) FILTER (WHERE retrasado_salida)
                                       / nullif(count(dep_delay), 0) DESC) AS posicion
    FROM v_vuelo_analisis
    GROUP BY codigo_aerolinea, origen
    HAVING count(*) >= 300
) t
WHERE posicion <= 3
ORDER BY codigo_aerolinea, posicion;

-- ---------------------------------------------------------------------
-- Q5. Dia de la semana y franja horaria: ¿cuando se retrasa mas?
--     (atributos enriquecidos: nombre_dia, franja)
-- ---------------------------------------------------------------------
SELECT franja, nombre_dia, dia_semana,
       count(*) AS vuelos,
       round(100.0 * count(*) FILTER (WHERE retrasado_llegada)
             / nullif(count(arr_delay), 0), 2) AS pct_retraso_llegada,
       round(avg(dep_delay), 1) AS retraso_salida_promedio_min
FROM v_vuelo_analisis
GROUP BY franja, nombre_dia, dia_semana
ORDER BY franja, dia_semana;

-- Resumen por hora de salida programada, con retraso acumulado del dia (ventana)
SELECT hora_salida_prog, vuelos, pct_retraso_llegada,
       round(avg(pct_retraso_llegada) OVER (ORDER BY hora_salida_prog
             ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING), 2) AS suavizado_3_horas
FROM (
    SELECT hora_salida_prog, count(*) AS vuelos,
           round(100.0 * count(*) FILTER (WHERE retrasado_llegada)
                 / nullif(count(arr_delay), 0), 2) AS pct_retraso_llegada
    FROM v_vuelo_analisis
    GROUP BY hora_salida_prog
) t
ORDER BY hora_salida_prog;

-- ---------------------------------------------------------------------
-- Q6. Causas del retraso: minutos y participacion (SUM OVER para el total)
-- ---------------------------------------------------------------------
WITH causas AS (
    SELECT 'Aerolinea'             AS causa, sum(carrier_delay)       AS minutos FROM v_vuelo_analisis
    UNION ALL SELECT 'Clima',                 sum(weather_delay)      FROM v_vuelo_analisis
    UNION ALL SELECT 'Sistema nacional (NAS)', sum(nas_delay)         FROM v_vuelo_analisis
    UNION ALL SELECT 'Seguridad',             sum(security_delay)     FROM v_vuelo_analisis
    UNION ALL SELECT 'Avion anterior',        sum(late_aircraft_delay) FROM v_vuelo_analisis
)
SELECT causa, minutos,
       round(100.0 * minutos / sum(minutos) OVER (), 2) AS pct_del_total,
       RANK() OVER (ORDER BY minutos DESC)              AS puesto
FROM causas
ORDER BY puesto;

-- Causa dominante por aerolinea
SELECT codigo_aerolinea, causa, minutos, pct_de_la_aerolinea
FROM (
    SELECT codigo_aerolinea, causa, minutos,
           round(100.0 * minutos / sum(minutos) OVER (PARTITION BY codigo_aerolinea), 2) AS pct_de_la_aerolinea,
           ROW_NUMBER() OVER (PARTITION BY codigo_aerolinea ORDER BY minutos DESC) AS rn
    FROM (
        SELECT codigo_aerolinea, c.causa, sum(c.minutos) AS minutos
        FROM v_vuelo_analisis v
        CROSS JOIN LATERAL (VALUES ('Aerolinea', v.carrier_delay), ('Clima', v.weather_delay),
                                   ('Sistema nacional (NAS)', v.nas_delay),
                                   ('Seguridad', v.security_delay),
                                   ('Avion anterior', v.late_aircraft_delay)) c(causa, minutos)
        GROUP BY codigo_aerolinea, c.causa
    ) s
) t
WHERE rn = 1
ORDER BY codigo_aerolinea;

-- ---------------------------------------------------------------------
-- Q7. Cancelaciones por causa (join con el catalogo) y su peso
-- ---------------------------------------------------------------------
SELECT cc.codigo, cc.descripcion, count(*) AS vuelos_cancelados,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2) AS pct_de_cancelaciones
FROM vuelo v
JOIN codigo_cancelacion cc ON cc.codigo = v.codigo_cancelacion
WHERE v.cancelado = 1
GROUP BY cc.codigo, cc.descripcion
ORDER BY vuelos_cancelados DESC;

-- ---------------------------------------------------------------------
-- Q8. Evolucion diaria con media movil de 7 dias y cambio vs dia anterior
--     (AVG OVER ventana de filas, LAG)
-- ---------------------------------------------------------------------
WITH diario AS (
    SELECT fecha_vuelo,
           count(*) AS vuelos,
           round(100.0 * count(*) FILTER (WHERE retrasado_llegada)
                 / nullif(count(arr_delay), 0), 2) AS pct_retraso,
           round(100.0 * avg(cancelado), 2) AS pct_cancelados
    FROM v_vuelo_analisis
    GROUP BY fecha_vuelo
)
SELECT fecha_vuelo, vuelos, pct_retraso,
       round(avg(pct_retraso) OVER (ORDER BY fecha_vuelo
             ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 2) AS media_movil_7d,
       round(pct_retraso - lag(pct_retraso) OVER (ORDER BY fecha_vuelo), 2) AS cambio_vs_dia_anterior,
       pct_cancelados
FROM diario
ORDER BY fecha_vuelo;

-- ---------------------------------------------------------------------
-- Q9. ¿Los aeropuertos grandes retrasan mas? Cuartiles por volumen (NTILE)
-- ---------------------------------------------------------------------
WITH aeropuertos AS (
    SELECT origen, count(*) AS salidas,
           100.0 * count(*) FILTER (WHERE retrasado_salida)
                 / nullif(count(dep_delay), 0) AS pct_retraso_salida,
           avg(taxi_out) AS taxi_out_prom
    FROM v_vuelo_analisis
    GROUP BY origen
), cuartiles AS (
    SELECT *, NTILE(4) OVER (ORDER BY salidas) AS cuartil_volumen
    FROM aeropuertos
)
SELECT cuartil_volumen,
       CASE cuartil_volumen WHEN 1 THEN 'Menor volumen' WHEN 4 THEN 'Mayor volumen' ELSE 'Intermedio' END AS grupo,
       count(*) AS aeropuertos,
       sum(salidas) AS salidas,
       round(avg(pct_retraso_salida)::numeric, 2) AS pct_retraso_salida_prom,
       round(avg(taxi_out_prom)::numeric, 1)      AS taxi_out_prom_min
FROM cuartiles
GROUP BY cuartil_volumen
ORDER BY cuartil_volumen;

-- ---------------------------------------------------------------------
-- Q10. Rutas mas retrasadas (con al menos 300 vuelos) y velocidad promedio
-- ---------------------------------------------------------------------
SELECT RANK() OVER (ORDER BY pct_retraso_llegada DESC) AS puesto,
       origen || ' -> ' || destino AS ruta, distancia, vuelos,
       pct_retraso_llegada, retraso_llegada_promedio_min, velocidad_promedio_mph
FROM (
    SELECT origen, destino, distancia, count(*) AS vuelos,
           round(100.0 * count(*) FILTER (WHERE retrasado_llegada)
                 / nullif(count(arr_delay), 0), 2) AS pct_retraso_llegada,
           round(avg(arr_delay), 1) AS retraso_llegada_promedio_min,
           round(avg(velocidad_mph), 0) AS velocidad_promedio_mph
    FROM v_vuelo_analisis
    GROUP BY origen, destino, distancia
    HAVING count(*) >= 300
) t
ORDER BY puesto
LIMIT 15;

-- ---------------------------------------------------------------------
-- Q11. Propagacion del retraso: el mismo avion en el mismo dia (LAG)
--      Se compara el retraso de llegada del vuelo anterior con el retraso de
--      salida del siguiente (solo si el siguiente sale del aeropuerto donde
--      aterrizo el anterior).
-- ---------------------------------------------------------------------
WITH secuencia AS (
    SELECT matricula, fecha_vuelo, origen_id, dep_delay,
           lag(arr_delay)  OVER w AS arr_delay_previo,
           lag(destino_id) OVER w AS destino_previo
    FROM v_vuelo_analisis
    WHERE matricula IS NOT NULL AND cancelado = 0 AND desviado = 0
    WINDOW w AS (PARTITION BY matricula, fecha_vuelo ORDER BY lpad(crs_dep_time, 4, '0'))
)
SELECT CASE
           WHEN arr_delay_previo < 0   THEN '1 Llego antes de lo programado'
           WHEN arr_delay_previo < 15  THEN '2 Llego a tiempo (0-14)'
           WHEN arr_delay_previo < 60  THEN '3 Retraso 15-59 min'
           ELSE                             '4 Retraso 60+ min'
       END AS llegada_del_vuelo_anterior,
       count(*) AS vuelos_siguientes,
       round(avg(dep_delay), 1) AS retraso_salida_promedio_min,
       round(100.0 * count(*) FILTER (WHERE dep_delay >= 15) / nullif(count(dep_delay), 0), 2)
           AS pct_retraso_salida
FROM secuencia
WHERE arr_delay_previo IS NOT NULL AND destino_previo = origen_id
GROUP BY 1
ORDER BY 1;

-- ---------------------------------------------------------------------
-- Q12. Estados de origen con mayor tasa de cancelacion (RANK) y diferencia
--      contra la tasa nacional (SUM OVER)
-- ---------------------------------------------------------------------
SELECT RANK() OVER (ORDER BY pct_cancelados DESC) AS puesto,
       estado_origen, vuelos, cancelados, pct_cancelados,
       round(pct_cancelados - 100.0 * sum(cancelados) OVER () / sum(vuelos) OVER (), 2) AS dif_vs_nacional
FROM (
    SELECT estado_origen, count(*) AS vuelos, sum(cancelado) AS cancelados,
           round(100.0 * avg(cancelado), 2) AS pct_cancelados
    FROM v_vuelo_analisis
    GROUP BY estado_origen
    HAVING count(*) >= 1000
) t
ORDER BY puesto
LIMIT 15;
