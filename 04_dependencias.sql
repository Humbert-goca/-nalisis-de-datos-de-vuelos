-- ---------------------------------------------------------------------
-- 04_dependencias.sql
-- Etapa 3: verificacion EMPIRICA de las dependencias funcionales (DF) y
-- multivaluadas (DMV) que se usan para normalizar.
--
-- Entrada: staging.vuelos (resultado de 02_limpieza_staging.sql)
-- Salida : tablas de resultados. Una DF "X -> Y" se cumple en los datos
--          cuando el numero de violaciones es 0.
--
-- violaciones = numero de valores del determinante X que tienen mas de un
--               valor distinto de Y.
-- ---------------------------------------------------------------------

-- Funcion auxiliar: cuenta los valores de X con mas de un valor de Y
CREATE OR REPLACE FUNCTION staging.violaciones_fd(det text, dep text)
RETURNS bigint LANGUAGE plpgsql AS $f$
DECLARE n bigint;
BEGIN
    EXECUTE format(
        'SELECT count(*) FROM (SELECT 1 FROM staging.vuelos '
        'GROUP BY %s HAVING count(DISTINCT (%s)) > 1) t', det, dep)
    INTO n;
    RETURN n;
END $f$;

-- ---------------------------------------------------------------------
-- 1. DF entre atributos del mismo rol (aerolinea, origen, destino)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS staging.resultado_df;
CREATE TABLE staging.resultado_df (
    grupo text, determinante text, dependiente text, violaciones bigint
);

INSERT INTO staging.resultado_df (grupo, determinante, dependiente)
VALUES
 -- aerolinea
 ('aerolinea', 'reporting_airline', 'dot_id_reporting_airline'),
 ('aerolinea', 'reporting_airline', 'iata_code_reporting_airline'),
 ('aerolinea', 'dot_id_reporting_airline', 'reporting_airline'),
 -- aeropuerto de origen
 ('aeropuerto', 'originairportid', 'origin'),
 ('aeropuerto', 'origin', 'originairportid'),
 ('aeropuerto', 'originairportid', 'originairportseqid'),
 ('aeropuerto', 'originairportid', 'origincitymarketid'),
 ('aeropuerto', 'originairportid', 'origincityname'),
 ('aeropuerto', 'originairportid', 'originstate'),
 -- aeropuerto de destino
 ('aeropuerto', 'destairportid', 'dest'),
 ('aeropuerto', 'dest', 'destairportid'),
 ('aeropuerto', 'destairportid', 'destairportseqid'),
 ('aeropuerto', 'destairportid', 'destcitymarketid'),
 ('aeropuerto', 'destairportid', 'destcityname'),
 ('aeropuerto', 'destairportid', 'deststate'),
 -- estado (transitivas: aeropuerto -> estado -> fips/nombre/wac)
 ('estado', 'originstate', 'originstatefips'),
 ('estado', 'originstate', 'originstatename'),
 ('estado', 'originstate', 'originwac'),
 ('estado', 'originstatefips', 'originstate'),
 ('estado', 'deststate', 'deststatefips'),
 ('estado', 'deststate', 'deststatename'),
 ('estado', 'deststate', 'destwac'),
 -- ruta (origen, destino)
 ('ruta', 'originairportid, destairportid', 'distance'),
 ('ruta', 'distance', 'distancegroup'),
 -- horarios
 ('bloque', 'crsdeptime', 'deptimeblk'),
 ('bloque', 'crsarrtime', 'arrtimeblk');

UPDATE staging.resultado_df
SET violaciones = staging.violaciones_fd(determinante, dependiente);

SELECT grupo, determinante || '  ->  ' || dependiente AS dependencia, violaciones,
       CASE WHEN violaciones = 0 THEN 'SE CUMPLE' ELSE 'REVISAR' END AS estado
FROM staging.resultado_df
ORDER BY grupo, determinante, dependiente;

