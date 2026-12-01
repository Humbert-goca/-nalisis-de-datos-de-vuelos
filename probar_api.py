"""
Prueba de humo de la API: recorre el CRUD de las 9 tablas con datos nuevos y
los borra al terminar. Uso (con la API configurada por variables PG*):

    python tests/probar_api.py
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from fastapi.testclient import TestClient  # noqa: E402

from app.main import app  # noqa: E402


def comprobar(cond, texto):
    print(("OK   " if cond else "FALLA"), texto)
    if not cond:
        comprobar.fallos += 1


comprobar.fallos = 0

with TestClient(app) as c:
    # --- tablas simples: crear, leer, listar, actualizar, borrar
    casos = [
        ("/estados", {"estado_abr": "ZZ", "fips_estado": 99, "nombre_estado": "Estado Prueba", "wac": 99},
         "/ZZ", {"nombre_estado": "Estado Prueba 2"}),
        ("/aerolineas", {"codigo_aerolinea": "ZZ", "dot_id": 99999, "codigo_iata": "ZZ"},
         "/ZZ", {"codigo_iata": "Z2"}),
        ("/aviones", {"matricula": "N999ZZ"}, "/N999ZZ", None),
        ("/codigos-cancelacion", {"codigo": "Z", "descripcion": "Prueba"}, "/Z", {"descripcion": "Prueba 2"}),
    ]
    for base, cuerpo, ruta, cambio in casos:
        r = c.post(base, json=cuerpo)
        comprobar(r.status_code == 201, f"POST {base}")
        comprobar(c.post(base, json=cuerpo).status_code == 409, f"POST {base} duplicado -> 409")
        comprobar(c.get(base + ruta).status_code == 200, f"GET {base}{ruta}")
        comprobar(len(c.get(base + "?limite=2").json()) <= 2, f"GET {base}?limite=2")
        if cambio:
            r = c.put(base + ruta, json=cambio)
            comprobar(r.status_code == 200 and all(r.json()[k] == v for k, v in cambio.items()),
                      f"PUT {base}{ruta}")
        comprobar(c.get(base + "/NO_EXISTE_999").status_code in (404, 422), f"GET inexistente en {base}")

    # --- aeropuertos y ruta (llave compuesta)
    comprobar(c.post("/aeropuertos", json={"aeropuerto_id": 99991, "codigo_iata": "ZZ1", "estado_abr": "ZZ"}).status_code == 201, "POST /aeropuertos")
    comprobar(c.post("/aeropuertos", json={"aeropuerto_id": 99992, "codigo_iata": "ZZ2", "estado_abr": "ZZ"}).status_code == 201, "POST /aeropuertos (2)")
    comprobar(c.post("/aeropuertos", json={"aeropuerto_id": 99993, "codigo_iata": "ZZ3", "estado_abr": "NOEXISTE"}).status_code == 409, "FK invalida -> 409")
    comprobar(c.get("/aeropuertos?estado_abr=ZZ").json().__len__() == 2, "filtro ?estado_abr=ZZ")
    comprobar(c.post("/rutas", json={"origen_id": 99991, "destino_id": 99992, "distancia": 400}).status_code == 201, "POST /rutas")
    comprobar(c.get("/rutas/99991/99992").json()["distancia"] == 400, "GET /rutas/{o}/{d}")
    comprobar(c.put("/rutas/99991/99992", json={"distancia": 450}).json()["distancia"] == 450, "PUT /rutas/{o}/{d}")

    # --- vuelo sin vuelo_id (lo asigna la base)
    vuelo = {"fecha_vuelo": "2024-03-15", "codigo_aerolinea": "ZZ", "numero_vuelo": 1234,
             "matricula": "N999ZZ", "origen_id": 99991, "destino_id": 99992,
             "crs_dep_time": "0830", "dep_delay": 20, "arr_delay": 25, "cancelado": 0, "desviado": 0}
    r = c.post("/vuelos", json=vuelo)
    comprobar(r.status_code == 201 and r.json()["vuelo_id"] is not None, "POST /vuelos (id automatico)")
    vid = r.json()["vuelo_id"]
    comprobar(c.get("/vuelos?codigo_aerolinea=ZZ&fecha_desde=2024-03-01&fecha_hasta=2024-03-31").json().__len__() == 1,
              "GET /vuelos con filtros y rango de fechas")
    comprobar(c.patch(f"/vuelos/{vid}", json={"dep_delay": 5}).json()["dep_delay"] == 5, "PATCH /vuelos/{id}")
    comprobar(c.patch(f"/vuelos/{vid}", json={}).status_code == 400, "PATCH sin campos -> 400")
    comprobar(c.post("/vuelos", json={**vuelo, "origen_id": 99992, "destino_id": 99991}).status_code == 409,
              "vuelo con ruta inexistente -> 409")
    comprobar(c.post("/vuelos", json={**vuelo, "cancelado": "x"}).status_code == 422, "tipo invalido -> 422")

    # --- desvio y aterrizajes
    comprobar(c.post("/desvios", json={"vuelo_id": vid, "aterrizajes": 1, "llego_a_destino": 1}).status_code == 201, "POST /desvios")
    comprobar(c.post("/desvio-aterrizajes", json={"vuelo_id": vid, "numero": 1, "aeropuerto_id": 99992, "wheels_on": "0915"}).status_code == 201, "POST /desvio-aterrizajes")
    comprobar(c.post("/desvio-aterrizajes", json={"vuelo_id": vid, "numero": 9, "aeropuerto_id": 99992}).status_code == 422, "numero fuera de 1..5 -> 422")
    comprobar(c.get(f"/desvio-aterrizajes/{vid}/1").json()["wheels_on"] == "0915", "GET /desvio-aterrizajes/{v}/{n}")

    # --- borrado: restricciones y cascada
    comprobar(c.delete("/aeropuertos/99991").status_code == 409, "borrar aeropuerto en uso -> 409")
    comprobar(c.delete(f"/vuelos/{vid}").status_code == 204, "DELETE /vuelos (cascada a desvio)")
    comprobar(c.get(f"/desvios/{vid}").status_code == 404, "desvio borrado en cascada")
    comprobar(c.delete("/rutas/99991/99992").status_code == 204, "DELETE /rutas")
    for ruta in ("/aeropuertos/99991", "/aeropuertos/99992", "/aviones/N999ZZ", "/aerolineas/ZZ",
                 "/codigos-cancelacion/Z", "/estados/ZZ"):
        comprobar(c.delete(ruta).status_code == 204, f"DELETE {ruta}")
    comprobar(c.delete("/estados/ZZ").status_code == 404, "DELETE repetido -> 404")

print("\nFallos:", comprobar.fallos)
sys.exit(1 if comprobar.fallos else 0)
