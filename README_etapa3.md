# Etapa 3: Normalización hasta 4NF

## 1. Resumen

El archivo de BTS es una sola tabla desnormalizada (`staging.vuelos`, 109 atributos) donde cada fila es un vuelo y se repiten los datos de aerolíneas, aeropuertos, estados y rutas. Se descompuso en **9 relaciones** dentro del esquema `normalizado`, sin pérdida de información (se comprueba con una vista y consultas `EXCEPT`).

![Diagrama ER](docs/er_normalizado.png)

(Fuente editable del diagrama: `docs/er_normalizado.mmd`, formato Mermaid.)

| Relación | Clave primaria | Contenido |
|---|---|---|
| `estado` | `estado_abr` | FIPS, nombre y WAC del estado |
| `aeropuerto` | `aeropuerto_id` | código IATA, id de secuencia, mercado, ciudad, estado |
| `aerolinea` | `codigo_aerolinea` | id DOT y código IATA |
| `avion` | `matricula` | matrículas (`Tail_Number`) |
| `codigo_cancelacion` | `codigo` | A, B, C, D y su descripción |
| `ruta` | `(origen_id, destino_id)` | distancia entre aeropuertos |
| `vuelo` | `vuelo_id` | hechos de cada vuelo: fechas, horas, retrasos, cancelación, tiempos |
| `desvio` | `vuelo_id` | resumen del desvío (solo vuelos desviados) |
| `desvio_aterrizaje` | `(vuelo_id, numero)` | un aterrizaje de desvío por fila (antes `Div1`…`Div5`) |

## 2. Dependencias funcionales (DF)

Se verificaron con datos en `sql/04_dependencias.sql` (la función `staging.violaciones_fd` cuenta, para cada determinante, cuántos valores tienen más de un dependiente; **0 = la DF se cumple**).

**Clave de la relación original.** `id_raw` es una clave sustituta. La clave natural candidata es `(FlightDate, Reporting_Airline, Flight_Number_Reporting_Airline, Origin, CRSDepTime)`; la consulta de la sección 4 de `04` compara filas contra claves distintas. 

| filas | claves_distintas |
|---|---|
| 591767 | 591767 |


| # | Determinante | Dependientes | Entidad resultante |
|---|---|---|---|
| DF1 | `Reporting_Airline` | `DOT_ID_Reporting_Airline`, `IATA_CODE_Reporting_Airline` (y a la inversa con `DOT_ID`) | `aerolinea` |
| DF2 | `OriginAirportID` ↔ `Origin` | `OriginAirportSeqID`, `OriginCityMarketID`, `OriginCityName`, `OriginState` | `aeropuerto` |
| DF3 | `DestAirportID` ↔ `Dest` | `DestAirportSeqID`, `DestCityMarketID`, `DestCityName`, `DestState` | `aeropuerto` (mismo conjunto de DF que DF2: es la misma entidad en otro rol) |
| DF4 | `OriginState` / `DestState` | `StateFips`, `StateName`, `Wac` | `estado` |
| DF5 | `(OriginAirportID, DestAirportID)` | `Distance` | `ruta` |
| DF6 | `Distance` | `DistanceGroup` | derivada (`ceil(distance/250)`) |
| DF7 | `FlightDate` | `Year`, `Quarter`, `Month`, `DayofMonth`, `DayOfWeek` | derivadas |
| DF8 | `DepDelay` | `DepDelayMinutes`, `DepDel15`, `DepartureDelayGroups` | derivadas |
| DF9 | `ArrDelay` | `ArrDelayMinutes`, `ArrDel15`, `ArrivalDelayGroups` | derivadas |
| DF10 | `CRSDepTime` / `CRSArrTime` | `DepTimeBlk` / `ArrTimeBlk` | derivadas (función `bloque_horario`) |
| DF11 | `CancellationCode` | descripción de la causa | `codigo_cancelacion` |
| DF12 | `vuelo_id` | todos los demás atributos del vuelo | `vuelo` |

