"""API REST (FastAPI) con CRUD sobre el esquema normalizado de vuelos."""
from contextlib import asynccontextmanager

from fastapi import FastAPI

from . import db, schemas
from .crud import crud_router


@asynccontextmanager
async def ciclo_de_vida(app: FastAPI):
    db.iniciar_pool()
    yield
    db.cerrar_pool()


app = FastAPI(
    title="API de vuelos (BTS)",
    description="CRUD sobre las tablas del esquema normalizado `normalizado` "
                "(retrasos y cancelaciones de vuelos en EE. UU.).",
    version="1.0.0",
    lifespan=ciclo_de_vida,
)


@app.get("/", tags=["estado"], summary="Comprobar que la API y la base responden")
def inicio():
    with db.cursor() as cur:
        cur.execute("SELECT count(*) AS vuelos FROM vuelo")
        return {"estado": "ok", **cur.fetchone()}


app.include_router(crud_router(
    prefijo="/estados", tabla="estado", modelo=schemas.Estado,
    pk={"estado_abr": str}))
app.include_router(crud_router(
    prefijo="/aeropuertos", tabla="aeropuerto", modelo=schemas.Aeropuerto,
    pk={"aeropuerto_id": int}, filtros=("estado_abr", "codigo_iata")))
app.include_router(crud_router(
    prefijo="/aerolineas", tabla="aerolinea", modelo=schemas.Aerolinea,
    pk={"codigo_aerolinea": str}))
app.include_router(crud_router(
    prefijo="/aviones", tabla="avion", modelo=schemas.Avion,
    pk={"matricula": str}))
app.include_router(crud_router(
    prefijo="/codigos-cancelacion", tabla="codigo_cancelacion",
    modelo=schemas.CodigoCancelacion, pk={"codigo": str}))
app.include_router(crud_router(
    prefijo="/rutas", tabla="ruta", modelo=schemas.Ruta,
    pk={"origen_id": int, "destino_id": int}, filtros=("origen_id", "destino_id")))
app.include_router(crud_router(
    prefijo="/vuelos", tabla="vuelo", modelo=schemas.Vuelo,
    pk={"vuelo_id": int}, pk_automatica=True,
    filtros=("codigo_aerolinea", "origen_id", "destino_id", "matricula",
             "cancelado", "desviado", "fecha_vuelo"),
    rangos={"fecha_desde": ("fecha_vuelo", ">="), "fecha_hasta": ("fecha_vuelo", "<=")}))
app.include_router(crud_router(
    prefijo="/desvios", tabla="desvio", modelo=schemas.Desvio,
    pk={"vuelo_id": int}))
app.include_router(crud_router(
    prefijo="/desvio-aterrizajes", tabla="desvio_aterrizaje",
    modelo=schemas.DesvioAterrizaje, pk={"vuelo_id": int, "numero": int},
    filtros=("vuelo_id", "aeropuerto_id")))
