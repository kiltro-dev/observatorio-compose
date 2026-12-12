#!/usr/bin/env bash
# Observatorio: pone mitmproxy delante de una aplicacion de Docker Compose
# para ver, con sus cuerpos completos, lo que cruza la red.
#
#   ./observar.sh up       reconstruye y levanta la aplicacion con el observatorio delante
#   ./observar.sh down     apaga todo
#   ./observar.sh logs     log del observatorio
#   ./observar.sh probar   pruebas de addons/redactar.py (dentro de Docker)
#
# La configuracion sale de .env (ver .env.example y ejemplos/). No modifica el
# compose de la aplicacion: genera un overlay propio en .generado/ y lo suma al suyo.
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"

fallar() { echo "observar.sh: $*" >&2; exit 1; }

[[ -f "$AQUI/.env" ]] || fallar "falta .env; ejecuta: cp .env.example .env"
set -a
# shellcheck disable=SC1091
source "$AQUI/.env"
set +a

: "${OBS_APP_COMPOSE:=}"
: "${OBS_SERVICIO_FRONTAL:=}"
: "${OBS_VARIABLE_API:=}"
: "${OBS_PUERTO_WEB:=8081}"
: "${OBS_CLAVE_WEB:=local}"
: "${OBS_IMAGEN:=mitmproxy/mitmproxy:11}"
: "${OBS_OCULTAR_CABECERAS:=authorization,proxy-authorization,x-api-key,api-key,x-goog-api-key}"
: "${OBS_OCULTAR_PARAMETROS:=key,api_key,apikey,token,access_token}"

# Lo que depende de tu aplicacion no tiene valor por omision.
for requerida in OBS_APP_DIR OBS_SERVICIO_API OBS_UPSTREAM; do
  [[ -n "${!requerida:-}" ]] || fallar "falta $requerida en .env (ver .env.example)"
done
if [[ -n "$OBS_SERVICIO_FRONTAL" && -z "$OBS_VARIABLE_API" ]]; then
  fallar "OBS_SERVICIO_FRONTAL necesita OBS_VARIABLE_API (la variable donde recibe la direccion de la API)"
fi

[[ "$OBS_CLAVE_WEB" =~ ^[A-Za-z0-9._-]+$ ]] \
  || fallar "OBS_CLAVE_WEB solo admite letras, numeros, punto, guion y guion bajo"
[[ "$OBS_PUERTO_WEB" =~ ^[0-9]+$ ]] || fallar "OBS_PUERTO_WEB debe ser un numero"
for nombre in "$OBS_SERVICIO_API" "$OBS_SERVICIO_FRONTAL" "$OBS_VARIABLE_API"; do
  [[ -z "$nombre" || "$nombre" =~ ^[A-Za-z0-9_.-]+$ ]] \
    || fallar "nombre no valido en .env: $nombre"
done
[[ "$OBS_UPSTREAM" =~ ^http://[A-Za-z0-9_.-]+:[0-9]+/?$ ]] \
  || fallar "OBS_UPSTREAM debe ser http://servicio:puerto (por ejemplo http://api:8000)"
PUERTO_API="${OBS_UPSTREAM##*:}"
PUERTO_API="${PUERTO_API%/}"
UPSTREAM="${OBS_UPSTREAM%/}"

command -v docker >/dev/null || fallar "no encuentro docker"

generar_overlay() {
  local app compose gen
  app="$(cd "$AQUI" && cd "$OBS_APP_DIR" 2>/dev/null && pwd)" \
    || fallar "no existe la carpeta de la aplicacion: $OBS_APP_DIR"
  if [[ -n "$OBS_APP_COMPOSE" ]]; then
    compose="$app/$OBS_APP_COMPOSE"
  else
    compose=""
    for candidato in compose.yaml compose.yml docker-compose.yml docker-compose.yaml; do
      if [[ -f "$app/$candidato" ]]; then compose="$app/$candidato"; break; fi
    done
    [[ -n "$compose" ]] || fallar "no encuentro un archivo compose en $app (usa OBS_APP_COMPOSE)"
  fi
  [[ -f "$compose" ]] || fallar "no existe $compose"
  gen="$AQUI/.generado"
  mkdir -p "$gen" "$AQUI/ca"
  {
    cat <<YAML
# Generado por observar.sh a partir de .env: no lo edites, se reescribe.
services:
  observatorio:
    image: "${OBS_IMAGEN}"
    command:
      - mitmweb
      - --web-host
      - 0.0.0.0
      - --web-port
      - "8081"
      - --set
      - web_password=${OBS_CLAVE_WEB}
      - --set
      - web_open_browser=false
      - --mode
      - reverse:${UPSTREAM}@${PUERTO_API}
      - --mode
      - regular@8082
      - -s
      - /addons/redactar.py
    environment:
      OBS_OCULTAR_CABECERAS: "${OBS_OCULTAR_CABECERAS}"
      OBS_OCULTAR_PARAMETROS: "${OBS_OCULTAR_PARAMETROS}"
    volumes:
      - "${AQUI}/addons:/addons:ro"
      # La imagen ajusta su usuario interno al dueno de esta carpeta: sirve con cualquier uid.
      - "${AQUI}/ca:/home/mitmproxy/.mitmproxy"
    ports:
      - "127.0.0.1:${OBS_PUERTO_WEB}:8081"
    healthcheck:
      test: ["CMD-SHELL", "test -f /home/mitmproxy/.mitmproxy/mitmproxy-ca-cert.pem"]
      interval: 2s
      timeout: 2s
      retries: 30
  ${OBS_SERVICIO_API}:
    environment:
      HTTPS_PROXY: http://observatorio:8082
      NO_PROXY: localhost,127.0.0.1,observatorio
      SSL_CERT_FILE: /observatorio-ca/mitmproxy-ca-cert.pem
    volumes:
      - "${AQUI}/ca:/observatorio-ca:ro"
    depends_on:
      observatorio:
        condition: service_healthy
YAML
    if [[ -n "$OBS_SERVICIO_FRONTAL" ]]; then
      cat <<YAML
  ${OBS_SERVICIO_FRONTAL}:
    environment:
      ${OBS_VARIABLE_API}: http://observatorio:${PUERTO_API}
YAML
    fi
  } > "$gen/compose.observatorio.yaml"
  COMPOSE=(docker compose -f "$compose" -f "$gen/compose.observatorio.yaml" --project-directory "$app")
}

case "${1:-}" in
  up)
    generar_overlay
    "${COMPOSE[@]}" config --quiet || fallar "el compose resultante no es valido"
    "${COMPOSE[@]}" up -d --build --wait
    echo "Observatorio: http://127.0.0.1:${OBS_PUERTO_WEB}  (contrasena: ${OBS_CLAVE_WEB})"
    ;;
  down)
    generar_overlay
    "${COMPOSE[@]}" down
    ;;
  logs)
    generar_overlay
    "${COMPOSE[@]}" logs -f observatorio
    ;;
  probar)
    docker run --rm --entrypoint python \
      -e OBS_OCULTAR_CABECERAS -e OBS_OCULTAR_PARAMETROS \
      -v "$AQUI/addons:/addons:ro" -v "$AQUI/pruebas:/pruebas:ro" \
      "$OBS_IMAGEN" /pruebas/probar_redactar.py
    ;;
  *)
    echo "Uso: $0 up | down | logs | probar" >&2
    exit 1
    ;;
esac
