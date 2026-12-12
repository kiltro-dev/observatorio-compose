<div align="center">

# Observatorio

**Mira lo que cruza la red de tu aplicación Docker Compose, con sus cuerpos completos, sin tocar su código.**

![Docker Compose](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)
![mitmproxy](https://img.shields.io/badge/mitmproxy-11-F5A623)
![Bash](https://img.shields.io/badge/Bash-4EAA25?logo=gnubash&logoColor=white)
![Sin dependencias](https://img.shields.io/badge/Python-no%20hace%20falta-lightgrey)
![Uso](https://img.shields.io/badge/uso-solo%20local-red)

[Inicio rápido](#inicio-rápido) · [Cómo funciona](#cómo-funciona) · [Configuración](#configuración) · [Ejemplo](#ejemplo-una-api-con-interfaz-web) · [Seguridad](#seguridad)

<img src="docs/captura.png" alt="Interfaz web del observatorio mostrando una llamada a un modelo de lenguaje, con la clave oculta" width="860">

<sub>Captura con una aplicación de ejemplo: una API que consulta a un modelo de lenguaje y su interfaz web.</sub>

</div>

## ¿Para qué sirve?

**El problema.** Una aplicación con un modelo de lenguaje responde algo raro. Los registros dicen `200 OK` y cuánto tardó, pero no qué prompt recibió el modelo, qué fragmentos le llegaron ni qué devolvió exactamente. Para saberlo, lo habitual es agregar `print` al código, y esos `print` acaban guardando en los registros el texto de las personas que usan la aplicación.

**La solución.** El observatorio se pone en medio **desde fuera**: ves el texto exacto de cada llamada mientras depuras, en tu máquina, y la aplicación no cambia ni guarda nada. Apagas el observatorio y no queda rastro dentro de ella.

Con él puedes ver:

- **El prompt real** que recibe un modelo, y su respuesta completa.
- **Las llamadas entre tus servicios**: del frontal a la API y de la API al proveedor.
- **Tiempos y códigos de estado** de cada llamada, con sus cuerpos y cabeceras.

Todo sin modificar el `compose.yaml` ni el código de tu aplicación: el observatorio le suma un archivo propio y le inyecta variables de entorno al arrancar.

## Cómo funciona

```mermaid
flowchart LR
    F[Servicio frontal] -->|dirección de la API| O{{Observatorio<br/>mitmproxy}}
    O -->|reenvía| A[Servicio API]
    A -->|HTTPS_PROXY| O
    O -->|sale a internet| P[Proveedor externo]
    T([Tú]) -.->|127.0.0.1| O
```

1. **De entrada:** el frontal ya no habla con la API, habla con el observatorio, que reenvía la llamada a la API.
2. **De salida:** el tráfico HTTPS de la API pasa por el observatorio antes de salir a internet.
3. **Tú:** abres su interfaz web, en tu navegador, y ves cada llamada.

Cada ejecución genera un overlay de Compose en `.generado/` y lo suma al de tu aplicación. Al apagar, tu aplicación queda como estaba.

## Requisitos

- Docker con Compose (`docker compose version`).
- Un shell bash. En Windows, Git Bash o WSL.
- Tu aplicación, con un `compose.yaml` donde un servicio llame a internet.

No hace falta Python ni un entorno virtual: mitmproxy y el código del observatorio corren dentro del contenedor.

## Inicio rápido

```bash
cp .env.example .env     # indica dónde está tu aplicación y qué servicio observar
./observar.sh up
```

Después abre `http://127.0.0.1:8081`, escribe la contraseña de `OBS_CLAVE_WEB` (por omisión, `local`) y usa tu aplicación como siempre: cada llamada aparece en la lista, y al hacer clic se ven la petición y la respuesta.

Para apagar todo: `./observar.sh down`.

| Comando | Qué hace |
|---|---|
| `./observar.sh up` | Valida la configuración, reconstruye las imágenes de tu aplicación y levanta todo. |
| `./observar.sh down` | Apaga todo. Las capturas viven en la memoria del contenedor y se pierden. |
| `./observar.sh logs` | Muestra el log del observatorio. |
| `./observar.sh probar` | Ejecuta las pruebas del ocultamiento de credenciales dentro de Docker. |

## Configuración

Todo sale de `.env` (copia de `.env.example`). Las variables llevan el prefijo `OBS_` para no chocar con las de tu aplicación. Las tres primeras no tienen valor por omisión, porque dependen de tu aplicación.

| Variable | Obligatoria | Por omisión | Qué es |
|---|---|---|---|
| `OBS_APP_DIR` | Sí | | Carpeta de tu aplicación, relativa a este repositorio o absoluta. |
| `OBS_SERVICIO_API` | Sí | | Servicio que llama a internet; su tráfico HTTPS saliente pasa por el observatorio. |
| `OBS_UPSTREAM` | Sí | | URL interna de ese servicio, `http://servicio:puerto`. El observatorio escucha en su mismo puerto y reenvía ahí. |
| `OBS_APP_COMPOSE` | No | se detecta | Archivo compose dentro de la carpeta. Si lo dejas vacío se busca `compose.yaml`, `compose.yml`, `docker-compose.yml` o `docker-compose.yaml`. |
| `OBS_SERVICIO_FRONTAL` | No | vacío | Servicio que le habla a la API, si lo hay. |
| `OBS_VARIABLE_API` | Si hay frontal | vacío | Variable de entorno donde ese frontal recibe la dirección de la API. |
| `OBS_PUERTO_WEB` | No | `8081` | Puerto del observatorio en tu equipo, solo `127.0.0.1`. |
| `OBS_CLAVE_WEB` | No | `local` | Contraseña de la interfaz web (letras, números, punto, guion). |
| `OBS_IMAGEN` | No | `mitmproxy/mitmproxy:11` | Imagen de mitmproxy. |
| `OBS_OCULTAR_CABECERAS` | No | `authorization`, `proxy-authorization`, `x-api-key`, `api-key`, `x-goog-api-key` | Cabeceras cuyo valor se muestra como `***`, separadas por comas. |
| `OBS_OCULTAR_PARAMETROS` | No | `key`, `api_key`, `apikey`, `token`, `access_token` | Parámetros de la URL que se ocultan. |

## Ejemplo: una API con interfaz web

Una configuración completa para una aplicación con dos servicios: una API (`api`, puerto 8000) que consulta a un proveedor externo de IA y una interfaz web (`interfaz`) que le habla a la API por la variable `API_URL`. Con la aplicación clonada al lado de este repositorio:

```bash
cp ejemplos/api-con-interfaz.env .env
# edita OBS_APP_DIR para que apunte a la carpeta de tu aplicación
./observar.sh up
```

Con una aplicación así se comprobó, con un navegador real, que el observatorio muestra la pregunta, el prompt y la respuesta del modelo, y que la clave nunca aparece en pantalla.

Para otra aplicación, parte de `.env.example` y ajusta las tres variables obligatorias.

## Qué ve y qué no ve

- **Ve** lo que viaja por la red, con sus cuerpos: preguntas, prompts, respuestas, cabeceras y tiempos.
- **No ve** lo que ocurre dentro de tu aplicación (decisiones, cálculos, el camino que tomó una petición). Eso sigue en sus propios registros: si tu aplicación envía un identificador de petición (por ejemplo `x-request-id`), sirve para cruzar ambos.

## Seguridad

> [!WARNING]
> El observatorio captura el contenido de lo que observa, incluido el texto que escriben las personas. Es una herramienta **para tu máquina**.

- **No lo uses con datos de otras personas** ni lo expongas fuera de tu equipo. Su puerto solo escucha en `127.0.0.1`.
- **`ca/` guarda una clave privada.** El primer arranque genera ahí una autoridad certificadora propia (`mitmproxy-ca.pem` y `.p12`). Quien la tenga puede firmar certificados que un equipo que confíe en ella aceptaría. El `.gitignore` ya la excluye: no la subas, no la compartas y no la instales en tu sistema. Cada persona genera la suya.
- **Las credenciales se ocultan solo en pantalla.** Al destinatario le llegan completas; el observatorio solo cambia lo que tú ves y exportas, incluso cuando la petición falla.
- **La contraseña `local` es para tu máquina.** Cámbiala en `.env` si compartes red.
- **Las capturas no se guardan en disco** y se pierden al apagar.

## Límites

- Observa **una** API de entrada: un solo `OBS_UPSTREAM`.
- Intercepta el HTTPS del servicio indicado con un certificado propio, así que la aplicación debe respetar `HTTPS_PROXY` y `SSL_CERT_FILE`. Python y las librerías de Google lo hacen; otras plataformas pueden requerir ajustes.
- Funciona con Docker Compose, no con aplicaciones que corren fuera de contenedores.

## Problemas frecuentes

- **`falta .env`.** Ejecuta `cp .env.example .env`.
- **`no existe la carpeta de la aplicación`.** Corrige `OBS_APP_DIR` en `.env`: la plantilla trae un nombre de ejemplo.
- **Puerto ocupado.** Cambia `OBS_PUERTO_WEB` o detén lo que usa el 8081.
- **Tu aplicación no aparece en la lista.** Revisa que `OBS_SERVICIO_API`, `OBS_UPSTREAM` y `OBS_VARIABLE_API` coincidan con tu compose, y entra a tu aplicación por su dirección habitual, no por la del observatorio.
- **Errores de certificado desde la API.** Borra el contenido de `ca/` (menos `.gitkeep`) y ejecuta `./observar.sh up`: se regenera.
- **No encuentro `bash` en Windows.** Usa Git Bash o WSL.

## Estructura

```text
observar.sh            punto de entrada: carga .env, genera el overlay y llama a Docker Compose
addons/redactar.py     complemento de mitmproxy que oculta las credenciales
pruebas/               pruebas del complemento, que corren dentro del contenedor
ejemplos/api-con-interfaz.env   configuración de ejemplo
.env.example           plantilla de configuración
docs/captura.png       la captura de este README
ca/                    autoridad certificadora local (generada, no se versiona)
.generado/             overlay de compose (generado, no se versiona)
```
