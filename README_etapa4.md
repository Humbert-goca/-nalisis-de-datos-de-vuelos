# Etapa 4: Análisis de resultados


## 1. Objetivo del análisis

Entender los patrones de **retrasos y cancelaciones** de los vuelos comerciales en EE. UU. (marzo de 2024) y de qué dependen: aerolínea, aeropuerto, día y hora, causa y propagación del retraso. Todas las consultas se ejecutan sobre el **esquema normalizado** (etapa 3).

## 2. Scripts

| Script | Qué hace |
|---|---|
| `sql/08_vista_analisis.sql` | Crea la vista `normalizado.v_vuelo_analisis`, que une `vuelo`, `ruta` y `aeropuerto` y agrega **atributos enriquecidos** calculados a partir de los naturales. |
| `sql/09_consultas_analisis.sql` | Contiene 12 consultas avanzadas (14 resultados) con filtros, agrupamientos, agregaciones y funciones de ventana. |

Ejecución: en DBeaver, abre cada archivo y usa **Ejecutar script** (Alt+X) sobre `vuelos_db`. El segundo muestra un resultado por consulta, en pestañas. Requiere haber hecho las etapas 2 y 3.

### Atributos enriquecidos

| Atributo | Se calcula a partir de | Para qué sirve |
|---|---|---|
| `nombre_dia`, `fin_de_semana` | `fecha_vuelo` | comparar días de la semana |
| `hora_salida_prog`, `franja` | `crs_dep_time` | madrugada, mañana, tarde, noche (la hora `2400` cuenta como 0) |
| `retrasado_salida`, `retrasado_llegada` | `dep_delay`, `arr_delay` | indicador de 15 minutos o más (criterio de BTS) |
| `categoria_retraso` | `arr_delay` | a tiempo, leve (15-44), moderado (45-119), severo (120+) |
| `velocidad_mph` | `distancia` y `air_time` | detectar rutas lentas |

### Definiciones y criterios

- **Retrasado** = 15 minutos o más de retraso.
- Las tasas de retraso se calculan **solo sobre vuelos con dato** (los cancelados no tienen retraso de llegada), para no distorsionar los promedios.
- Los rankings exigen un volumen mínimo (por ejemplo, 1,000 vuelos por aerolínea) para evitar tasas engañosas con pocos datos.

## 3. Resultados

### Q1. Panorama general

Pregunta: ¿cómo estuvo el mes en conjunto?

| Vuelos | Pct_Cancelados | Pct_desviados | pct_retraso_salida | pct_retraso_llegada | retraso_llegada_promedio_min | retraso_llegada_mediana_min |
|---|---|---|---|---|---|---|
| 591767 | 0.87 | 0.21 | 20.84 | 20.85 | 6.5 | -6 |

**Hallazgos:** El 0.87% de los vuelos son cancelados, el 0.21% son desviados, el 20.85% tienen retraso en su llegada, en promedio de 6.5 minutos.

### Q2. Ranking de aerolíneas por puntualidad

Técnica: `RANK()` y `AVG() OVER ()`.

| puesto_puntualidad | codigo_aerolinea | vuelos | pct_retraso_llegada | pct_cancelados | dif_vs_promedio_aerolineas |
| :---: | :---: | :---: | :---: | :---: | :---: |
| 1 | YX | 24348 | 8.75 | 0.25 | -11.72 |
| 2 | 9E | 17062 | 12.13 | 0.08 | -8.34 |
| 3 | HA | 6455 | 12.24 | 0.56 | -8.23 |
| 4 | DL | 82668 | 16.39 | 0.13 | -4.08 |
| 5 | OH | 17364 | 16.49 | 0.35 | -3.98 |
| 6 | OO | 56241 | 16.52 | 1.37 | -3.95 |
| 7 | UA | 64929 | 18.79 | 0.51 | -1.68 |
| 8 | MQ | 22725 | 19.54 | 1.28 | -0.93 |
| 9 | AS | 19639 | 21.83 | 0.73 | 1.36 |
| 10 | WN | 125272 | 22.58 | 0.93 | 2.11 |
| 11 | G4 | 11031 | 23.53 | 0.64 | 3.06 |
| 12 | AA | 82259 | 27.09 | 1.08 | 6.62 |
| 13 | NK | 22885 | 29.07 | 1.72 | 8.60 |
| 14 | B6 | 21565 | 30.42 | 1.43 | 9.95 |
| 15 | F9 | 17324 | 31.68 | 2.67 | 11.21 |


**Hallazgos:** **Hallazgos:** La aerolínea con mejor puntualidad es **YX** (Republic Airways) con apenas un **8.75%** de retrasos en llegada (11.72 puntos porcentuales mejor que el promedio general), seguida de cerca por **9E** (12.13%) y **HA** (12.24%). En el extremo opuesto, las aerolíneas con peor desempeño son **F9** (Frontier) con un **31.68%** de retrasos (+11.21 puntos sobre el promedio), **B6** (30.42%) y **NK** (29.07%). 

Respecto a las cancelaciones, **no existe una relación inversa, sino una correlación positiva general, aunque la más puntual no es exactamente la que menos cancela**: **YX** mantiene una tasa de cancelación muy baja (0.25%), pero el menor índice corresponde al segundo lugar, **9E** (0.08%), y al cuarto lugar, **DL** (0.13%). Sin embargo, la tendencia confirma que las aerolíneas menos puntuales también son las que más vuelos cancelan, liderando esta métrica **F9** (2.67%), **NK** (1.72%) y **B6** (1.43%).

