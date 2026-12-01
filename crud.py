"""Fabrica de routers CRUD en SQL puro (psycopg2), una por tabla."""
import inspect
from typing import Optional, Type

import psycopg2
from fastapi import APIRouter, HTTPException, Query, Response
from psycopg2 import sql
from pydantic import BaseModel

from .db import cursor, error_http
from .schemas import modelo_actualizacion


def crud_router(*, prefijo: str, tabla: str, modelo: Type[BaseModel],
                pk: dict, filtros: tuple = (), rangos: dict | None = None,
                pk_automatica: bool = False) -> APIRouter:
    """
    pk:      {columna: tipo} de la llave primaria (una o varias columnas).
    filtros: columnas que se pueden filtrar por igualdad en el listado.
    rangos:  {parametro: (columna, operador)} para filtros >= o <=.
    pk_automatica: la base genera la llave si no se envia (vuelo_id).
    """
    rangos = rangos or {}
    cols_pk = tuple(pk)
    actualizar = modelo_actualizacion(modelo, cols_pk)
    router = APIRouter(prefix=prefijo, tags=[tabla])
    t = sql.Identifier(tabla)
    ruta_pk = "/" + "/".join("{%s}" % c for c in cols_pk)

    def where_pk(valores: dict):
        cond = sql.SQL(" AND ").join(
            sql.SQL("{} = %s").format(sql.Identifier(c)) for c in cols_pk)
        return cond, [valores[c] for c in cols_pk]

    def con_firma(funcion, parametros):
        funcion.__signature__ = inspect.Signature(parametros)
        return funcion

    K = inspect.Parameter.KEYWORD_ONLY

    # ---------------- CREATE ----------------
    def crear(**kw):
        datos = kw["body"].model_dump(exclude_unset=True)
        if pk_automatica:
            for c in cols_pk:
                if datos.get(c) is None:
                    datos.pop(c, None)
        columnas = list(datos)
        consulta = sql.SQL("INSERT INTO {} ({}) VALUES ({}) RETURNING *").format(
            t, sql.SQL(", ").join(map(sql.Identifier, columnas)),
            sql.SQL(", ").join(sql.Placeholder() * len(columnas)))
        try:
            with cursor() as cur:
                cur.execute(consulta, [datos[c] for c in columnas])
                return cur.fetchone()
        except psycopg2.Error as e:
            raise error_http(e)

    router.add_api_route(
        "", con_firma(crear, [inspect.Parameter("body", K, annotation=modelo)]),
        methods=["POST"], response_model=modelo, status_code=201,
        summary=f"Crear en {tabla}")

    # ---------------- READ (lista) ----------------
    def listar(**kw):
        limite, desplazamiento = kw.pop("limite"), kw.pop("desplazamiento")
        condiciones, valores = [], []
        for c in filtros:
            if kw.get(c) is not None:
                condiciones.append(sql.SQL("{} = %s").format(sql.Identifier(c)))
                valores.append(kw[c])
        for nombre, (columna, op) in rangos.items():
            if kw.get(nombre) is not None:
                condiciones.append(sql.SQL("{} {} %s").format(
                    sql.Identifier(columna), sql.SQL(op)))
                valores.append(kw[nombre])
        donde = (sql.SQL(" WHERE ") + sql.SQL(" AND ").join(condiciones)
                 if condiciones else sql.SQL(""))
        consulta = sql.SQL("SELECT * FROM {}{} ORDER BY {} LIMIT %s OFFSET %s").format(
            t, donde, sql.SQL(", ").join(map(sql.Identifier, cols_pk)))
        try:
            with cursor() as cur:
                cur.execute(consulta, valores + [limite, desplazamiento])
                return cur.fetchall()
        except psycopg2.Error as e:
            raise error_http(e)

    params = [
        inspect.Parameter("limite", K, annotation=int,
                          default=Query(50, ge=1, le=1000, description="Maximo de registros")),
        inspect.Parameter("desplazamiento", K, annotation=int,
                          default=Query(0, ge=0, description="Registros a saltar")),
    ]
    for c in filtros:
        params.append(inspect.Parameter(c, K, annotation=Optional[str],
                                        default=Query(None, description=f"Filtrar por {c}")))
    for nombre in rangos:
        params.append(inspect.Parameter(nombre, K, annotation=Optional[str],
                                        default=Query(None, description=f"{nombre} (AAAA-MM-DD)")))
    router.add_api_route("", con_firma(listar, params), methods=["GET"],
                         response_model=list[modelo], summary=f"Listar {tabla}")

    # ---------------- READ (uno) ----------------
    p_pk = [inspect.Parameter(c, K, annotation=tipo) for c, tipo in pk.items()]

    def obtener(**kw):
        cond, vals = where_pk(kw)
        try:
            with cursor() as cur:
                cur.execute(sql.SQL("SELECT * FROM {} WHERE ").format(t) + cond, vals)
                fila = cur.fetchone()
        except psycopg2.Error as e:
            raise error_http(e)
        if fila is None:
            raise HTTPException(404, "No encontrado")
        return fila

    router.add_api_route(ruta_pk, con_firma(obtener, p_pk), methods=["GET"],
                         response_model=modelo, summary=f"Obtener un registro de {tabla}")

    # ---------------- UPDATE ----------------
    def actualizar_fn(**kw):
        datos = kw.pop("body").model_dump(exclude_unset=True)
        if not datos:
            raise HTTPException(400, "No se enviaron campos para actualizar")
        cond, vals = where_pk(kw)
        asignaciones = sql.SQL(", ").join(
            sql.SQL("{} = %s").format(sql.Identifier(c)) for c in datos)
        consulta = (sql.SQL("UPDATE {} SET ").format(t) + asignaciones
                    + sql.SQL(" WHERE ") + cond + sql.SQL(" RETURNING *"))
        try:
            with cursor() as cur:
                cur.execute(consulta, list(datos.values()) + vals)
                fila = cur.fetchone()
        except psycopg2.Error as e:
            raise error_http(e)
        if fila is None:
            raise HTTPException(404, "No encontrado")
        return fila

    firma_act = p_pk + [inspect.Parameter("body", K, annotation=actualizar)]
    for metodo in ("PUT", "PATCH"):
        router.add_api_route(
            ruta_pk, con_firma(actualizar_fn, firma_act), methods=[metodo],
            response_model=modelo, name=f"actualizar_{tabla}_{metodo.lower()}",
            summary=f"Actualizar campos de un registro de {tabla} ({metodo})")

    # ---------------- DELETE ----------------
    def borrar(**kw):
        cond, vals = where_pk(kw)
        try:
            with cursor() as cur:
                cur.execute(sql.SQL("DELETE FROM {} WHERE ").format(t) + cond
                            + sql.SQL(" RETURNING 1"), vals)
                fila = cur.fetchone()
        except psycopg2.Error as e:
            raise error_http(e)
        if fila is None:
            raise HTTPException(404, "No encontrado")
        return Response(status_code=204)

    router.add_api_route(ruta_pk, con_firma(borrar, p_pk), methods=["DELETE"],
                         status_code=204, summary=f"Eliminar un registro de {tabla}")
    return router
