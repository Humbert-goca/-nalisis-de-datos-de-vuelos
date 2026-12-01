# Etapa 5: API REST con FastAPI

API que realiza operaciones **CRUD** (crear, leer, actualizar, borrar) sobre las 9 tablas del esquema normalizado. Todo el acceso a datos es **SQL puro** con `psycopg2` (sin ORM): las consultas se construyen en `app/crud.py` con parámetros enlazados, por lo que no hay inyección SQL.

## 1. Estructura

```
.
├── app/
│   ├── main.py       # aplicación FastAPI y registro de las rutas
│   ├── crud.py       # fábrica de rutas CRUD (SQL con psycopg2)
│   ├── schemas.py    # modelos Pydantic de las 9 tablas
│   └── db.py         # conexión a PostgreSQL y traducción de errores a HTTP
├── sql/10_api_preparacion.sql
├── tests/probar_api.py
└── requirements.txt
```

## 2. Configuración del entorno

Requisitos: haber completado las etapas 2 y 3 (esquema `normalizado` cargado), el contenedor de PostgreSQL encendido y Python 3.10 o superior. Los comandos son para **PowerShell (Windows)**, ejecutados desde la carpeta raíz del proyecto.

### 2.1. Preparar la base (una sola vez)

Ejecuta `sql/10_api_preparacion.sql` en DBeaver (Alt+X) sobre `vuelos_db`. Hace dos ajustes al esquema:

- Agrega una secuencia a `vuelo.vuelo_id`, para crear vuelos nuevos sin indicar el id.
- Hace que `desvio` y `desvio_aterrizaje` se borren en cascada al borrar un vuelo.

Si vuelves a ejecutar `05_esquema_normalizado.sql` (que recrea el esquema), hay que correr este script otra vez después de cargar los datos.

### 2.2. Entorno virtual e instalación

```powershell
py -m venv .venv
.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
```

Si PowerShell bloquea la activación: `Set-ExecutionPolicy -Scope Process Bypass`. Si `py` abre un Python sin `pip`, usa la ruta completa de tu Python de Windows, como en la etapa 2.

### 2.3. Conexión a la base

La API lee las mismas variables de entorno que el script de carga. Los valores por defecto ya son los de nuestra base, así que solo hace falta definirlas si cambian:

| Variable | Valor por defecto |
|---|---|
| `PGHOST` | `localhost` |
| `PGPORT` | `5435` |
| `PGDATABASE` | `vuelos_db` |
| `PGUSER` | `admin_user` |
| `PGPASSWORD` | `admin_pass` |

```powershell
$env:PGPORT = "5435"      # ejemplo: solo si tu puerto es otro
```

## 3. Ejecutar el servicio

```powershell
python -m uvicorn app.main:app --reload
```

Debe mostrar `Uvicorn running on http://127.0.0.1:8000`. Abre en el navegador:

- **<http://127.0.0.1:8000/docs>**: documentación interactiva (Swagger). Desde ahí se puede probar cada endpoint con el botón *Try it out*.
- <http://127.0.0.1:8000/>: comprobación rápida; responde `{"estado": "ok", "vuelos": 591767}`.

Si al arrancar sale un error de conexión, el mensaje trae el motivo real (contenedor apagado, puerto o contraseña incorrectos).

## 4. Endpoints

Cada tabla tiene las mismas cinco operaciones:

| Método | Ruta | Acción | Respuesta |
|---|---|---|---|
| `POST` | `/{recurso}` | Crear un registro | 201 |
| `GET` | `/{recurso}` | Listar (con `limite`, `desplazamiento` y filtros) | 200 |
| `GET` | `/{recurso}/{llave}` | Obtener uno | 200 / 404 |
| `PUT` o `PATCH` | `/{recurso}/{llave}` | Actualizar solo los campos enviados | 200 / 404 |
| `DELETE` | `/{recurso}/{llave}` | Eliminar | 204 / 404 |

| Recurso | Tabla | Llave en la ruta | Filtros del listado |
|---|---|---|---|
| `/estados` | `estado` | `{estado_abr}` | — |
| `/aeropuertos` | `aeropuerto` | `{aeropuerto_id}` | `estado_abr`, `codigo_iata` |
| `/aerolineas` | `aerolinea` | `{codigo_aerolinea}` | — |
| `/aviones` | `avion` | `{matricula}` | — |
| `/codigos-cancelacion` | `codigo_cancelacion` | `{codigo}` | — |
| `/rutas` | `ruta` | `{origen_id}/{destino_id}` | `origen_id`, `destino_id` |
| `/vuelos` | `vuelo` | `{vuelo_id}` | `codigo_aerolinea`, `origen_id`, `destino_id`, `matricula`, `cancelado`, `desviado`, `fecha_vuelo`, `fecha_desde`, `fecha_hasta` |
| `/desvios` | `desvio` | `{vuelo_id}` | — |
| `/desvio-aterrizajes` | `desvio_aterrizaje` | `{vuelo_id}/{numero}` | `vuelo_id`, `aeropuerto_id` |

