-- =====================================================================
-- 10_api_preparacion.sql
-- Etapa 5: ajustes minimos al esquema normalizado para la API.
-- Ejecutar DESPUES de 05 y 06 (y otra vez si se vuelve a crear el esquema).
--
--  1. vuelo.vuelo_id recibe una secuencia, para poder crear vuelos nuevos
--     sin indicar el id (continua despues del mayor id cargado).
--  2. Las tablas de desvio se borran en cascada al borrar un vuelo.
-- =====================================================================
SET search_path = normalizado, public;

CREATE SEQUENCE IF NOT EXISTS vuelo_vuelo_id_seq;
SELECT setval('vuelo_vuelo_id_seq', (SELECT COALESCE(max(vuelo_id), 0) + 1 FROM vuelo), false);
ALTER TABLE vuelo ALTER COLUMN vuelo_id SET DEFAULT nextval('vuelo_vuelo_id_seq');
ALTER SEQUENCE vuelo_vuelo_id_seq OWNED BY vuelo.vuelo_id;

ALTER TABLE desvio DROP CONSTRAINT IF EXISTS desvio_vuelo_id_fkey;
ALTER TABLE desvio ADD CONSTRAINT desvio_vuelo_id_fkey
    FOREIGN KEY (vuelo_id) REFERENCES vuelo (vuelo_id) ON DELETE CASCADE;

ALTER TABLE desvio_aterrizaje DROP CONSTRAINT IF EXISTS desvio_aterrizaje_vuelo_id_fkey;
ALTER TABLE desvio_aterrizaje ADD CONSTRAINT desvio_aterrizaje_vuelo_id_fkey
    FOREIGN KEY (vuelo_id) REFERENCES vuelo (vuelo_id) ON DELETE CASCADE;
