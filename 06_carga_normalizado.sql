-- =====================================================================
-- 06_carga_normalizado.sql
-- Etapa 3: carga de los datos de staging.vuelos al esquema normalizado.
-- Requiere haber ejecutado 02 (staging.vuelos) y 05 (esquema).
-- Si un atributo dependiente tuviera mas de un valor para un mismo
-- determinante, se toma el mas frecuente (mode()); 04_dependencias.sql
-- indica si eso ocurre.
-- =====================================================================
SET search_path = normalizado, public;

-- Observaciones de aeropuertos en ambos roles (origen y destino)
DROP TABLE IF EXISTS staging.obs_aeropuerto;
CREATE TABLE staging.obs_aeropuerto AS
SELECT originairportid AS id, origin AS codigo, originairportseqid AS seq,
       origincitymarketid AS mercado, origincityname AS ciudad, originstate AS estado,
       originstatefips AS fips, originstatename AS nombre_estado, originwac AS wac
FROM staging.vuelos
UNION ALL
SELECT destairportid, dest, destairportseqid, destcitymarketid, destcityname,
       deststate, deststatefips, deststatename, destwac
FROM staging.vuelos;

-- 1. estado
INSERT INTO estado (estado_abr, fips_estado, nombre_estado, wac)
SELECT estado,
       mode() WITHIN GROUP (ORDER BY fips),
       mode() WITHIN GROUP (ORDER BY nombre_estado),
       mode() WITHIN GROUP (ORDER BY wac)
FROM staging.obs_aeropuerto
WHERE estado IS NOT NULL
GROUP BY estado;

-- 2. aeropuerto (origen/destino)
INSERT INTO aeropuerto (aeropuerto_id, codigo_iata, aeropuerto_seq_id,
                        ciudad_mercado_id, nombre_ciudad, estado_abr)
SELECT id,
       mode() WITHIN GROUP (ORDER BY codigo),
       mode() WITHIN GROUP (ORDER BY seq),
       mode() WITHIN GROUP (ORDER BY mercado),
       mode() WITHIN GROUP (ORDER BY ciudad),
       mode() WITHIN GROUP (ORDER BY estado)
FROM staging.obs_aeropuerto
WHERE id IS NOT NULL
GROUP BY id;

-- 2b. aeropuertos que solo aparecen como aeropuerto de desvio (sin ciudad/estado)
INSERT INTO aeropuerto (aeropuerto_id, codigo_iata, aeropuerto_seq_id)
SELECT DISTINCT d.aid::numeric::integer, d.codigo, d.seq::numeric::integer
FROM staging.vuelos v
CROSS JOIN LATERAL (VALUES
    (v.div1airportid, v.div1airport, v.div1airportseqid),
    (v.div2airportid, v.div2airport, v.div2airportseqid),
    (v.div3airportid, v.div3airport, v.div3airportseqid),
    (v.div4airportid, v.div4airport, v.div4airportseqid),
    (v.div5airportid, v.div5airport, v.div5airportseqid)
) AS d(aid, codigo, seq)
WHERE d.aid IS NOT NULL AND d.codigo IS NOT NULL
ON CONFLICT DO NOTHING;

-- 3. aerolinea
INSERT INTO aerolinea (codigo_aerolinea, dot_id, codigo_iata)
SELECT reporting_airline,
       mode() WITHIN GROUP (ORDER BY dot_id_reporting_airline),
       mode() WITHIN GROUP (ORDER BY iata_code_reporting_airline)
FROM staging.vuelos
WHERE reporting_airline IS NOT NULL
GROUP BY reporting_airline;

-- 4. avion (matriculas de vuelos y de aterrizajes de desvio)
INSERT INTO avion (matricula)
SELECT tail_number FROM staging.vuelos WHERE tail_number IS NOT NULL
UNION
SELECT t FROM staging.vuelos v
CROSS JOIN LATERAL (VALUES (v.div1tailnum), (v.div2tailnum), (v.div3tailnum),
                           (v.div4tailnum), (v.div5tailnum)) AS d(t)
WHERE t IS NOT NULL;

-- 5. codigo_cancelacion (descripciones segun el diccionario de BTS)
INSERT INTO codigo_cancelacion (codigo, descripcion) VALUES
    ('A', 'Aerolinea (carrier)'),
    ('B', 'Clima (weather)'),
    ('C', 'Sistema Nacional de Aviacion (NAS)'),
    ('D', 'Seguridad (security)');