Notas:
- El listado devuelve hasta 50 registros por defecto (`limite` máximo 1000); usa `desplazamiento` para paginar.
- En `POST /vuelos` el `vuelo_id` es opcional: si no se envía, la base lo asigna.
- Los nombres de los campos son los de las columnas de cada tabla (ver el esquema de la etapa 3 o el apartado *Schemas* de `/docs`).

### Códigos de error

| Código | Cuándo |
|---|---|
| 400 | `PUT`/`PATCH` sin ningún campo |
| 404 | el registro no existe |
| 409 | llave duplicada, llave foránea inexistente, o borrar algo que otras tablas usan |
| 422 | dato inválido (tipo incorrecto, campo obligatorio faltante, valor fuera de rango como `numero` fuera de 1 a 5) |

## 5. Ejemplos de consumo

Con PowerShell (`Invoke-RestMethod`):

```powershell
# Listar aerolíneas
Invoke-RestMethod http://127.0.0.1:8000/aerolineas

# Vuelos de American Airlines del 1 al 7 de marzo, primeros 5
Invoke-RestMethod "http://127.0.0.1:8000/vuelos?codigo_aerolinea=AA&fecha_desde=2024-03-01&fecha_hasta=2024-03-07&limite=5"

# Crear un avión
Invoke-RestMethod -Method Post http://127.0.0.1:8000/aviones `
  -ContentType "application/json" -Body '{"matricula": "N123TEST"}'

# Actualizar una aerolínea (solo el campo enviado)
Invoke-RestMethod -Method Patch http://127.0.0.1:8000/aerolineas/AA `
  -ContentType "application/json" -Body '{"codigo_iata": "AA"}'

# Obtener una ruta (llave compuesta)
Invoke-RestMethod http://127.0.0.1:8000/rutas/12478/12892

# Eliminar el avión creado
Invoke-RestMethod -Method Delete http://127.0.0.1:8000/aviones/N123TEST
```

Con `curl.exe` (Windows) o `curl` (Linux/macOS):

```bash
curl http://127.0.0.1:8000/aerolineas/AA
curl -X POST http://127.0.0.1:8000/aviones -H "Content-Type: application/json" -d '{"matricula":"N123TEST"}'
curl -X DELETE http://127.0.0.1:8000/aviones/N123TEST
```

Crear un vuelo (sin `vuelo_id`) con la llave de ruta ya existente:

```json
POST /vuelos
{
  "fecha_vuelo": "2024-03-15",
  "codigo_aerolinea": "AA",
  "numero_vuelo": 1234,
  "origen_id": 12478,
  "destino_id": 12892,
  "crs_dep_time": "0830",
  "dep_delay": 20,
  "arr_delay": 25,
  "cancelado": 0,
  "desviado": 0
}
```

(Los `origen_id` y `destino_id` deben formar una ruta que ya exista en `/rutas`; si no, la API responde 409.)

## 6. Prueba automática

`tests/probar_api.py` recorre el CRUD de las 9 tablas con datos temporales (crea, consulta, actualiza, prueba errores y borra todo al terminar), sin tocar los vuelos reales:

```powershell
python tests\probar_api.py
```

Cada línea debe empezar con `OK` y el final debe decir `Fallos: 0`.

## 7. Decisiones de diseño

- **Una fábrica de rutas** (`crud_router`) genera las cinco operaciones de cada tabla a partir de su llave primaria, para no repetir código y mantener el comportamiento uniforme.
- **SQL con parámetros enlazados** (`psycopg2.sql`): los nombres de tabla y columna salen del código, nunca del usuario; los valores van como parámetros.
- **Errores de PostgreSQL traducidos a HTTP** (409 y 422) en `db.py`, para que quien consume la API reciba mensajes claros.
- **Transacciones:** cada petición hace commit si termina bien y rollback si falla.
- **Sin autenticación:** es un proyecto académico con una base local. En un entorno real habría que agregarla y no exponer las credenciales.
