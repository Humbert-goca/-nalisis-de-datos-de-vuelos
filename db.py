"""Conexion a PostgreSQL (solo SQL, sin ORM) y traduccion de errores a HTTP."""
import os
from contextlib import contextmanager

import psycopg2
from fastapi import HTTPException
from psycopg2.extras import RealDictCursor
from psycopg2.pool import ThreadedConnectionPool

_pool = None


def _parametros():
    return {
        "host": os.getenv("PGHOST", "localhost"),
        "port": int(os.getenv("PGPORT", "5435")),
        "dbname": os.getenv("PGDATABASE", "vuelos_db"),
        "user": os.getenv("PGUSER", "admin_user"),
        "password": os.getenv("PGPASSWORD", "admin_pass"),
        "options": "-c search_path=normalizado,public",
    }


def iniciar_pool():
    global _pool
    try:
        _pool = ThreadedConnectionPool(1, 10, **_parametros())
    except UnicodeDecodeError as e:
        # libpq en espanol (Windows): el mensaje real viene en cp1252
        raise RuntimeError("No se pudo conectar a PostgreSQL: "
                           + e.object.decode("cp1252", "replace")) from None


def cerrar_pool():
    if _pool is not None:
        _pool.closeall()


@contextmanager
def cursor():
    """Cursor con commit al terminar y rollback si hay error."""
    conn = _pool.getconn()
    try:
        with conn.cursor(cursor_factory=RealDictCursor) as cur:
            yield cur
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        _pool.putconn(conn)


def error_http(e: psycopg2.Error) -> HTTPException:
    """Convierte un error de PostgreSQL en una respuesta HTTP clara."""
    codigo = e.pgcode or ""
    detalle = (e.diag.message_primary or "") if e.diag else ""
    if e.diag and e.diag.message_detail:
        detalle += f" ({e.diag.message_detail})"
    detalle = detalle or "Error de base de datos"
    if codigo == "23505":                       # llave duplicada
        return HTTPException(409, f"Ya existe un registro con esa llave: {detalle}")
    if codigo == "23503":                       # llave foranea
        return HTTPException(409, f"Violacion de llave foranea: {detalle}")
    if codigo in ("23502", "23514") or codigo.startswith("22"):   # nulo, check, dato invalido
        return HTTPException(422, f"Dato no valido: {detalle}")
    return HTTPException(500, f"Error de base de datos: {detalle}")