### Q3. Aeropuertos con más retraso en la salida

Técnica: `RANK()` sobre una tasa calculada, filtro de volumen mínimo.

| puesto | origen | ciudad_origen | estado_origen | salidas | pct_retraso_salida | retraso_salida_promedio_min |
| :---: | :---: | :--- | :---: | :---: | :---: | :---: |
| 1 | FLL | Fort Lauderdale, FL | FL | 9235 | 34.49 | 25.8 |
| 2 | MIA | Miami, FL | FL | 10533 | 31.71 | 26.7 |
| 3 | MCO | Orlando, FL | FL | 15650 | 30.00 | 21.5 |
| 4 | BWI | Baltimore, MD | MD | 8076 | 29.88 | 16.4 |
| 5 | SFO | San Francisco, CA | CA | 10894 | 29.36 | 18.6 |
| 6 | DFW | Dallas/Fort Worth, TX | TX | 25567 | 28.92 | 20.0 |
| 7 | SJU | San Juan, PR | PR | 3031 | 28.40 | 24.7 |
| 8 | PBI | West Palm Beach/Palm Beach, FL | FL | 3141 | 27.72 | 20.6 |
| 9 | TPA | Tampa, FL | FL | 8040 | 27.22 | 21.0 |
| 10 | LAS | Las Vegas, NV | NV | 16062 | 27.10 | 17.1 |
| 11 | RSW | Fort Myers, FL | FL | 4526 | 26.95 | 19.1 |
| 12 | DAL | Dallas, TX | TX | 6272 | 26.30 | 13.2 |
| 13 | MDW | Chicago, IL | IL | 6684 | 24.17 | 12.2 |
| 14 | CLT | Charlotte, NC | NC | 17400 | 24.14 | 14.8 |
| 15 | AUS | Austin, TX | TX | 7154 | 23.65 | 13.6 |

**Hallazgos:** 
* **Concentración geográfica crítica en Florida:** El estado de **Florida (FL)** domina ampliamente el ranking de impuntualidad en salidas, ocupando los **tres primeros lugares** con **Fort Lauderdale (FLL - 34.49%)**, **Miami (MIA - 31.71%)** y **Orlando (MCO - 30.00%)**. En total, 6 de los 15 aeropuertos con mayor porcentaje de retrasos pertenecen a este estado (sumando también a PBI, TPA y RSW).
* **Severidad vs. Frecuencia de retrasos:** Aunque **Fort Lauderdale (FLL)** tiene la mayor frecuencia de vuelos demorados (34.49%), **Miami (MIA)** registra el tiempo de espera promedio más largo con **26.7 minutos**, seguido de cerca por FLL (25.8 min) y **San Juan, PR (SJU - 24.7 min)**.
* **Impacto en grandes centros de conexión (*hubs*):** Aeropuertos con altísimo volumen operativo como **Dallas/Fort Worth (DFW)** (25,567 salidas) y **Charlotte (CLT)** (17,400 salidas) muestran tasas de retraso considerables (28.92% y 24.14%, respectivamente), lo que representa una gran cantidad de vuelos afectados en términos absolutos. Por el contrario, **Chicago Midway (MDW)** presenta el menor tiempo promedio de demora de todo el listado con apenas **12.2 minutos**.

### Q4. Los 3 aeropuertos más retrasados de cada aerolínea

Técnica: `ROW_NUMBER() OVER (PARTITION BY ...)`.

| codigo_aerolinea | posicion | origen | salidas | pct_retraso_salida |
| :---: | :---: | :---: | :---: | :---: |
| 9E | 1 | RDU | 601 | 15.67 |
| 9E | 2 | LGA | 2768 | 14.34 |
| 9E | 3 | JFK | 1473 | 13.32 |
| AA | 1 | DFW | 14031 | 36.44 |
| AA | 2 | MIA | 5240 | 36.10 |
| AA | 3 | PBI | 589 | 31.16 |
| AS | 1 | SFO | 829 | 26.85 |
| AS | 2 | LAS | 479 | 25.32 |
| AS | 3 | SEA | 6132 | 24.60 |
| B6 | 1 | SJU | 748 | 40.25 |
| B6 | 2 | JFK | 3061 | 37.89 |
| B6 | 3 | MCO | 1534 | 37.15 |
| DL | 1 | MIA | 1036 | 28.61 |
| DL | 2 | SFO | 998 | 26.20 |
| DL | 3 | FLL | 1149 | 25.76 |
| F9 | 1 | CLE | 531 | 44.77 |
| F9 | 2 | RSW | 439 | 38.66 |
| F9 | 3 | SJU | 421 | 35.12 |
| G4 | 1 | FLL | 368 | 35.89 |
| G4 | 2 | SFB | 917 | 23.96 |
| G4 | 3 | PGD | 765 | 23.29 |
| HA | 1 | ITO | 419 | 12.92 |
| HA | 2 | HNL | 2643 | 11.40 |
| HA | 3 | OGG | 1108 | 10.81 |
| MQ | 1 | MIA | 1387 | 22.43 |
| MQ | 2 | CLT | 522 | 22.26 |
| MQ | 3 | DFW | 6052 | 18.16 |
| NK | 1 | FLL | 2346 | 38.93 |
| NK | 2 | ORD | 717 | 37.66 |
| NK | 3 | DFW | 828 | 34.85 |
| OH | 1 | DFW | 821 | 17.68 |
| OH | 2 | DCA | 2967 | 17.50 |
| OH | 3 | PHL | 866 | 15.70 |
| OO | 1 | SNA | 375 | 50.13 |
| OO | 2 | ASE | 1041 | 41.33 |
| OO | 3 | BUR | 397 | 36.76 |
| UA | 1 | MIA | 709 | 30.03 |
| UA | 2 | SFO | 4124 | 26.41 |
| UA | 3 | FLL | 883 | 24.74 |
| WN | 1 | SFO | 603 | 47.99 |
| WN | 2 | FLL | 1674 | 39.02 |
| WN | 3 | LAS | 7474 | 33.05 |
| YX | 1 | IAD | 636 | 11.65 |
| YX | 2 | LGA | 3030 | 9.21 |
| YX | 3 | RDU | 439 | 9.13 |