-- ---------------------------------------------------------------------
-- 2. Consistencia entre roles: un aeropuerto observado como origen y como
--    destino debe tener los mismos atributos (misma entidad AEROPUERTO).
-- ---------------------------------------------------------------------
WITH obs AS (
    SELECT originairportid AS id, origin AS codigo, originairportseqid AS seq,
           origincitymarketid AS mercado, origincityname AS ciudad, originstate AS estado
    FROM staging.vuelos
    UNION ALL
    SELECT destairportid, dest, destairportseqid, destcitymarketid, destcityname, deststate
    FROM staging.vuelos
)
SELECT count(*) FILTER (WHERE n_codigo  > 1) AS ids_con_varios_codigos,
       count(*) FILTER (WHERE n_seq     > 1) AS ids_con_varios_seq,
       count(*) FILTER (WHERE n_mercado > 1) AS ids_con_varios_mercados,
       count(*) FILTER (WHERE n_ciudad  > 1) AS ids_con_varios_nombres_ciudad,
       count(*) FILTER (WHERE n_estado  > 1) AS ids_con_varios_estados,
       count(*)                              AS aeropuertos_distintos
FROM (
    SELECT id, count(DISTINCT codigo) n_codigo, count(DISTINCT seq) n_seq,
           count(DISTINCT mercado) n_mercado, count(DISTINCT ciudad) n_ciudad,
           count(DISTINCT estado) n_estado
    FROM obs GROUP BY id
) t;

-- ---------------------------------------------------------------------
-- 3. Columnas derivables (DF transitivas / calculables): se verifica que la
--    formula reproduce el valor almacenado. 0 filas distintas = se pueden
--    eliminar de las tablas y recalcular en la vista.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION staging.bloque_horario(hhmm text)
RETURNS text LANGUAGE sql IMMUTABLE AS $f$
    SELECT CASE
        WHEN hhmm IS NULL THEN NULL
        WHEN left(lpad(hhmm, 4, '0'), 2)::int < 6
          OR left(lpad(hhmm, 4, '0'), 2)::int = 24 THEN '0001-0559'  -- 2400 = medianoche
        ELSE left(lpad(hhmm, 4, '0'), 2) || '00-' || left(lpad(hhmm, 4, '0'), 2) || '59'
    END
$f$;

SELECT 'year/quarter/month/dayofmonth/dayofweek desde flightdate' AS derivacion,
       count(*) AS filas_que_no_coinciden
FROM staging.vuelos
WHERE year       IS DISTINCT FROM extract(year FROM flightdate)::int
   OR quarter    IS DISTINCT FROM extract(quarter FROM flightdate)::int
   OR month      IS DISTINCT FROM extract(month FROM flightdate)::int
   OR dayofmonth IS DISTINCT FROM extract(day FROM flightdate)::int
   OR dayofweek  IS DISTINCT FROM extract(isodow FROM flightdate)::int
