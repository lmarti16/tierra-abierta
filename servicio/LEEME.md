# El servicio de la hoja

El servicio es lo único de Tierra Abierta que no es R. Es un archivo de Apps Script (`Code.gs`) pegado a una hoja
de Google, y hace tres cosas: lleva la conversación de WhatsApp, guarda cada reporte como un renglón y le entrega a
la app sólo las columnas públicas. El bot de WhatsApp no decide nada: manda cada mensaje al servicio y regresa la
respuesta.

## Archivos

| Archivo | Qué es |
|---|---|
| `Code.gs` | El servicio, sin llaves (lleva marcadores) |
| `arma_code.js` | Le pone tus llaves y la liga de tu app, y escribe `interno/hoja/Code.listo.gs` |
| `llaves.ejemplo.env` | Plantilla de las tres llaves |
| `servidor_local.js` | El mismo `Code.gs` corriendo en tu máquina, sobre una hoja en memoria |
| `simula_reporte.js` | Manda reportes o cambia estados igual que el bot |
| `prueba_local.js` | 33 pruebas de la conversación, los topes y los permisos |
| `prueba.env` | Variables para que la app lea el servicio local |

Todo lo que lleva llaves o direcciones de tu instalación vive en `interno/`, que git ignora.

## Ponerlo a funcionar

1. **Las llaves.** Copia `servicio/llaves.ejemplo.env` a `interno/hoja/llaves.env` y cambia los tres valores por
   cadenas largas y al azar. `TA_LLAVE` la usan el bot y la app. `TA_LLAVE_GOB` permite cambiar estados desde fuera
   de la hoja. `TA_SAL` hace que el identificador público de quien reporta no se pueda revertir.
2. **El código.** `node servicio/arma_code.js https://la-liga-de-tu-app` escribe `interno/hoja/Code.listo.gs`. La
   liga de la app sólo se usa para mandar por WhatsApp el enlace directo a cada reporte: si todavía no la tienes,
   córrelo sin ella y repítelo después.
3. **La hoja.** Crea una hoja de Google vacía. En Extensiones → Apps Script borra lo que haya, pega el contenido de
   `Code.listo.gs` y guarda. Corre una vez la función `preparar` desde el editor: pone los encabezados y pide el
   permiso. El permiso es sólo sobre esa hoja, no sobre las demás de la cuenta (por la marca `@OnlyCurrentDoc`).
4. **La dirección.** Implementar → Nueva implementación → Aplicación web. Ejecutar como: yo. Quién tiene acceso:
   cualquier persona. Copia la dirección que termina en `/exec` y guárdala en `interno/hoja/URL_WEBAPP.txt`.
5. **La prueba.** `node servicio/simula_reporte.js --real` manda un reporte de ensayo. Deja un renglón de verdad en
   tu hoja.
6. **La app.** Copia `ejemplo.env` a `interno/local.env` y pon la dirección en `TA_FUENTE_URL`, la llave en
   `TA_FUENTE_LLAVE` y tu número en `TA_WA_NUMERO`. `Rscript arranca_local.R` debe mostrar el reporte de ensayo.

## El bot

Sirve cualquier herramienta que pueda llamar a una dirección web cuando llega un mensaje. La instalación de
referencia usa ManyChat. Son tres llamadas a la dirección del servicio, todas con la llave (en el cuerpo, como
`llave`, o en la dirección, como `?llave=`):

| Paso | Cuándo | Manda | Recibe |
|---|---|---|---|
| Inicio | Llega la palabra «reporte» | `action: "start"`, `uid` (identificador del chat), `wa` (número) y `nombre` | `status: "pregunta"` y el `texto` de la primera pregunta |
| Cada respuesta | La persona contesta | `action: "answer"`, `uid` y `texto` | `"pregunta"` con la siguiente; `"fin"` con el folio en `id`; o `"cancel"` |
| Ubicación y archivos | Después de `"fin"`, cuando la persona mandó su ubicación y su foto | `action: "adjuntos"`, `uid`, `id`, `ubicacion` (latitud y longitud) y las ligas de los archivos en `foto`, `video` o `audio` | `status: "ok"` y el `texto` de cierre, con la liga al reporte |