Además, `Flights` vale siempre 1 (constante) y no aporta información.

**Resultado de la verificación con los datos reales:** 

| grupo | dependencia | violaciones | estado |
|---|---|---|---|
| aerolinea | dot_id_reporting_airline -> reporting_airline | 0 | SE CUMPLE |
| aerolinea | reporting_airline -> dot_id_reporting_airline | 0 | SE CUMPLE |
| aerolinea | reporting_airline -> iata_code_reporting_airline | 0 | SE CUMPLE |
| aeropuerto | dest -> destairportid | 0 | SE CUMPLE |
| aeropuerto | destairportid -> dest | 0 | SE CUMPLE |
| aeropuerto | destairportid -> destairportseqid | 0 | SE CUMPLE |
| aeropuerto | destairportid -> destcitymarketid | 0 | SE CUMPLE |
| aeropuerto | destairportid -> destcityname | 0 | SE CUMPLE |
| aeropuerto | destairportid -> deststate | 0 | SE CUMPLE |
| aeropuerto | origin -> originairportid | 0 | SE CUMPLE |
| aeropuerto | originairportid -> origin | 0 | SE CUMPLE |
| aeropuerto | originairportid -> originairportseqid | 0 | SE CUMPLE |
| aeropuerto | originairportid -> origincitymarketid | 0 | SE CUMPLE |
| aeropuerto | originairportid -> origincityname | 0 | SE CUMPLE |
| aeropuerto | originairportid -> originstate | 0 | SE CUMPLE |
| bloque | crsarrtime -> arrtimeblk | 0 | SE CUMPLE |
| bloque | crsdeptime -> deptimeblk | 0 | SE CUMPLE |
| estado | deststate -> deststatefips | 0 | SE CUMPLE |
| estado | deststate -> deststatename | 0 | SE CUMPLE |
| estado | deststate -> destwac | 0 | SE CUMPLE |
| estado | originstate -> originstatefips | 0 | SE CUMPLE |
| estado | originstate -> originstatename | 0 | SE CUMPLE |
| estado | originstate -> originwac | 0 | SE CUMPLE |
| estado | originstatefips -> originstate | 0 | SE CUMPLE |
| ruta | distance -> distancegroup | 0 | SE CUMPLE |
| ruta | originairportid, destairportid -> distance | 0 | SE CUMPLE |


## 3. Dependencias multivaluadas (DMV)

Una DMV `X ->> Y | Z` en una relación `R(X, Y, Z)` significa que, para cada `x`, el conjunto de pares `(y, z)` es el producto cartesiano de los valores de `Y` y de `Z` asociados a `x`. Se prueba contando pares reales contra el producto (`04_dependencias.sql`, sección 5).

1. **Grupos repetidos `Div1`…`Div5`.** Cada vuelo guarda hasta cinco aterrizajes de desvío en columnas repetidas (aeropuerto, hora de llegada, tiempo en tierra, hora de salida, matrícula). Es un conjunto de valores asociado al vuelo: `vuelo ->> aterrizajes de desvío`. En la tabla original es trivial porque `vuelo` es clave, pero obliga a una relación aparte (`desvio_aterrizaje`).
2. **Hipótesis `aerolinea ->> aeropuerto_origen | avion`** (la red de aeropuertos y la flota serían independientes). Se espera que **no se cumpla** (no todos los aviones de una aerolínea vuelan a todos sus aeropuertos).
   | reporting_airline | aeropuertos | aviones | pares_reales | pares_si_fueran_independientes | resultado |