UNION ALL
SELECT 'depdelayminutes = max(depdelay, 0)', count(*) FROM staging.vuelos
WHERE depdelayminutes IS DISTINCT FROM CASE WHEN depdelay IS NULL THEN NULL ELSE greatest(depdelay, 0) END
UNION ALL
SELECT 'depdel15 = (depdelay >= 15)', count(*) FROM staging.vuelos
WHERE depdel15 IS DISTINCT FROM (depdelay >= 15)::int
UNION ALL
SELECT 'arrdelayminutes = max(arrdelay, 0)', count(*) FROM staging.vuelos
WHERE arrdelayminutes IS DISTINCT FROM CASE WHEN arrdelay IS NULL THEN NULL ELSE greatest(arrdelay, 0) END
UNION ALL
SELECT 'arrdel15 = (arrdelay >= 15)', count(*) FROM staging.vuelos
WHERE arrdel15 IS DISTINCT FROM (arrdelay >= 15)::int
UNION ALL
SELECT 'deptimeblk desde crsdeptime', count(*) FROM staging.vuelos
WHERE deptimeblk IS DISTINCT FROM staging.bloque_horario(crsdeptime)
UNION ALL
SELECT 'arrtimeblk desde crsarrtime', count(*) FROM staging.vuelos
WHERE arrtimeblk IS DISTINCT FROM staging.bloque_horario(crsarrtime)
UNION ALL
SELECT 'departuredelaygroups desde depdelay (grupos de 15 min, de -2 a 12)', count(*) FROM staging.vuelos
WHERE departuredelaygroups IS DISTINCT FROM CASE WHEN depdelay IS NULL THEN NULL ELSE least(12, greatest(-2, floor(depdelay / 15.0)))::int END
UNION ALL
SELECT 'arrivaldelaygroups desde arrdelay (grupos de 15 min, de -2 a 12)', count(*) FROM staging.vuelos
WHERE arrivaldelaygroups IS DISTINCT FROM CASE WHEN arrdelay IS NULL THEN NULL ELSE least(12, greatest(-2, floor(arrdelay / 15.0)))::int END
UNION ALL
SELECT 'distancegroup = min(11, floor(distance / 250) + 1)', count(*) FROM staging.vuelos
WHERE distancegroup IS DISTINCT FROM least(11, floor(distance / 250.0) + 1)::int
UNION ALL
SELECT 'cancellationcode no nulo solo si cancelled = 1', count(*) FROM staging.vuelos
WHERE (cancellationcode IS NOT NULL) IS DISTINCT FROM (cancelled = 1)
UNION ALL
SELECT 'flights = 1 (constante)', count(*) FROM staging.vuelos
WHERE flights IS DISTINCT FROM 1
UNION ALL
SELECT 'columnas de minutos con decimales (se guardaran como entero)', count(*)
FROM staging.vuelos
WHERE depdelay <> trunc(depdelay) OR arrdelay <> trunc(arrdelay)
   OR taxiout <> trunc(taxiout) OR taxiin <> trunc(taxiin)
   OR airtime <> trunc(airtime) OR distance <> trunc(distance)
   OR crselapsedtime <> trunc(crselapsedtime) OR actualelapsedtime <> trunc(actualelapsedtime);

-- ---------------------------------------------------------------------
-- 4. Clave natural del vuelo (candidata a clave de VUELO)
-- ---------------------------------------------------------------------
SELECT count(*) AS filas,
       count(DISTINCT (flightdate, reporting_airline, flight_number_reporting_airline,
                       origin, crsdeptime)) AS claves_distintas
FROM staging.vuelos;

-- ---------------------------------------------------------------------
-- 5. Dependencias multivaluadas (DMV)
--    X ->> Y | Z se cumple en R(X,Y,Z) si y solo si, para cada x, el
--    conjunto de pares (y, z) es el producto cartesiano Y_x x Z_x.
--    Se prueba contando: |pares distintos| = |Y_x| * |Z_x|.
--
--    Hipotesis: aerolinea ->> aeropuerto_origen | avion
--    (la flota y la red de aeropuertos de una aerolinea serian
--    independientes). Si los pares reales son menos que el producto, la
--    DMV NO se cumple y no hay descomposicion 4NF por esta causa.
-- ---------------------------------------------------------------------
SELECT reporting_airline,
       count(DISTINCT origin)       AS aeropuertos,
       count(DISTINCT tail_number)  AS aviones,
       count(DISTINCT (origin, tail_number)) AS pares_reales,
       count(DISTINCT origin) * count(DISTINCT tail_number) AS pares_si_fueran_independientes,
       CASE WHEN count(DISTINCT (origin, tail_number))
                 = count(DISTINCT origin) * count(DISTINCT tail_number)
            THEN 'DMV SE CUMPLE' ELSE 'DMV NO se cumple' END AS resultado
FROM staging.vuelos
WHERE tail_number IS NOT NULL
GROUP BY reporting_airline
ORDER BY reporting_airline;

-- Hipotesis 2: aeropuerto_origen ->> aerolinea | destino
SELECT count(*) FILTER (WHERE reales = prod) AS aeropuertos_con_dmv,
       count(*) FILTER (WHERE reales < prod) AS aeropuertos_sin_dmv
FROM (
    SELECT origin,
           count(DISTINCT (reporting_airline, dest)) AS reales,
           count(DISTINCT reporting_airline) * count(DISTINCT dest) AS prod
    FROM staging.vuelos GROUP BY origin
) t;