El bot repite el segundo paso mientras reciba `"pregunta"` y le muestra a la persona el `texto` de cada respuesta.
La conversación vive en el servicio: para cambiar una pregunta no hay que tocar el bot.

Otras entradas del mismo servicio:

| Quién | Llamada | Para qué |
|---|---|---|
| La app | `GET ?accion=leer&llave=…` | Leer los reportes públicos |
| Un formulario u otra app | `accion: "registrar"` con `uid`, `categoria`, `descripcion`, `ubicacion` (o `lat` y `lng`), `foto` y `video` | Registrar un reporte de una sola vez |
| Quien atiende, desde fuera de la hoja | `accion: "atender"` con `llave_gob`, `folio`, `estado`, `respuesta` y `evidencia` | Cambiar el estado |

## La hoja

`FOLIO, FECHA_HORA, CATEGORIA, DESCRIPCION, UBICACION, LAT, LNG, EVIDENCIA, ESTADO, RESPUESTA, EVIDENCIA_ATENCION,
FECHA_PROCESO, FECHA_ATENCION, PUBLICO, QUIEN, NOMBRE_WA, CELULAR_WA, UID, TS`

- **Las que toca quien atiende:** `ESTADO` (lista), `RESPUESTA` (texto libre), `EVIDENCIA_ATENCION` (la liga de la
  foto de la reparación) y `PUBLICO` (sí o no).
- Al cambiar `ESTADO` a mano se llenan solas `FECHA_PROCESO` y `FECHA_ATENCION`.
- **Nunca salen de la hoja:** `NOMBRE_WA`, `CELULAR_WA` y `UID`. `QUIEN` es un identificador que no se puede
  revertir; sirve para contar personas distintas.
- No hay que borrar ni reordenar renglones: el folio es el número de renglón menos uno.

## Cambiar algo

| Qué | Dónde |
|---|---|
| Los tipos de reporte | `CATEGORIAS`, `PREGUNTAS` y `categoriaDe()` en `Code.gs`; `CATEGORIAS`, `CAT_CORTA`, `CAT_ICONO` y `CAT_COLOR` en `globals.R` |
| Revisar antes de publicar | `AUTOPUBLICAR = false`: cada reporte nace oculto y aparece cuando alguien escribe «sí» en `PUBLICO` |
| El tope por persona | `LIMITE_DIA` |
| La zona horaria | `TZ` en `Code.gs` y `ZONA` en `fuente.R` |
| La palabra que abre el flujo | `PALABRA` en `Code.gs` y en `fuente.R`, y el disparador del bot |

Después de cambiar `Code.gs`:

1. `node servicio/prueba_local.js`
2. `node servicio/arma_code.js https://la-liga-de-tu-app`
3. En Apps Script: seleccionar todo, pegar `Code.listo.gs` y guardar.
4. Implementar → Administrar implementaciones → lápiz → Versión: Nueva versión → Implementar. Así la dirección del
   servicio no cambia y el bot sigue funcionando. Con «Nueva implementación» cambiaría.

## Si una llave se filtra

Escribe una nueva en `interno/hoja/llaves.env`, repite los cuatro pasos de arriba, cámbiala en `interno/local.env`
y en las llamadas del bot, y vuelve a publicar la app.

## Lo que hay que saber

- Cada llamada al servicio tarda entre uno y cinco segundos (medido el 16 de diciembre de 2026, con la hoja casi
  vacía), y Google pone topes de uso a Apps Script. No se ha probado con muchos reportes ni con mucha gente a la vez.
- ManyChat no escapa las comillas ni los saltos de línea de lo que escribe la gente. El servicio rescata esos
  mensajes a mano (`params()` en `Code.gs`).
- La conversación a medias se guarda seis horas. Después hay que escribir «reporte» de nuevo.