|---|---|---|---|---|---|
| 9E | 101 | 129 | 4897 | 13029 | DMV NO se cumple |
| AA | 119 | 940 | 24979 | 111860 | DMV NO se cumple |
| AS | 85 | 225 | 5939 | 19125 | DMV NO se cumple |
| B6 | 66 | 268 | 4838 | 17688 | DMV NO se cumple |
| DL | 141 | 919 | 19894 | 129579 | DMV NO se cumple |
| F9 | 77 | 141 | 4343 | 10857 | DMV NO se cumple |
| G4 | 119 | 126 | 2913 | 14994 | DMV NO se cumple |
| HA | 21 | 58 | 522 | 1218 | DMV NO se cumple |
| MQ | 135 | 151 | 6987 | 20385 | DMV NO se cumple |
| NK | 60 | 188 | 5878 | 11280 | DMV NO se cumple |
| OH | 86 | 121 | 4767 | 10406 | DMV NO se cumple |
| OO | 227 | 437 | 13400 | 99199 | DMV NO se cumple |
| UA | 112 | 900 | 20188 | 100800 | DMV NO se cumple |
| WN | 107 | 809 | 40917 | 86563 | DMV NO se cumple |
| YX | 79 | 200 | 5535 | 15800 | DMV NO se cumple |

3. **Hipótesis `aeropuerto_origen ->> aerolinea | destino`.** Se espera que tampoco se cumpla: no todas las aerolíneas de un aeropuerto vuelan a todos los destinos de ese aeropuerto.
| aeropuertos_con_dmv  | aeropuertos_sin_dmv |
|---|---|
| 129 | 202 |

Conclusión: la única estructura multivaluada real del conjunto es el grupo repetido de desvíos. No existen dos hechos multivaluados independientes dentro de una misma relación del esquema final.

## 4. Proceso de normalización paso a paso

**Punto de partida (0FN).** `R(vuelo)` con 109 atributos. Mezcla datos de vuelo, aerolínea, aeropuertos, estados, rutas y desvíos.

**Paso 1: 1FN.**
- Problema: los grupos repetidos `Div1`…`Div5` (8 atributos × 5) violan la atomicidad por grupos repetidos.
- Solución: se crea `desvio_aterrizaje(vuelo_id, numero, aeropuerto_id, wheels_on, total_g_time, longest_g_time, wheels_off, matricula)` con clave `(vuelo_id, numero)`. Los atributos de resumen (`DivAirportLandings`, `DivReachedDest`, `DivActualElapsedTime`, `DivArrDelay`, `DivDistance`) pasan a `desvio`, con una fila por vuelo desviado.
- Las horas `hhmm` se consideran atómicas. `OriginCityName` conserva el formato "Ciudad, ST" de BTS; el estado ya está en su propia columna.

**Paso 2: 2FN.** Con la clave natural compuesta `(FlightDate, Reporting_Airline, Flight_Number, Origin, CRSDepTime)` hay dependencias parciales: `Reporting_Airline -> DOT_ID, IATA_CODE` (DF1) y `Origin -> aeropuerto, ciudad, estado…` (DF2). Se extraen a `aerolinea` y `aeropuerto`. `Dest` y `Tail_Number` se tratan igual (DF3 y matrícula), con tablas `aeropuerto` y `avion`. Con la clave sustituta `vuelo_id` la relación `vuelo` ya no tiene dependencias parciales.

**Paso 3: 3FN.** Se eliminan las dependencias transitivas `vuelo -> X -> Y`:
- `vuelo -> aeropuerto -> estado -> FIPS, nombre, WAC` (DF4): tabla `estado`.
- `vuelo -> (origen, destino) -> distancia -> DistanceGroup` (DF5, DF6): tabla `ruta`; `DistanceGroup` se elimina por derivable.
- `vuelo -> FlightDate -> Year, Quarter, Month, DayofMonth, DayOfWeek` (DF7): se eliminan y se recalculan.
- `vuelo -> DepDelay/ArrDelay -> *Minutes, *Del15, *DelayGroups` (DF8, DF9) y `CRS*Time -> *TimeBlk` (DF10): se eliminan y se recalculan.
- `vuelo -> CancellationCode -> descripción` (DF11): tabla `codigo_cancelacion`.
- `Flights` (constante) se elimina.

