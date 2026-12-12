"""Oculta las credenciales en lo que muestra el observatorio.

Que se oculta lo dicen OBS_OCULTAR_CABECERAS y OBS_OCULTAR_PARAMETROS (listas
separadas por comas). El navegador y la exportacion ven la peticion ya sin el
valor; al proveedor le llego completo, porque esto corre despues de reenviarla.
Tambien corre cuando la peticion falla (cuota, red): sin eso, una respuesta de
error dejaria la clave a la vista.
"""

import os

from mitmproxy import http

OCULTAR = "***"


def _lista(nombre, por_omision):
    texto = os.environ.get(nombre, por_omision)
    return {x.strip().lower() for x in texto.split(",") if x.strip()}


CABECERAS = _lista(
    "OBS_OCULTAR_CABECERAS",
    "authorization,proxy-authorization,x-api-key,api-key,x-goog-api-key",
)
PARAMETROS = _lista("OBS_OCULTAR_PARAMETROS", "key,api_key,apikey,token,access_token")


def _ocultar(flow: http.HTTPFlow) -> None:
    for nombre in list(flow.request.headers.keys()):
        if nombre.lower() in CABECERAS:
            flow.request.headers[nombre] = OCULTAR
    for nombre in list(flow.request.query.keys()):
        if nombre.lower() in PARAMETROS:
            flow.request.query[nombre] = OCULTAR


def response(flow: http.HTTPFlow) -> None:
    _ocultar(flow)


def error(flow: http.HTTPFlow) -> None:
    _ocultar(flow)
