"""Pruebas de addons/redactar.py. Se ejecutan dentro del contenedor: ./observar.sh probar"""

import sys

sys.path.insert(0, "/addons")

import redactar  # noqa: E402
from mitmproxy.test import tflow, tutils  # noqa: E402

CLAVE = "valor-de-prueba-" + "x" * 30  # no tiene forma de clave real a proposito


def peticion(**cabeceras):
    flujo = tflow.tflow(req=tutils.treq(path=b"/v1/models/x:generate?key=" + CLAVE.encode()))
    for nombre, valor in cabeceras.items():
        flujo.request.headers[nombre.replace("_", "-")] = valor
    return flujo


def vista(flujo):
    return str(dict(flujo.request.headers)) + str(dict(flujo.request.query))


COMPROBACIONES = []


def comprobacion(f):
    COMPROBACIONES.append(f)
    return f


@comprobacion
def oculta_cabecera_y_parametro_al_responder():
    flujo = peticion(x_goog_api_key=CLAVE)
    redactar.response(flujo)
    assert CLAVE not in vista(flujo)
    assert flujo.request.headers["x-goog-api-key"] == "***"
    assert flujo.request.query["key"] == "***"


@comprobacion
def oculta_tambien_cuando_la_peticion_falla():
    flujo = peticion(Authorization="Bearer " + CLAVE)
    redactar.error(flujo)
    assert CLAVE not in vista(flujo)


@comprobacion
def no_toca_lo_que_no_es_credencial():
    flujo = peticion(content_type="application/json")
    redactar.response(flujo)
    assert flujo.request.headers["content-type"] == "application/json"


@comprobacion
def distingue_mayusculas_en_los_nombres():
    flujo = peticion(X_Goog_Api_Key=CLAVE)
    redactar.response(flujo)
    assert CLAVE not in vista(flujo)


if __name__ == "__main__":
    fallas = 0
    for f in COMPROBACIONES:
        try:
            f()
            print("PASA ", f.__name__)
        except AssertionError as e:
            fallas += 1
            print("FALLA", f.__name__, e)
    print(f"\n{len(COMPROBACIONES) - fallas} de {len(COMPROBACIONES)} comprobaciones cumplidas")
    sys.exit(1 if fallas else 0)