Las columnas derivadas **no se pierden**: `v_vuelo_completo` las reconstruye con las fórmulas verificadas en `04_dependencias.sql` (sección 3).

**Paso 4: BCNF.** Se revisa cada determinante de cada relación:

| Relación | Determinantes | ¿Son superclave? |
|---|---|---|
| `estado` | `estado_abr`, `fips_estado`, `nombre_estado` | Sí (todos son claves candidatas; solo `estado_abr` se declara PK) |
| `aeropuerto` | `aeropuerto_id`, `codigo_iata` | Sí (`codigo_iata` es `UNIQUE`) |
| `aerolinea` | `codigo_aerolinea`, `dot_id` | Sí (`dot_id` es `UNIQUE`) |
| `ruta`, `desvio`, `desvio_aterrizaje`, `avion`, `codigo_cancelacion` | su clave | Sí |
| `vuelo` | `vuelo_id` | Sí |

Se conservan las medidas capturadas (`taxi_out`, `air_time`, `actual_elapsed_time`, `arr_delay`…). Aunque estén relacionadas aritméticamente, dependen de datos externos (zonas horarias, día de llegada) y no son una DF verificable solo con columnas de la tabla; por eso no se tratan como derivadas.

**Paso 5: 4NF.** Una relación está en 4NF si en cada DMV no trivial `X ->> Y` el determinante `X` es superclave.
- `desvio_aterrizaje`: la clave es `(vuelo_id, numero)` y la relación contiene un solo hecho multivaluado (el aterrizaje), así que no hay DMV no trivial.
- Las demás relaciones tienen una sola clave y no almacenan conjuntos independientes. Las hipótesis de DMV de la sección 3 no se cumplen, y por eso no se crean tablas del tipo `aerolinea_aeropuerto` + `aerolinea_avion`.
- **Resultado:** el esquema está en 4NF.

## 5. Decisiones de diseño

- **`vuelo_id` = `id_raw`**: clave sustituta que da trazabilidad hacia `staging`.
- **Tipos**: los minutos se guardan como `integer` (la consulta de la sección 3 de `04` comprueba que no hay decimales); las horas `hhmm` quedan como texto para no perder ceros ni el valor `2400`.
- **`desvio` separado de `vuelo`**: es una relación 1 a 0..1 y solo una fracción muy pequeña de los vuelos (los desviados) tiene esos datos: 1,234 de 591,767 vuelos (≈ 0.21 %). No es una exigencia de la normalización, sino una decisión para evitar una cantidad grande de columnas nulas.
- **Aeropuertos que solo aparecen en desvíos** se insertan en `aeropuerto` solo con id, código y secuencia (ciudad y estado en `NULL`).
- **Descripciones de `codigo_cancelacion`**: A = aerolínea, B = clima, C = Sistema Nacional de Aviación (NAS), D = seguridad, según el diccionario de BTS.

## 6. Scripts y orden de ejecución

Todos viven en `sql/` y se ejecutan en DBeaver con **Alt+X** (Ejecutar script) sobre `vuelos_db`, o con `psql`. Requieren haber hecho antes la etapa 2 (`staging.vuelos`).

| Orden | Script | Qué hace |
|---|---|---|
| 1 | `04_dependencias.sql` | Verifica con datos las DF y DMV, las columnas derivables y la clave natural. No modifica las tablas del esquema normalizado. |
| 2 | `05_esquema_normalizado.sql` | Borra y crea el esquema `normalizado`: tablas, llaves, índices, función `bloque_horario` y vista `v_vuelo_completo`. |
| 3 | `06_carga_normalizado.sql` | Carga las 9 tablas desde `staging.vuelos` y muestra las filas de cada una. |
| 4 | `07_verificacion_normalizado.sql` | Comprueba que la descomposición no pierde ni inventa filas (todo debe dar 0). |

Desde la terminal (alternativa):

```powershell
foreach ($f in "04_dependencias","05_esquema_normalizado","06_carga_normalizado","07_verificacion_normalizado") {
  Get-Content "sql\$f.sql" -Raw | docker exec -i <nombre_del_contenedor> psql -U admin_user -d vuelos_db
}
```