**Hallazgos:** **Sí, existe una fuerte repetición de los mismos aeropuertos entre distintas aerolíneas**, lo que demuestra que los retrasos responden principalmente a cuellos de botella en la infraestructura, el clima o el tráfico de ciertas terminales y no solo a la gestión interna de cada compañía. 

* **Puntos críticos compartidos:** **Fort Lauderdale (FLL)** aparece en el top 3 de peores salidas para **5 aerolíneas** (WN con 39.02%, NK con 38.93%, G4 con 35.89%, DL con 25.76% y UA con 24.74%). Le siguen **Miami (MIA)** (AA, UA, DL, MQ), **San Francisco (SFO)** (WN, AS, UA, DL) y **Dallas/Fort Worth (DFW)** (AA, NK, MQ, OH), cada uno afectando a **4 aerolíneas distintas**.
* **El factor aeropuerto vs. el factor aerolínea:** Aunque el aeropuerto detona las demoras (por ejemplo, incluso las aerolíneas más puntuales como **DL**, **MQ** y **OH** sufren sus peores porcentajes en MIA y DFW), **la eficiencia operativa de la aerolínea modula la gravedad del impacto**: mientras que en **DFW** aerolíneas como **AA** (36.44%) y **NK** (34.85%) sufren retrasos superiores a un tercio de sus vuelos, **MQ** (18.16%) y **OH** (17.68%) logran mantener sus demoras en esa misma terminal por debajo de la mitad.

### Q5. Día de la semana, franja y hora

Técnica: agrupamiento por atributos enriquecidos y promedio móvil de 3 horas (`AVG() OVER ... ROWS BETWEEN`).

| franja | nombre_dia | dia_semana | vuelos | pct_retraso_llegada | retraso_salida_promedio_min |
| :--- | :--- | :---: | :---: | :---: | :---: |
| 1 Madrugada (0-5) | Lunes | 1 | 2740 | 12.11 | 6.3 |
| 1 Madrugada (0-5) | Martes | 2 | 2315 | 7.96 | 4.1 |
| 1 Madrugada (0-5) | Miercoles | 3 | 2346 | 6.31 | 3.3 |
| 1 Madrugada (0-5) | Jueves | 4 | 2874 | 8.40 | 3.4 |
| 1 Madrugada (0-5) | Viernes | 5 | 3457 | 11.03 | 5.0 |
| 1 Madrugada (0-5) | Sabado | 6 | 3282 | 9.90 | 6.9 |
| 1 Madrugada (0-5) | Domingo | 7 | 3182 | 11.04 | 8.2 |
| 2 Manana (6-11) | Lunes | 1 | 30033 | 14.26 | 5.9 |
| 2 Manana (6-11) | Martes | 2 | 28496 | 9.67 | 2.5 |
| 2 Manana (6-11) | Miercoles | 3 | 28774 | 11.04 | 3.1 |
| 2 Manana (6-11) | Jueves | 4 | 30050 | 14.49 | 5.7 |
| 2 Manana (6-11) | Viernes | 5 | 37482 | 16.23 | 7.1 |
| 2 Manana (6-11) | Sabado | 6 | 33670 | 16.67 | 9.1 |
| 2 Manana (6-11) | Domingo | 7 | 36194 | 15.61 | 8.1 |
| 3 Tarde (12-17) | Lunes | 1 | 27679 | 20.99 | 11.8 |
| 3 Tarde (12-17) | Martes | 2 | 26138 | 14.69 | 7.1 |
| 3 Tarde (12-17) | Miercoles | 3 | 26553 | 18.83 | 11.4 |
| 3 Tarde (12-17) | Jueves | 4 | 27817 | 26.45 | 16.1 |
| 3 Tarde (12-17) | Viernes | 5 | 34572 | 26.69 | 17.0 |
| 3 Tarde (12-17) | Sabado | 6 | 30536 | 28.95 | 22.5 |
| 3 Tarde (12-17) | Domingo | 7 | 34470 | 27.78 | 17.8 |
| 4 Noche (18-23) | Lunes | 1 | 18808 | 24.70 | 14.9 |
| 4 Noche (18-23) | Martes | 2 | 16400 | 15.70 | 7.8 |
| 4 Noche (18-23) | Miercoles | 3 | 16823 | 23.57 | 15.2 |
| 4 Noche (18-23) | Jueves | 4 | 19455 | 33.98 | 23.4 |
| 4 Noche (18-23) | Viernes | 5 | 23914 | 31.43 | 21.1 |
| 4 Noche (18-23) | Sabado | 6 | 19530 | 33.64 | 27.5 |
| 4 Noche (18-23) | Domingo | 7 | 24177 | 33.78 | 24.1 |

