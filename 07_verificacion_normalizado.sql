-- =====================================================================
-- 07_verificacion_normalizado.sql
-- Etapa 3: comprobacion de que la descomposicion NO pierde informacion
-- (join sin perdida). Todos los resultados esperados son 0.
-- =====================================================================
SET search_path = normalizado, public;

-- (a) Mismo numero de vuelos
SELECT (SELECT count(*) FROM staging.vuelos) AS filas_staging,
       (SELECT count(*) FROM vuelo)          AS filas_vuelo,
       (SELECT count(*) FROM v_vuelo_completo) AS filas_vista;

-- (b) Reconstruccion de las columnas de vuelo: staging EXCEPT vista y viceversa
WITH original AS (
    SELECT id_raw, flightdate, year, quarter, month, dayofmonth, dayofweek,
           reporting_airline, dot_id_reporting_airline, iata_code_reporting_airline,
           tail_number, flight_number_reporting_airline,
           originairportid, originairportseqid, origincitymarketid, origin,
           origincityname, originstate, originstatefips, originstatename, originwac,
           destairportid, destairportseqid, destcitymarketid, dest,
           destcityname, deststate, deststatefips, deststatename, destwac,
           crsdeptime, deptime, depdelay::integer, depdelayminutes::integer, depdel15,
           departuredelaygroups, deptimeblk, taxiout::integer, wheelsoff, wheelson,
           taxiin::integer, crsarrtime, arrtime, arrdelay::integer,
           arrdelayminutes::integer, arrdel15, arrivaldelaygroups, arrtimeblk,
           cancelled, cancellationcode, diverted, crselapsedtime::integer,
           actualelapsedtime::integer, airtime::integer, flights, distance::integer,
           distancegroup, carrierdelay::integer, weatherdelay::integer,
           nasdelay::integer, securitydelay::integer, lateaircraftdelay::integer,
           firstdeptime, totaladdgtime::integer, longestaddgtime::integer
    FROM staging.vuelos
),
reconstruida AS (
    SELECT id_raw, flightdate, year, quarter, month, dayofmonth, dayofweek,
           reporting_airline, dot_id_reporting_airline, iata_code_reporting_airline,
           tail_number, flight_number_reporting_airline,
           originairportid, originairportseqid, origincitymarketid, origin,
           origincityname, originstate, originstatefips, originstatename, originwac,
           destairportid, destairportseqid, destcitymarketid, dest,
           destcityname, deststate, deststatefips, deststatename, destwac,
           crsdeptime, deptime, depdelay, depdelayminutes, depdel15,
           departuredelaygroups, deptimeblk, taxiout, wheelsoff, wheelson,
           taxiin, crsarrtime, arrtime, arrdelay,
           arrdelayminutes, arrdel15, arrivaldelaygroups, arrtimeblk,
           cancelled, cancellationcode, diverted, crselapsedtime,
           actualelapsedtime, airtime, flights, distance,
           distancegroup, carrierdelay, weatherdelay,
           nasdelay, securitydelay, lateaircraftdelay,
           firstdeptime, totaladdgtime, longestaddgtime
    FROM v_vuelo_completo
)
SELECT (SELECT count(*) FROM (SELECT * FROM original EXCEPT SELECT * FROM reconstruida) a)
           AS filas_perdidas_o_alteradas,
       (SELECT count(*) FROM (SELECT * FROM reconstruida EXCEPT SELECT * FROM original) b)
           AS filas_espurias;

-- (c) Grupos de desvio: staging (Div1..Div5) vs tabla desvio_aterrizaje
WITH original AS (
    SELECT v.id_raw AS vuelo_id, d.n AS numero, d.aid::numeric::integer AS aeropuerto_id,
           d.wheelson, d.total::numeric::integer AS tg, d.longest::numeric::integer AS lg,
           d.wheelsoff, d.tail
    FROM staging.vuelos v
    CROSS JOIN LATERAL (VALUES
        (1, v.div1airportid, v.div1wheelson, v.div1totalgtime, v.div1longestgtime, v.div1wheelsoff, v.div1tailnum),
        (2, v.div2airportid, v.div2wheelson, v.div2totalgtime, v.div2longestgtime, v.div2wheelsoff, v.div2tailnum),
        (3, v.div3airportid, v.div3wheelson, v.div3totalgtime, v.div3longestgtime, v.div3wheelsoff, v.div3tailnum),
        (4, v.div4airportid, v.div4wheelson, v.div4totalgtime, v.div4longestgtime, v.div4wheelsoff, v.div4tailnum),
        (5, v.div5airportid, v.div5wheelson, v.div5totalgtime, v.div5longestgtime, v.div5wheelsoff, v.div5tailnum)
    ) AS d(n, aid, wheelson, total, longest, wheelsoff, tail)
    WHERE d.aid IS NOT NULL
)
SELECT (SELECT count(*) FROM (SELECT * FROM original
        EXCEPT SELECT vuelo_id, numero, aeropuerto_id, wheels_on, total_g_time,
                      longest_g_time, wheels_off, matricula FROM desvio_aterrizaje) a)
           AS aterrizajes_perdidos,
       (SELECT count(*) FROM (SELECT vuelo_id, numero, aeropuerto_id, wheels_on,
                      total_g_time, longest_g_time, wheels_off, matricula
               FROM desvio_aterrizaje EXCEPT SELECT * FROM original) b)
           AS aterrizajes_espurios;

-- (d) Los vuelos desviados tienen su resumen
SELECT count(*) AS desviados_sin_resumen
FROM vuelo v LEFT JOIN desvio d USING (vuelo_id)
WHERE v.desviado = 1 AND d.vuelo_id IS NULL;