### Resultados esperados

- `06`: `vuelo` con **591 767** filas (las mismas que `staging.vuelos`).
  
  | tabla | filas |
|---|---|
| estado | 52 |
| aeropuerto | 335 |
| aerolinea | 15 |
| avion | 5612 |
| codigo_cancelacion | 4 |
| ruta | 5736 |
| vuelo | 591767 |
| desvio | 1271 |
| desvio_aterrizaje | 1297 |

- `07`: `filas_staging = filas_vuelo = filas_vista`; `filas_perdidas_o_alteradas = 0`; `filas_espurias = 0`; `aterrizajes_perdidos = 0`; `aterrizajes_espurios = 0`; `desviados_sin_resumen = 0`.

## 7. Resultados del análisis de dependencias con los datos reales
# Tablas de dependencias funcionales
La tabla completa de resultados se presenta en la sección 2.
# Conteos de derivaciones
| derivacion | filas_que_no_coinciden |
|---|---|
| year/quarter/month/dayofmonth/dayofweek desde flightdate | 0 |
| depdelayminutes = max(depdelay, 0) | 0 |
| depdel15 = (depdelay >= 15) | 0 |
| arrdelayminutes = max(arrdelay, 0) | 0 |
| arrdel15 = (arrdelay >= 15) | 0 |
| deptimeblk desde crsdeptime | 0 |
| arrtimeblk desde crsarrtime | 0 |
| departuredelaygroups desde depdelay (grupos de 15 min, de -2 a 12) | 0 |
| arrivaldelaygroups desde arrdelay (grupos de 15 min, de -2 a 12) | 0 |
| distancegroup = min(11, floor(distance / 250) + 1) | 0 |
| cancellationcode no nulo solo si cancelled = 1 | 0 |
| flights = 1 (constante) | 0 |
| columnas de minutos con decimales (se guardaran como entero) | 0 |

# Pruebas de DMV
# Por aerolinea
| reporting_airline | aeropuertos | aviones | pares_reales | pares_si_fueran_independientes | resultado |
|---|---|---|---|---|---|
| 9E | 101 | 129 | 4897 | 13029 | DMV NO se cumple |
| AA | 119 | 940 | 24979 | 111860 | DMV NO se cumple |
| AS | 85 | 225 | 5939 | 19125 | DMV NO se cumple |
| B6 | 66 | 268 | 4838 | 17688 | DMV NO se cumple |
| DL | 141 | 919 | 19894 | 129579 | DMV NO se cumple |
| F9 | 77 | 141 | 4343 | 10857 | DMV NO se cumple |
| G4 | 119 | 126 | 2913 | 14994 | DMV NO se cumple |
| HA | 21 | 58 | 522 | 1218 | DMV NO se cumple |
| MQ | 135 | 151 | 6987 | 20385 | DMV NO se cumple |
| NK | 60 | 188 | 5878 | 11280 | DMV NO se cumple |
| OH | 86 | 121 | 4767 | 10406 | DMV NO se cumple |
| OO | 227 | 437 | 13400 | 99199 | DMV NO se cumple |
| UA | 112 | 900 | 20188 | 100800 | DMV NO se cumple |
| WN | 107 | 809 | 40917 | 86563 | DMV NO se cumple |
| YX | 79 | 200 | 5535 | 15800 | DMV NO se cumple |
# Por aeropuerto
| aeropuertos_con_dmv  | aeropuertos_sin_dmv |
|---|---|
| 129 | 202 |

En ninguna de las pruebas se cumple una dependencia multivaluada entre atributos independientes: los pares reales son menos que el producto de los valores posibles. Por lo tanto, no se requiere descomponer más allá de lo hecho para llegar a 4FN. La única estructura multivaluada real es el grupo repetido de aterrizajes de desvío, que se resolvió en la tabla desvio_aterrizaje.