INSERT INTO codigo_cancelacion (codigo)
SELECT DISTINCT cancellationcode FROM staging.vuelos
WHERE cancellationcode IS NOT NULL
ON CONFLICT DO NOTHING;

-- 6. ruta
INSERT INTO ruta (origen_id, destino_id, distancia)
SELECT originairportid, destairportid,
       mode() WITHIN GROUP (ORDER BY distance)::integer
FROM staging.vuelos
WHERE originairportid IS NOT NULL AND destairportid IS NOT NULL AND distance IS NOT NULL
GROUP BY originairportid, destairportid;

-- 7. vuelo
INSERT INTO vuelo (vuelo_id, fecha_vuelo, codigo_aerolinea, numero_vuelo, matricula,
                   origen_id, destino_id, crs_dep_time, dep_time, dep_delay,
                   taxi_out, wheels_off, wheels_on, taxi_in, crs_arr_time, arr_time,
                   arr_delay, cancelado, codigo_cancelacion, desviado,
                   crs_elapsed_time, actual_elapsed_time, air_time,
                   carrier_delay, weather_delay, nas_delay, security_delay,
                   late_aircraft_delay, first_dep_time, total_add_g_time,
                   longest_add_g_time)
SELECT id_raw, flightdate, reporting_airline, flight_number_reporting_airline, tail_number,
       originairportid, destairportid, crsdeptime, deptime, depdelay::integer,
       taxiout::integer, wheelsoff, wheelson, taxiin::integer, crsarrtime, arrtime,
       arrdelay::integer, cancelled, cancellationcode, diverted,
       crselapsedtime::integer, actualelapsedtime::integer, airtime::integer,
       carrierdelay::integer, weatherdelay::integer, nasdelay::integer,
       securitydelay::integer, lateaircraftdelay::integer, firstdeptime,
       totaladdgtime::integer, longestaddgtime::integer
FROM staging.vuelos;

-- 8. desvio (resumen) solo para vuelos con informacion de desvio
INSERT INTO desvio (vuelo_id, aterrizajes, llego_a_destino, tiempo_total_minutos,
                    retraso_llegada, distancia)
SELECT id_raw, divairportlandings, divreacheddest::numeric::integer,
       divactualelapsedtime::integer, divarrdelay::integer, divdistance::integer
FROM staging.vuelos
WHERE diverted = 1 OR divairportlandings > 0 OR div1airportid IS NOT NULL;

-- 9. desvio_aterrizaje: se desdobla el grupo repetido Div1..Div5 (1FN)
INSERT INTO desvio_aterrizaje (vuelo_id, numero, aeropuerto_id, wheels_on,
                               total_g_time, longest_g_time, wheels_off, matricula)
SELECT v.id_raw, d.n, d.aid::numeric::integer, d.wheelson,
       d.total::numeric::integer, d.longest::numeric::integer, d.wheelsoff, d.tail
FROM staging.vuelos v
CROSS JOIN LATERAL (VALUES
    (1, v.div1airportid, v.div1wheelson, v.div1totalgtime, v.div1longestgtime, v.div1wheelsoff, v.div1tailnum),
    (2, v.div2airportid, v.div2wheelson, v.div2totalgtime, v.div2longestgtime, v.div2wheelsoff, v.div2tailnum),
    (3, v.div3airportid, v.div3wheelson, v.div3totalgtime, v.div3longestgtime, v.div3wheelsoff, v.div3tailnum),
    (4, v.div4airportid, v.div4wheelson, v.div4totalgtime, v.div4longestgtime, v.div4wheelsoff, v.div4tailnum),
    (5, v.div5airportid, v.div5wheelson, v.div5totalgtime, v.div5longestgtime, v.div5wheelsoff, v.div5tailnum)
) AS d(n, aid, wheelson, total, longest, wheelsoff, tail)
WHERE d.aid IS NOT NULL;

DROP TABLE staging.obs_aeropuerto;
ANALYZE;

SELECT 'estado' AS tabla, count(*) AS filas FROM estado
UNION ALL SELECT 'aeropuerto', count(*) FROM aeropuerto
UNION ALL SELECT 'aerolinea', count(*) FROM aerolinea
UNION ALL SELECT 'avion', count(*) FROM avion
UNION ALL SELECT 'codigo_cancelacion', count(*) FROM codigo_cancelacion
UNION ALL SELECT 'ruta', count(*) FROM ruta
UNION ALL SELECT 'vuelo', count(*) FROM vuelo
UNION ALL SELECT 'desvio', count(*) FROM desvio
UNION ALL SELECT 'desvio_aterrizaje', count(*) FROM desvio_aterrizaje;