---


**Hallazgos:** **Sí, existe un efecto acumulativo claro: los retrasos crecen de forma constante a lo largo del día** en todos los días de la semana, tanto en frecuencia como en duración promedio, debido a que las demoras matutinas se propagan en cadena hacia las rotaciones posteriores de las aeronaves.

* **Peores franjas horarias:** La **Noche (18-23)** es consistentemente la peor franja para volar, alcanzando tasas de retraso superiores al 31% entre jueves y domingo, seguida por la **Tarde (12-17)**. En contraste, la **Madrugada (0-5)** y la **Mañana (6-11)** ofrecen las operaciones más puntuales y los menores tiempos de espera.
* **Peores y mejores días de la semana:** El bloque crítico se concentra de **jueves a domingo**, destacando las noches de **jueves (33.98% de retrasos y 23.4 min promedio)**, **domingo (33.78% y 24.1 min)** y **sábado (33.64% y 27.5 min, el tiempo de demora más alto de toda la tabla)**. Por el contrario, el **martes** es el día más puntual en todas las franjas horarias (llegando a apenas 7.96% en madrugada y 9.67% en la mañana, con solo 2.5 min de demora promedio), acompañado de cerca por el **miércoles**.


### Q6. Causas del retraso

Técnica: `SUM() OVER ()` para la participación y `ROW_NUMBER()` para la causa dominante por aerolínea.

| causa | minutos | pct_del_total | puesto |
| :--- | :---: | :---: | :---: |
| Avion anterior | 3583293 | 42.07 | 1 |
| Aerolinea | 2735376 | 32.11 | 2 |
| Sistema nacional (NAS) | 1823287 | 21.41 | 3 |
| Clima | 357961 | 4.20 | 4 |
| Seguridad | 17710 | 0.21 | 5 |

---

**Hallazgos:** *(Nota: las causas registradas aplican exclusivamente a vuelos con retrasos de 15 minutos o más).*

* **Causa dominante:** El factor que más peso tiene en los minutos totales de demora es el **Avión anterior** con el **42.07%** (3,583,293 minutos), seguido por causas atribuibles directamente a la **Aerolínea** con el **32.11%** (2,735,376 minutos) y el **Sistema Nacional (NAS)** con el **21.41%** (1,823,287 minutos). Esto evidencia que casi tres cuartas partes (74.18%) de los retrasos graves se originan por problemas internos de operación y efectos cascada en las rotaciones de aeronaves, mientras que factores externos como el **Clima** (4.20%) y la **Seguridad** (0.21%) tienen un impacto marginal en el agregado.
* **Variación por aerolínea:** La tabla actual muestra el consolidado global del sistema y no desglosa los datos por compañía aérea *(si cuentas con la consulta desagregada por aerolínea, compártela para detallar cómo cambia el peso de cada causa según el operador).*

**Causa dominante por aerolínea:**

| codigo_aerolinea | causa | minutos | pct_de_la_aerolinea |
| :---: | :--- | :---: | :---: |
| 9E | Avion anterior | 53156 | 38.00 |
| AA | Avion anterior | 977981 | 51.35 |
| AS | Avion anterior | 96004 | 41.63 |
| B6 | Avion anterior | 228364 | 41.37 |
| DL | Aerolinea | 411974 | 45.99 |
| F9 | Avion anterior | 275272 | 55.87 |
| G4 | Avion anterior | 77973 | 34.40 |
| HA | Aerolinea | 20549 | 65.63 |
| MQ | Avion anterior | 116429 | 43.85 |
| NK | Sistema nacional (NAS) | 226294 | 51.14 |
| OH | Avion anterior | 98544 | 48.45 |
| OO | Aerolinea | 294819 | 45.50 |
| UA | Avion anterior | 320079 | 40.13 |
| WN | Avion anterior | 817692 | 52.26 |
| YX | Sistema nacional (NAS) | 41900 | 34.16 |


---

**Hallazgos:** *(Nota: las causas registradas aplican exclusivamente a vuelos con retrasos de 15 minutos o más).*

* **Causa dominante a nivel global:** El factor que más peso tiene en los minutos totales de demora es el **Avión anterior** con el **42.07%** (3,583,293 minutos), seguido por causas atribuibles directamente a la **Aerolínea** con el **32.11%** (2,735,376 minutos) y el **Sistema Nacional (NAS)** con el **21.41%** (1,823,287 minutos). Esto evidencia que casi tres cuartas partes (74.18%) de los retrasos graves se originan por problemas internos de operación y efectos cascada en las rotaciones de aeronaves, mientras que factores externos como el **Clima** (4.20%) y la **Seguridad** (0.21%) tienen un impacto marginal en el agregado.
* **Variación por aerolínea:** **Sí cambia según el operador**, aunque se mantiene el predominio de los factores operativos internos. El **Avión anterior** es la causa principal en **10 de las 15 aerolíneas**, superando el 50% de sus minutos de demora en compañías como **F9** (55.87%), **WN** (52.26%) y **AA** (51.35%). Sin embargo, existen dos excepciones claras:
  * **Predominio de causa "Aerolínea":** En **HA** (65.63%), **DL** (45.99%) y **OO** (45.50%), el mayor peso recae directamente en la gestión interna de la aerolínea.
  * **Predominio del "Sistema Nacional (NAS)":** Únicamente en **NK** (51.14%) y **YX** (34.16%) el principal detonante de sus retrasos graves proviene del control de tráfico aéreo y congestión del espacio aéreo.

