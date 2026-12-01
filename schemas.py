"""Modelos Pydantic de las 9 tablas del esquema normalizado."""
from datetime import date
from typing import Optional, Type

from pydantic import BaseModel, create_model


class Estado(BaseModel):
    estado_abr: str
    fips_estado: Optional[int] = None
    nombre_estado: str
    wac: Optional[int] = None


class Aeropuerto(BaseModel):
    aeropuerto_id: int
    codigo_iata: str
    aeropuerto_seq_id: Optional[int] = None
    ciudad_mercado_id: Optional[int] = None
    nombre_ciudad: Optional[str] = None
    estado_abr: Optional[str] = None


class Aerolinea(BaseModel):
    codigo_aerolinea: str
    dot_id: int
    codigo_iata: Optional[str] = None


class Avion(BaseModel):
    matricula: str


class CodigoCancelacion(BaseModel):
    codigo: str
    descripcion: Optional[str] = None


class Ruta(BaseModel):
    origen_id: int
    destino_id: int
    distancia: int


class Vuelo(BaseModel):
    vuelo_id: Optional[int] = None          # lo asigna la base si no se envia
    fecha_vuelo: date
    codigo_aerolinea: str
    numero_vuelo: Optional[int] = None
    matricula: Optional[str] = None
    origen_id: int
    destino_id: int
    crs_dep_time: Optional[str] = None
    dep_time: Optional[str] = None
    dep_delay: Optional[int] = None
    taxi_out: Optional[int] = None
    wheels_off: Optional[str] = None
    wheels_on: Optional[str] = None
    taxi_in: Optional[int] = None
    crs_arr_time: Optional[str] = None
    arr_time: Optional[str] = None
    arr_delay: Optional[int] = None
    cancelado: int
    codigo_cancelacion: Optional[str] = None
    desviado: int
    crs_elapsed_time: Optional[int] = None
    actual_elapsed_time: Optional[int] = None
    air_time: Optional[int] = None
    carrier_delay: Optional[int] = None
    weather_delay: Optional[int] = None
    nas_delay: Optional[int] = None
    security_delay: Optional[int] = None
    late_aircraft_delay: Optional[int] = None
    first_dep_time: Optional[str] = None
    total_add_g_time: Optional[int] = None
    longest_add_g_time: Optional[int] = None


class Desvio(BaseModel):
    vuelo_id: int
    aterrizajes: Optional[int] = None
    llego_a_destino: Optional[int] = None
    tiempo_total_minutos: Optional[int] = None
    retraso_llegada: Optional[int] = None
    distancia: Optional[int] = None


class DesvioAterrizaje(BaseModel):
    vuelo_id: int
    numero: int
    aeropuerto_id: int
    wheels_on: Optional[str] = None
    total_g_time: Optional[int] = None
    longest_g_time: Optional[int] = None
    wheels_off: Optional[str] = None
    matricula: Optional[str] = None


def modelo_actualizacion(modelo: Type[BaseModel], pk: tuple) -> Type[BaseModel]:
    """Mismo modelo sin la llave primaria y con todos los campos opcionales."""
    campos = {
        nombre: (Optional[info.annotation], None)
        for nombre, info in modelo.model_fields.items()
        if nombre not in pk
    }
    return create_model(f"{modelo.__name__}Actualizar", **campos)
