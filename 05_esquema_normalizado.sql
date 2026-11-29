-- ---------------------------------------------------------------------
-- 05_esquema_normalizado.sql
-- Etapa 3: creacion del esquema normalizado (4NF) en el esquema
-- `normalizado`. Se puede ejecutar varias veces (borra y recrea todo).
-- ---------------------------------------------------------------------

DROP SCHEMA IF EXISTS normalizado CASCADE;
CREATE SCHEMA normalizado;
SET search_path = normalizado, public;

-- Estado: DF  estado_abr -> fips, nombre, wac
CREATE TABLE estado (
    estado_abr    text PRIMARY KEY,
    fips_estado   integer,
    nombre_estado text NOT NULL,
    wac           integer
);

-- Aeropuerto: DF  aeropuerto_id -> codigo_iata, seq_id, mercado, ciudad, estado
CREATE TABLE aeropuerto (
    aeropuerto_id     integer PRIMARY KEY,
    codigo_iata       text NOT NULL UNIQUE,
    aeropuerto_seq_id integer,
    ciudad_mercado_id integer,
    nombre_ciudad     text,
    estado_abr        text REFERENCES estado (estado_abr)
);

-- Aerolinea: DF  codigo_aerolinea -> dot_id, codigo_iata
CREATE TABLE aerolinea (
    codigo_aerolinea text PRIMARY KEY,
    dot_id           integer NOT NULL UNIQUE,
    codigo_iata      text
);

-- Avion (matricula)
CREATE TABLE avion (
    matricula text PRIMARY KEY
);

-- Catalogo de causas de cancelacion
CREATE TABLE codigo_cancelacion (
    codigo      text PRIMARY KEY,
    descripcion text
);

-- Ruta: DF  (origen, destino) -> distancia
CREATE TABLE ruta (
    origen_id  integer NOT NULL REFERENCES aeropuerto (aeropuerto_id),
    destino_id integer NOT NULL REFERENCES aeropuerto (aeropuerto_id),
    distancia  integer NOT NULL,
    PRIMARY KEY (origen_id, destino_id)
);

-- Vuelo: un registro por vuelo operado/programado
CREATE TABLE vuelo (
    vuelo_id            bigint PRIMARY KEY,           -- id_raw de staging
    fecha_vuelo         date    NOT NULL,
    codigo_aerolinea    text    NOT NULL REFERENCES aerolinea (codigo_aerolinea),
    numero_vuelo        integer,
    matricula           text    REFERENCES avion (matricula),
    origen_id           integer NOT NULL,
    destino_id          integer NOT NULL,
    crs_dep_time        text,                         -- hhmm programada
    dep_time            text,
    dep_delay           integer,
    taxi_out            integer,
    wheels_off          text,
    wheels_on           text,
    taxi_in             integer,
    crs_arr_time        text,
    arr_time            text,
    arr_delay           integer,
    cancelado           integer NOT NULL,
    codigo_cancelacion  text    REFERENCES codigo_cancelacion (codigo),
    desviado            integer NOT NULL,
    crs_elapsed_time    integer,
    actual_elapsed_time integer,
    air_time            integer,
    carrier_delay       integer,
    weather_delay       integer,
    nas_delay           integer,
    security_delay      integer,
    late_aircraft_delay integer,
    first_dep_time      text,
    total_add_g_time    integer,
    longest_add_g_time  integer,
    FOREIGN KEY (origen_id, destino_id) REFERENCES ruta (origen_id, destino_id)
);

-- Resumen de desvio (1 a 0..1 con vuelo)
CREATE TABLE desvio (
    vuelo_id             bigint PRIMARY KEY REFERENCES vuelo (vuelo_id),
    aterrizajes          integer,
    llego_a_destino      integer,
    tiempo_total_minutos integer,
    retraso_llegada      integer,
    distancia            integer
);

-- Grupos repetidos Div1..Div5 -> una fila por aterrizaje de desvio
CREATE TABLE desvio_aterrizaje (
    vuelo_id         bigint  NOT NULL REFERENCES vuelo (vuelo_id),
    numero           integer NOT NULL CHECK (numero BETWEEN 1 AND 5),
    aeropuerto_id    integer NOT NULL REFERENCES aeropuerto (aeropuerto_id),
    wheels_on        text,
    total_g_time     integer,
    longest_g_time   integer,
    wheels_off       text,
    matricula        text REFERENCES avion (matricula),
    PRIMARY KEY (vuelo_id, numero)
);

CREATE INDEX idx_vuelo_fecha     ON vuelo (fecha_vuelo);
CREATE INDEX idx_vuelo_aerolinea ON vuelo (codigo_aerolinea);
CREATE INDEX idx_vuelo_ruta      ON vuelo (origen_id, destino_id);
CREATE INDEX idx_vuelo_matricula ON vuelo (matricula);

-- Funcion de bloque horario (las columnas *TimeBlk se calculan, no se guardan)
CREATE OR REPLACE FUNCTION bloque_horario(hhmm text)
RETURNS text LANGUAGE sql IMMUTABLE AS $f$
    SELECT CASE
        WHEN hhmm IS NULL THEN NULL
        WHEN left(lpad(hhmm, 4, '0'), 2)::int < 6
          OR left(lpad(hhmm, 4, '0'), 2)::int = 24 THEN '0001-0559'  -- 2400 = medianoche
        ELSE left(lpad(hhmm, 4, '0'), 2) || '00-' || left(lpad(hhmm, 4, '0'), 2) || '59'
    END