### Q7. Cancelaciones por causa

Técnica: unión con el catálogo `codigo_cancelacion` y porcentaje con `SUM(COUNT(*)) OVER ()`.

| codigo | descripcion | vuelos_cancelados | pct_de_cancelaciones |
| :---: | :--- | :---: | :---: |
| B | Clima (weather) | 3475 | 67.87 |
| A | Aerolinea (carrier) | 1151 | 22.48 |
| C | Sistema Nacional de Aviacion (NAS) | 494 | 9.65 |

---

**Hallazgos:** A diferencia de los retrasos —donde predominan los factores operativos internos y el efecto cascada—, **las cancelaciones de vuelos están impulsadas principalmente por el Clima (código B)**, el cual concentra más de dos tercios del total con el **67.87%** (3,475 vuelos cancelados). 

En segundo lugar aparecen las causas atribuibles directamente a la **Aerolínea (código A)** con el **22.48%** (1,151 vuelos), seguidas por el **Sistema Nacional de Aviación / NAS (código C)** con apenas el **9.65%** (494 vuelos). Asimismo, destaca que no se registran cancelaciones por motivos de seguridad (código D), confirmando que la suspensión definitiva de vuelos responde mayoritariamente a condiciones meteorológicas adversas fuera del control de los operadores.

### Q8. Evolución diaria

Técnica: media móvil de 7 días (`AVG() OVER ... ROWS BETWEEN 6 PRECEDING`) y `LAG()` para el cambio contra el día anterior.

| fecha_vuelo | vuelos | pct_retraso | media_movil_7d | cambio_vs_dia_anterior | pct_cancelados |
| :---: | :---: | :---: | :---: | :---: | :---: |
| 2024-03-01 | 19157 | 17.40 | 17.40 | NULL | 0.42 |
| 2024-03-02 | 16492 | 23.57 | 20.49 | 6.17 | 1.18 |
| 2024-03-03 | 19079 | 27.73 | 22.90 | 4.16 | 1.02 |
| 2024-03-04 | 19085 | 14.60 | 20.83 | -13.13 | 0.23 |
| 2024-03-05 | 17603 | 12.80 | 19.22 | -1.80 | 0.14 |
| 2024-03-06 | 17967 | 13.81 | 18.32 | 1.01 | 0.06 |
| 2024-03-07 | 19830 | 22.25 | 18.88 | 8.44 | 1.89 |
| 2024-03-08 | 19882 | 25.66 | 20.06 | 3.41 | 0.68 |
| 2024-03-09 | 17374 | 30.13 | 21.00 | 4.47 | 4.34 |
| 2024-03-10 | 19623 | 29.32 | 21.22 | -0.81 | 1.44 |
| 2024-03-11 | 19977 | 19.06 | 21.86 | -10.26 | 0.28 |
| 2024-03-12 | 18541 | 9.88 | 21.44 | -9.18 | 0.13 |
| 2024-03-13 | 18804 | 12.96 | 21.32 | 3.08 | 0.32 |
| 2024-03-14 | 20107 | 26.06 | 21.87 | 13.10 | 5.29 |
| 2024-03-15 | 20120 | 30.36 | 22.54 | 4.30 | 1.19 |
| 2024-03-16 | 17720 | 23.16 | 21.54 | -7.20 | 0.89 |
| 2024-03-17 | 19828 | 23.06 | 20.65 | -0.10 | 0.33 |
| 2024-03-18 | 20102 | 21.56 | 21.01 | -1.50 | 0.17 |
| 2024-03-19 | 18604 | 10.39 | 21.08 | -11.17 | 0.10 |
| 2024-03-20 | 18862 | 13.26 | 21.12 | 2.87 | 0.12 |
| 2024-03-21 | 20130 | 17.54 | 19.90 | 4.28 | 0.37 |
| 2024-03-22 | 20132 | 25.66 | 19.23 | 8.12 | 0.60 |
| 2024-03-23 | 17718 | 29.73 | 20.17 | 4.07 | 1.65 |
| 2024-03-24 | 19802 | 25.08 | 20.46 | -4.65 | 1.63 |
| 2024-03-25 | 20096 | 20.62 | 20.33 | -4.46 | 0.42 |
| 2024-03-26 | 18601 | 17.94 | 21.40 | -2.68 | 0.15 |
| 2024-03-27 | 18863 | 25.84 | 23.20 | 7.90 | 0.95 |
| 2024-03-28 | 20129 | 26.67 | 24.51 | 0.83 | 0.21 |
| 2024-03-29 | 20134 | 17.45 | 23.33 | -9.22 | 0.22 |
| 2024-03-30 | 17714 | 16.16 | 21.39 | -1.29 | 0.20 |
| 2024-03-31 | 19691 | 16.17 | 20.12 | 0.01 | 0.30 |

