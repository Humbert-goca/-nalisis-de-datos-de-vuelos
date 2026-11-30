# Etapa 4: Análisis de resultados

> Copia este contenido en el `README.md` del repositorio. Ejecuta las consultas, pega los resultados donde dice **[COMPLETAR]** y escribe tus hallazgos con lo que realmente salga (las notas en cursiva son pistas de qué observar, no conclusiones).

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

Para cada consulta: pega la tabla (en DBeaver, clic derecho → **Advanced Copy** → formato Markdown), deja una línea en blanco antes de la tabla y escribe un párrafo de hallazgos.

### Q1. Panorama general

Pregunta: ¿cómo estuvo el mes en conjunto?

**[COMPLETAR: tabla]**

**Hallazgos:** **[COMPLETAR]** *(Observa: % de cancelados y desviados, % de vuelos con retraso de llegada y diferencia entre promedio y mediana, que indica si unos pocos retrasos muy largos jalan el promedio.)*

### Q2. Ranking de aerolíneas por puntualidad

Técnica: `RANK()` y `AVG() OVER ()`.

**[COMPLETAR: tabla]**

**Hallazgos:** **[COMPLETAR]** *(¿Qué aerolíneas están mejor y peor? ¿La más puntual es también la que menos cancela, o hay una relación inversa?)*

### Q3. Aeropuertos con más retraso en la salida

Técnica: `RANK()` sobre una tasa calculada, filtro de volumen mínimo.

**[COMPLETAR: tabla]**

**Hallazgos:** **[COMPLETAR]**

### Q4. Los 3 aeropuertos más retrasados de cada aerolínea

Técnica: `ROW_NUMBER() OVER (PARTITION BY ...)`.

**[COMPLETAR: tabla]**

**Hallazgos:** **[COMPLETAR]** *(¿Se repiten los mismos aeropuertos entre aerolíneas? Si sí, el retraso parece ser del aeropuerto y no de la aerolínea.)*

### Q5. Día de la semana, franja y hora

Técnica: agrupamiento por atributos enriquecidos y promedio móvil de 3 horas (`AVG() OVER ... ROWS BETWEEN`).

**[COMPLETAR: tabla por franja y día, y tabla por hora]**

**Hallazgos:** **[COMPLETAR]** *(¿El retraso crece a lo largo del día? ¿Qué días o franjas son peores?)*

### Q6. Causas del retraso

Técnica: `SUM() OVER ()` para la participación y `ROW_NUMBER()` para la causa dominante por aerolínea.

**[COMPLETAR: tabla de causas y tabla de causa dominante por aerolínea]**

**Hallazgos:** **[COMPLETAR]** *(Las causas solo existen en retrasos de 15 minutos o más; esto aplica solo a esos vuelos. ¿Qué causa pesa más? ¿Cambia por aerolínea?)*

### Q7. Cancelaciones por causa

Técnica: unión con el catálogo `codigo_cancelacion` y porcentaje con `SUM(COUNT(*)) OVER ()`.

**[COMPLETAR: tabla]**

**Hallazgos:** **[COMPLETAR]**

### Q8. Evolución diaria

Técnica: media móvil de 7 días (`AVG() OVER ... ROWS BETWEEN 6 PRECEDING`) y `LAG()` para el cambio contra el día anterior.

**[COMPLETAR: tabla o gráfica; son ~31 filas]**

**Hallazgos:** **[COMPLETAR]** *(¿Hay días atípicos? Busca picos de cancelaciones y relaciónalos con fechas o eventos, sin afirmar causas que los datos no prueban.)*

### Q9. ¿Los aeropuertos grandes retrasan más?

Técnica: `NTILE(4)` sobre el volumen de salidas.

**[COMPLETAR: tabla]**

**Hallazgos:** **[COMPLETAR]**

### Q10. Rutas más retrasadas

Técnica: `RANK()` y promedio de velocidad (atributo enriquecido).

**[COMPLETAR: tabla]**

**Hallazgos:** **[COMPLETAR]**

### Q11. Propagación del retraso (mismo avión, mismo día)

Técnica: `LAG()` con `PARTITION BY matricula, fecha_vuelo`. Compara el retraso de llegada del vuelo anterior con el de salida del siguiente, solo si este sale del aeropuerto donde aterrizó el anterior.

**[COMPLETAR: tabla]**

**Hallazgos:** **[COMPLETAR]** *(Si el retraso de salida crece cuando el vuelo anterior llegó tarde, el retraso se propaga a lo largo del día. Es una asociación, no prueba de causa.)*

### Q12. Cancelaciones por estado de origen

Técnica: `RANK()` y diferencia contra la tasa nacional con `SUM() OVER ()`.

**[COMPLETAR: tabla]**

**Hallazgos:** **[COMPLETAR]**

## 4. Conclusiones

**[COMPLETAR]** En 4 o 5 puntos: qué patrones fueron más claros y qué responde el análisis a las preguntas de la etapa 1.

## 5. Limitaciones

- Solo se analiza **un mes** (marzo de 2024): no hay estacionalidad ni comparación entre años.
- Los datos de causas de retraso son **autorreportados** por las aerolíneas.
- Los resultados muestran **asociaciones**; no prueban causalidad.
- Los rankings tienen un volumen mínimo, por lo que aeropuertos y rutas pequeños quedan fuera.