$f$;

-- Vista que reconstruye las columnas derivadas y los nombres de BTS.
-- Sirve para el analisis (etapa 4) y para comprobar que la descomposicion
-- no pierde informacion (07_verificacion_normalizado.sql).
CREATE VIEW v_vuelo_completo AS
SELECT
    v.vuelo_id                                   AS id_raw,
    v.fecha_vuelo                                AS flightdate,
    extract(year FROM v.fecha_vuelo)::int        AS year,
    extract(quarter FROM v.fecha_vuelo)::int     AS quarter,
    extract(month FROM v.fecha_vuelo)::int       AS month,
    extract(day FROM v.fecha_vuelo)::int         AS dayofmonth,
    extract(isodow FROM v.fecha_vuelo)::int      AS dayofweek,
    v.codigo_aerolinea                           AS reporting_airline,
    al.dot_id                                    AS dot_id_reporting_airline,
    al.codigo_iata                               AS iata_code_reporting_airline,
    v.matricula                                  AS tail_number,
    v.numero_vuelo                               AS flight_number_reporting_airline,
    ao.aeropuerto_id                             AS originairportid,
    ao.aeropuerto_seq_id                         AS originairportseqid,
    ao.ciudad_mercado_id                         AS origincitymarketid,
    ao.codigo_iata                               AS origin,
    ao.nombre_ciudad                             AS origincityname,
    ao.estado_abr                                AS originstate,
    eo.fips_estado                               AS originstatefips,
    eo.nombre_estado                             AS originstatename,
    eo.wac                                       AS originwac,
    ad.aeropuerto_id                             AS destairportid,
    ad.aeropuerto_seq_id                         AS destairportseqid,
    ad.ciudad_mercado_id                         AS destcitymarketid,
    ad.codigo_iata                               AS dest,
    ad.nombre_ciudad                             AS destcityname,
    ad.estado_abr                                AS deststate,
    ed.fips_estado                               AS deststatefips,
    ed.nombre_estado                             AS deststatename,
    ed.wac                                       AS destwac,
    v.crs_dep_time                               AS crsdeptime,
    v.dep_time                                   AS deptime,
    v.dep_delay                                  AS depdelay,
    CASE WHEN v.dep_delay IS NULL THEN NULL ELSE greatest(v.dep_delay, 0) END AS depdelayminutes,
    (v.dep_delay >= 15)::int                     AS depdel15,
    CASE WHEN v.dep_delay IS NULL THEN NULL ELSE least(12, greatest(-2, floor(v.dep_delay / 15.0)))::int END AS departuredelaygroups,
    bloque_horario(v.crs_dep_time)               AS deptimeblk,
    v.taxi_out                                   AS taxiout,
    v.wheels_off                                 AS wheelsoff,
    v.wheels_on                                  AS wheelson,
    v.taxi_in                                    AS taxiin,
    v.crs_arr_time                               AS crsarrtime,
    v.arr_time                                   AS arrtime,
    v.arr_delay                                  AS arrdelay,
    CASE WHEN v.arr_delay IS NULL THEN NULL ELSE greatest(v.arr_delay, 0) END AS arrdelayminutes,
    (v.arr_delay >= 15)::int                     AS arrdel15,
    CASE WHEN v.arr_delay IS NULL THEN NULL ELSE least(12, greatest(-2, floor(v.arr_delay / 15.0)))::int END AS arrivaldelaygroups,
    bloque_horario(v.crs_arr_time)               AS arrtimeblk,
    v.cancelado                                  AS cancelled,
    v.codigo_cancelacion                         AS cancellationcode,
    v.desviado                                   AS diverted,
    v.crs_elapsed_time                           AS crselapsedtime,
    v.actual_elapsed_time                        AS actualelapsedtime,
    v.air_time                                   AS airtime,
    1                                            AS flights,
    r.distancia                                  AS distance,
    least(11, floor(r.distancia / 250.0) + 1)::int AS distancegroup,
    v.carrier_delay                              AS carrierdelay,
    v.weather_delay                              AS weatherdelay,
    v.nas_delay                                  AS nasdelay,
    v.security_delay                             AS securitydelay,
    v.late_aircraft_delay                        AS lateaircraftdelay,
    v.first_dep_time                             AS firstdeptime,
    v.total_add_g_time                           AS totaladdgtime,
    v.longest_add_g_time                         AS longestaddgtime
FROM vuelo v
JOIN aerolinea  al ON al.codigo_aerolinea = v.codigo_aerolinea
JOIN ruta       r  ON r.origen_id = v.origen_id AND r.destino_id = v.destino_id
JOIN aeropuerto ao ON ao.aeropuerto_id = v.origen_id
JOIN aeropuerto ad ON ad.aeropuerto_id = v.destino_id
LEFT JOIN estado eo ON eo.estado_abr = ao.estado_abr
LEFT JOIN estado ed ON ed.estado_abr = ad.estado_abr;