---

**Hallazgos:** **Sí, se identifican jornadas atípicas marcadas tanto por picos abruptos de cancelaciones como por fluctuaciones drásticas en los retrasos**, las cuales coinciden con fines de semana y periodos de alta movilidad estacional en marzo de 2024 (temporada de *Spring Break* y cierre de mes por Semana Santa), sin que la serie diaria por sí sola permita confirmar la causa específica de cada evento:

* **Picos críticos de cancelaciones:** Destacan dos anomalías pronunciadas que se disparan muy por encima del comportamiento habitual del mes (que suele rondar entre 0.10% y 0.60%): el **jueves 14 de marzo**, que alcanza el máximo mensual con un **5.29%** de vuelos cancelados acompañado de un salto diario de **+13.10 puntos porcentuales** en retrasos (subiendo de 12.96% a 26.06%), y el **sábado 9 de marzo**, que registra el segundo pico más alto con un **4.34%** de cancelaciones y un **30.13%** de retrasos.
* **Días con mayor porcentaje de retrasos y contraste operativo:** Los índices de demora más elevados se concentraron el **viernes 15 de marzo (30.36%)**, el **sábado 9 (30.13%)** y el **sábado 23 (29.73%)**, todos vinculados al inicio de fines de semana de mediados de marzo. En el extremo opuesto, destacan martes excepcionalmente estables como el **12 de marzo (9.88% de retrasos y 0.13% de cancelaciones)** y el **19 de marzo (10.39% y 0.10%)**, además de recuperaciones bruscas tras los fines de semana como el **lunes 4 de marzo (-13.13 puntos respecto al domingo)** y el **lunes 11 (-10.26 puntos)**.
* **Tendencia en el cierre de mes (Semana Santa):** La media móvil de 7 días alcanza su punto máximo del mes hacia el **jueves 28 de marzo (24.51%)**, coincidiendo con el arranque del fin de semana largo de Pascua (29 al 31 de marzo), aunque durante esos tres últimos días los indicadores diarios lograron estabilizarse en niveles moderados (entre 16.16% y 17.45% de retrasos, y por debajo de 0.30% en cancelaciones).

### Q9. ¿Los aeropuertos grandes retrasan más?

Técnica: `NTILE(4)` sobre el volumen de salidas.

| cuartil_volumen | grupo | aeropuertos | salidas | pct_retraso_salida_prom | taxi_out_prom_min |
| :---: | :--- | :---: | :---: | :---: | :---: |
| 1 | Menor volumen | 83 | 4116 | 15.54 | 15.0 |
| 2 | Intermedio | 83 | 12155 | 15.54 | 16.8 |
| 3 | Intermedio | 83 | 50768 | 16.51 | 16.4 |
| 4 | Mayor volumen | 82 | 524728 | 19.55 | 16.2 |

---

**Hallazgos:**

* **Extrema concentración del tráfico aéreo:** El **cuartil 4 (Mayor volumen)**, compuesto por 82 aeropuertos, concentra **524,728 salidas**, lo que equivale al **88.67%** del total de operaciones registradas (591,767 salidas entre los 331 aeropuertos). En contraste, los 83 aeropuertos del **cuartil 1 (Menor volumen)** apenas suman 4,116 vuelos (0.70%).
* **Relación entre saturación y retrasos en salida:** El porcentaje promedio de retrasos en salida se mantiene idéntico en los dos primeros cuartiles (**15.54%**), sube ligeramente en el cuartil 3 (**16.51%**) y da un salto marcado en los aeropuertos de mayor volumen hasta alcanzar el **19.55%** (4.01 puntos porcentuales por encima de los grupos de menor tráfico).
* **Comportamiento del tiempo de rodaje (*taxi-out*):** El tiempo promedio en pista antes del despegue es menor en los aeropuertos pequeños (**15.0 minutos** en el cuartil 1), pero se estabiliza en torno a los **16.2 y 16.8 minutos** a partir del cuartil 2, sin mostrar un incremento proporcional al enorme volumen de vuelos del cuartil 4 (16.2 min). Esto sugiere que los grandes *hubs* cuentan con infraestructura de pistas más robusta para gestionar el rodaje, pero sufren sus mayores cuellos de botella en puerta o en la programación de salidas.

### Q10. Rutas más retrasadas

Técnica: `RANK()` y promedio de velocidad (atributo enriquecido).

| puesto | ruta | distancia | vuelos | pct_retraso_llegada | retraso_llegada_promedio_min | velocidad_promedio_mph |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| 1 | SNA -> SFO | 372 | 344 | 64.69 | 35.9 | 288 |
| 2 | SAN -> SFO | 447 | 517 | 52.95 | 27.9 | 333 |
| 3 | PHX -> SFO | 651 | 452 | 52.00 | 32.2 | 343 |
| 4 | LAX -> SFO | 337 | 938 | 51.93 | 28.0 | 302 |
| 5 | LAS -> SFO | 414 | 463 | 51.21 | 29.0 | 315 |
| 6 | DEN -> SFO | 967 | 450 | 51.01 | 27.8 | 401 |
| 7 | SEA -> SFO | 679 | 523 | 46.85 | 25.6 | 366 |
| 8 | SFO -> LAS | 414 | 464 | 46.83 | 31.9 | 337 |
| 9 | DFW -> SFO | 1464 | 331 | 43.38 | 21.8 | 400 |
| 10 | DFW -> MIA | 1121 | 420 | 43.21 | 33.7 | 477 |
| 11 | MCO -> DFW | 985 | 484 | 42.80 | 31.9 | 353 |
| 12 | MIA -> DFW | 1121 | 419 | 42.22 | 31.3 | 361 |
| 13 | DFW -> MCO | 985 | 484 | 41.56 | 34.5 | 456 |
| 14 | FLL -> ORD | 1182 | 318 | 40.06 | 38.5 | 389 |
| 15 | ORD -> SFO | 1846 | 352 | 37.57 | 16.3 | 411 |

---

**Hallazgos:**

* **Cuello de botella crítico con destino a San Francisco (SFO):** **SFO** domina de manera abrumadora las rutas más impuntuales, apareciendo en **10 de los 15 primeros puestos** (9 como destino y 1 como origen), incluidos **los 7 primeros lugares del ranking**. Destaca especialmente el corredor **Santa Ana -> San Francisco (SNA -> SFO)**, donde casi dos de cada tres vuelos llegan tarde (**64.69%**) con una demora promedio de **35.9 minutos**.
* **Vulnerabilidad en rutas cortas y alta frecuencia:** Los primeros cinco puestos corresponden a trayectos cortos de la costa oeste hacia SFO (entre 337 y 651 millas) con porcentajes de retraso superiores al 51%, sobresaliendo el puente aéreo **LAX -> SFO** por su altísimo volumen (**938 vuelos**, de los cuales el **51.93%** sufre retrasos) y sus bajas velocidades promedio (288 a 343 mph), propias de trayectos breves con mayor proporción de tiempo en ascenso/descenso y esperas en espacio aéreo congestionado.
* **Corredores bidireccionales de Dallas/Fort Worth (DFW):** El segundo gran foco de impuntualidad involucra a **DFW** en rutas bidireccionales hacia Florida: tanto los tramos **DFW <-> MIA** (43.21% y 42.22% de retrasos) como **DFW <-> MCO** (41.56% y 42.80%) registran demoras promedio superiores a los **31 minutos** en ambos sentidos, mientras que **FLL -> ORD** presenta el tiempo de retraso promedio más alto de toda la lista con **38.5 minutos**.

### Q11. Propagación del retraso (mismo avión, mismo día)

Técnica: `LAG()` con `PARTITION BY matricula, fecha_vuelo`. Compara el retraso de llegada del vuelo anterior con el de salida del siguiente, solo si este sale del aeropuerto donde aterrizó el anterior.

| llegada_del_vuelo_anterior | vuelos_siguientes | retraso_salida_promedio_min | pct_retraso_salida |
| :--- | :---: | :---: | :---: |
| 1 Llego antes de lo programado | 280617 | 2.5 | 9.89 |
| 2 Llego a tiempo (0-14) | 75473 | 9.6 | 20.19 |
| 3 Retraso 15-59 min | 54882 | 30.4 | 67.30 |
| 4 Retraso 60+ min | 24272 | 101.1 | 89.16 |

---

**Hallazgos:** **Sí, existe una fuerte asociación directa que muestra cómo los retrasos se propagan en cadena a lo largo del día** a medida que empeora la puntualidad de llegada del vuelo anterior *(si bien este comportamiento refleja una clara correlación operativa en la rotación de aeronaves, no constituye por sí solo una prueba estricta de causalidad)*:

* **Efecto cascada en la probabilidad de demora:** Cuando el avión anterior aterriza antes de lo programado, apenas el **9.89%** de los vuelos siguientes sufre retrasos en su salida. Este porcentaje se duplica al **20.19%** si el vuelo previo llega dentro del margen normal (0-14 min), pero se dispara abruptamente al **67.30%** cuando el vuelo anterior acumula entre 15 y 59 minutos de demora, y alcanza el **89.16%** cuando el retraso previo es de 60 minutos o más.
* **Amplificación de la severidad del retraso:** El tiempo promedio de espera en salida crece de forma exponencial según el estado de llegada previo: pasa de apenas **2.5 minutos** (llegada anticipada) y **9.6 minutos** (a tiempo), a **30.4 minutos** (retraso previo de 15-59 min) y escala hasta los **101.1 minutos** cuando el vuelo anterior llega con más de una hora de retraso, evidenciando una incapacidad operativa para absorber demoras severas durante el tiempo de escala (*turnaround*).

### Q12. Cancelaciones por estado de origen

Técnica: `RANK()` y diferencia contra la tasa nacional con `SUM() OVER ()`.

| puesto | estado_origen | vuelos | cancelados | pct_cancelados | dif_vs_nacional |
| :---: | :---: | :---: | :---: | :---: | :---: |
| 1 | ND | 1479 | 39 | 2.64 | 1.78 |
| 2 | CO | 29140 | 691 | 2.37 | 1.51 |
| 3 | KS | 1122 | 21 | 1.87 | 1.01 |
| 4 | FL | 62907 | 944 | 1.50 | 0.64 |
| 5 | AK | 2747 | 39 | 1.42 | 0.56 |
| 5 | PR | 3389 | 48 | 1.42 | 0.56 |
| 7 | TX | 62103 | 750 | 1.21 | 0.35 |
| 8 | AR | 2176 | 24 | 1.10 | 0.24 |
| 9 | MS | 1006 | 11 | 1.09 | 0.23 |
| 10 | MN | 10808 | 115 | 1.06 | 0.20 |
| 11 | LA | 5933 | 61 | 1.03 | 0.17 |
| 12 | NV | 17785 | 179 | 1.01 | 0.15 |
| 13 | OK | 3237 | 32 | 0.99 | 0.13 |
| 14 | ID | 2386 | 21 | 0.88 | 0.02 |
| 15 | RI | 1086 | 9 | 0.83 | -0.03 |

---

**Hallazgos:**

* **Estados con mayor tasa relativa de cancelación:** **Dakota del Norte (ND)** encabeza el ranking con un **2.64%** de vuelos cancelados (+1.78 puntos porcentuales por encima del promedio nacional), seguido por **Colorado (CO)** con un **2.37%** (+1.51 puntos) y **Kansas (KS)** con un **1.87%** (+1.01 puntos). Cabe destacar que tanto ND como KS operan con volúmenes reducidos (1,479 y 1,122 vuelos respectivamente), por lo que pocas decenas de cancelaciones elevan drásticamente su porcentaje.
* **Impacto en términos absolutos vs. porcentuales:** Aunque ocupan el cuarto y séptimo puesto en tasa relativa, **Florida (FL)** y **Texas (TX)** concentran el mayor volumen real de afectación operativa: Florida suma **944 vuelos cancelados** (1.50%) y Texas **750** (1.21%), seguidos por **Colorado (CO)** con **691 cancelaciones**, que combina tanto un alto volumen de operaciones (29,140 salidas) como una de las tasas más críticas del país.
* **Umbral respecto al promedio nacional:** De acuerdo con la columna de diferencia (`dif_vs_nacional`), la media nacional de cancelaciones se ubica en torno al **0.86%**, por lo que **14 de los 15 estados** del listado superan dicho promedio, siendo **Rhode Island (RI - 0.83%)** el único que se sitúa ligeramente por debajo (-0.03 puntos).

## 4. Conclusiones

* **La puntualidad depende tanto del operador como del aeropuerto de conexión:** Mientras aerolíneas regionales y enfocadas como **YX** (8.75% de retrasos) y **9E** (12.13%) lideran la eficiencia operativa, aerolíneas de bajo costo y gran escala como **F9** (31.68%) y **B6** (30.42%) sufren los mayores índices de demora. No obstante, el análisis por aeropuerto demuestra que terminales saturadas como **Fort Lauderdale (FLL)**, **Miami (MIA)**, **San Francisco (SFO)** y **Dallas/Fort Worth (DFW)** generan cuellos de botella transversales que afectan incluso a las aerolíneas más puntuales.
* **Los retrasos se propagan en cadena a lo largo del día ("efecto dominó"):** Casi tres cuartas partes de los minutos de retrasos graves (15+ minutos) responden a causas internas: el **Avión anterior (42.07%)** y la propia **Aerolínea (32.11%)**. Cuando una aeronave acumula un retraso previo superior a los 60 minutos, la probabilidad de que su siguiente vuelo salga tarde escala al **89.16%** (con una espera promedio de **101.1 minutos**), explicando por qué la **Noche (18-23)** y los cierres de semana (**jueves a domingo**) concentran los peores indicadores.
* **Diferencia estructural entre retrasos y cancelaciones:** Mientras que las demoras son un fenómeno principalmente operativo y de programación (agudizado en los 82 aeropuertos del cuartil de mayor volumen, que concentran el **88.67%** de los vuelos y alcanzan un **19.55%** de retraso promedio), las cancelaciones definitivas obedecen mayoritariamente a factores externos, siendo el **Clima (67.87%)** el principal detonante. Esto se refleja en picos puntuales como el **14 de marzo (5.29% de cancelaciones)** y en estados con alta exposición meteorológica o gran volumen de tráfico como **Colorado (CO)**, **Florida (FL)** y **Texas (TX)**.
* **Recomendaciones operativas y para el pasajero:** Para minimizar el riesgo de interrupciones, resulta óptimo programar vuelos en las franjas de **Madrugada (0-5)** o **Mañana (6-11)** y priorizar los días **martes y miércoles** (cuando los retrasos bajan a niveles mínimos de entre 6.31% y 11.04%). A nivel de gestión aeroportuaria y de flotas, el mayor margen de mejora radica en aumentar los tiempos de holgura (*turnaround*) en los principales *hubs* (especialmente en rutas hacia **SFO** y **DFW**) para contener el efecto cascada de las rotaciones de aeronaves[cite: 1, 3, 4, 6, 8, 10, 11, 12, 14, 15, 17, 19].

## 5. Limitaciones

- Solo se analiza **un mes** (marzo de 2024): no hay estacionalidad ni comparación entre años.
- Los datos de causas de retraso son **autorreportados** por las aerolíneas.
- Los resultados muestran **asociaciones**; no prueban causalidad.
- Los rankings tienen un volumen mínimo, por lo que aeropuertos y rutas pequeños quedan fuera.
