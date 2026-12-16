# Tierra Abierta

Reportes ciudadanos por WhatsApp en un mapa público y en vivo, hecho con R y Shiny.

Una persona reporta un bache, una luminaria apagada o una fuga con un mensaje de WhatsApp: no instala nada ni crea
una cuenta. Unos diez segundos después su reporte es un punto en un mapa que cualquiera puede ver. Quien lo atiende
cambia el estado en una hoja de Google y el mapa lo muestra, con la fecha y la foto de la reparación junto a la
original.

- **Demo en línea:** <https://01a2807f-ada0-7f61-13c6-fa4b76eb5107.share.connect.posit.cloud/>. Con
  [`?muestra=1`](https://01a2807f-ada0-7f61-13c6-fa4b76eb5107.share.connect.posit.cloud/?muestra=1) abre con
  reportes simulados, rotulados como tales.
- **Estado:** prototipo que funciona de punta a punta (diciembre de 2026). Está probado con reportes simulados que
  recorren la ruta real. Todavía no ha tenido un piloto con un gobierno.

![El mapa en vivo con la muestra de reportes simulados](docs/en_vivo.jpg)

## Cómo funciona

```
 WhatsApp ────► bot ────► servicio de la hoja ────► hoja de Google ────► app Shiny
(la persona)  (sólo        (lleva la conversación    (mesa de trabajo     (lee cada 10 s
              transporta)   y guarda)                 de quien atiende)    y dibuja)
```

1. La persona escribe «reporte». El servicio le pregunta el tipo y una línea de descripción, y le pide la ubicación
   y una foto, un video o una nota de voz. Al terminar le contesta con su folio y la liga directa a su reporte.
2. Cada reporte es un renglón de una hoja de Google.
3. Quien atiende cambia la columna ESTADO en la hoja (Recibido, En proceso, Resuelto, No procede). La fecha se sella
   sola. Puede escribir una respuesta y pegar la liga de la foto de la reparación.
4. La app lee la hoja cada diez segundos mientras alguien la tenga abierta. Nadie recarga la página.

Lo único que no es R es el puente: un servicio de Apps Script pegado a la hoja (`servicio/Code.gs`, unas 300 líneas)
y un bot que sólo transporta mensajes (aquí, ManyChat).

## Pruébala en tu máquina

No hace falta WhatsApp, ni una hoja de Google, ni llaves. Hace falta R (se desarrolló con R 4.5.2) y Node 18 o
posterior.

```r
install.packages(c("shiny", "bslib", "bsicons", "leaflet", "leaflet.extras", "sf", "data.table", "httr2",
                   "promises", "later", "rlang", "igraph", "rnaturalearthdata", "viridisLite", "plotly", "DT",
                   "officer", "flextable", "qrcode", "htmlwidgets", "htmltools", "jsonlite"))
```

En tres terminales, desde la carpeta del repositorio:

```
node servicio/servidor_local.js                    # 1. el servicio, con una hoja en memoria
Rscript arranca_local.R 8845 servicio/prueba.env   # 2. la app: http://127.0.0.1:8845/?seguir=1
node servicio/simula_reporte.js --n 8 --cada 4     # 3. ocho reportes, uno cada cuatro segundos
```

Los reportes aparecen solos en el mapa. Para hacer lo que haría la autoridad:

```
node servicio/simula_reporte.js --atender 3 --estado "Resuelto" --respuesta "Se tapó el bache."
```

El servicio local corre el mismo `Code.gs` que se pega en Google, sobre una hoja simulada que se pierde al cerrarlo.
Si sólo quieres ver la app, `Rscript arranca_local.R` la abre con la muestra.

## Lo que hace R en cada tramo

| Necesidad | Cómo se resolvió | Dónde |
|---|---|---|
| Leer la hoja sin detener la app | Un solo ciclo de lectura por proceso, para todos los visitantes: `httr2::req_perform_promise()`, `promises` y `later` | `reportes.R`: `pide()`, `arranca_lectura()` |
| Redibujar sólo si algo cambió | Se compara una huella del contenido (`rlang::hash`); si es la misma, ninguna pantalla se entera | `reportes.R` |
| El mismo bache reportado por cinco personas | Mismo tipo, a menos de 30 metros y con menos de 45 días de diferencia: `sf::st_is_within_distance()` y componentes conexos de `igraph` | `reportes.R`: `agrupa_cercanos()` |
| Mapas de cualquier país | País de cada punto con `rnaturalearthdata`; límites de geoBoundaries, bajados la primera vez que se piden | `territorio.R` |
| Muchos puntos juntos | Cúmulos en dona que reparten el color por tipo o por estado (`leaflet`, `leaflet.extras`) | `mod_vivo.R` |
| «Hace 5 minutos» sin recargar | El servidor manda la hora del reporte y el navegador actualiza el texto | `www/ta.js` |
| Rendir cuentas | Avance por municipio, días para resolver y corte en Word con `officer` y `flextable` | `mod_avance.R`, `corte.R` |
| Que lo que escribe la gente no rompa nada | Limpieza de texto, ligas y coordenadas, con pruebas | `reportes.R`: `normaliza()`; `tests/` |
| No publicar una llave por descuido | Lista cerrada de archivos y búsqueda de cada llave, letra por letra, en lo que viaja | `deploy.R` |

## Qué hay en cada pestaña

| Pestaña | Para quién | Qué muestra |
|---|---|---|
| En vivo | Todos | El mapa con cada reporte, lo último que llegó y la ficha con la foto y en qué va |
| Avance | Gobierno | Por municipio o estado: cuántos llegaron, cuántos siguen abiertos, porcentaje resuelto, días para resolver y lo más viejo; descarga del corte en Word |
| Datos | Quien quiera revisar | La tabla completa, con descarga en CSV y GeoJSON |
| Cómo reportar | Vecinos y gobiernos | Los pasos, el código QR y qué se publica |

Tres ligas útiles: `?folio=12` abre ese reporte, `?muestra=1` abre la muestra y `?seguir=1` hace que el mapa vuele a
cada reporte nuevo (para proyectarlo).

## Archivos

| Archivo | Qué hace |
|---|---|
| `app.R` | La app: barra, pestañas y ficha de cada reporte |
| `globals.R` | Paquetes, tipos de reporte, estados, colores y mapa base |
| `fuente.R` | De dónde salen los reportes y los parámetros (radio del cotejo, días de rezago) |
| `reportes.R` | Limpia lo que llega, junta los reportes del mismo problema, lee la hoja sin detener la app y arma la muestra |
| `territorio.R` | País de cada punto y límites de municipios y estados de cualquier país |
| `ficha.R`, `corte.R` | La ficha de un reporte y el corte en Word |
| `mod_vivo.R`, `mod_avance.R`, `mod_datos.R` | Las pestañas |
| `utils.R` | Piezas compartidas (tarjetas, cifras, fechas en español) |
| `www/` | Estilos, comportamiento en el navegador, el sistema de diseño (`www/t27`) y los dibujos de la muestra |
| `datos/limites/` | Límites de México y Chile que viajan con la app; `datos/prepara_limites.R` agrega otros países |
| `servicio/` | El servicio de la hoja, su versión local, el simulador y sus pruebas ([guía](servicio/LEEME.md)) |
| `tests/` | Las pruebas de la app |
| `arranca_local.R`, `deploy.R` | Para abrirla en la máquina y para publicarla |
| `ejemplo.env` | Plantilla de las variables de una instalación |

## Conéctala a tu WhatsApp

1. Crea una hoja de Google vacía y pégale el servicio (`servicio/Code.gs`, con tus llaves).
2. Publica el servicio como aplicación web y guarda su dirección.
3. Copia `ejemplo.env` a `interno/local.env` y llénalo: la dirección, la llave y tu número de WhatsApp.
4. Arma en tu bot un flujo de tres llamadas que se abra con la palabra «reporte».

Los pasos completos están en [`servicio/LEEME.md`](servicio/LEEME.md). La carpeta `interno/` es la parte privada de
cada instalación: git la ignora y `deploy.R` nunca la publica.

## Privacidad y moderación

- El nombre y el teléfono de quien reporta se quedan en la hoja. El servicio sólo entrega a la app las columnas de
  su lista `PUBLICAS`.
- En la app cada persona es un identificador que no se puede revertir. Sirve para contar personas distintas, no para
  saber quiénes son.
- Cada reporte puede publicarse al llegar o esperar una revisión (`AUTOPUBLICAR`). Cualquiera se oculta escribiendo
  «no» en una celda.
- Hay un tope de 30 reportes por persona al día.
- La app pide cuidar que en la foto no salgan personas ni placas, pero no revisa las imágenes: eso le toca a quien
  la opera.

## Pruebas

```
Rscript tests/corre_pruebas.R     # 165 comprobaciones de la app; no usan internet ni llaves
node servicio/prueba_local.js     # 33 pruebas del servicio
```

Las pruebas de la app necesitan además los paquetes `testthat` y `withr`.

## Publicarla

`Rscript deploy.R --check` lista lo que viajaría a Posit Connect Cloud y `Rscript deploy.R` publica (con el paquete
`rsconnect`). Antes corre las pruebas y busca cada llave en todo lo que viaja; si algo falla, no publica. La cuenta
y las llaves salen de `interno/local.env` y se mandan como variables de la app, nunca dentro de un archivo.

## Lo que falta y lo que hay que saber

- No ha tenido un piloto con personas reales. Lo probado, con reportes simulados: la conversación, el guardado, la
  lectura en vivo, el cambio de estado y los mapas de México, Chile y Colombia.
- Falta comprobar con teléfonos si las ligas de las fotos y los videos que entrega WhatsApp caducan.
- Una sola llave sirve para leer y para registrar. Antes de un uso real conviene separarlas.
- Los municipios de México que vienen incluidos representan 2012. La fuente, el año y la licencia de cada archivo
  de límites están en [`CREDITOS.md`](CREDITOS.md).
- Las fechas se escriben en la hora de la Ciudad de México (`TZ` en `servicio/Code.gs` y `ZONA` en `fuente.R`).
  Para otro país hay que cambiar las dos.
- Los tipos de reporte se definen en dos lugares: `servicio/Code.gs` y `globals.R`.

## Créditos y licencia

Hecha por Luis Ángel Martínez Ramírez, de [EntelequIA](https://entelequia.app). Contacto:
[@Luis_MartinezRz](https://x.com/Luis_MartinezRz).

Los datos y las herramientas de terceros, con sus licencias, están en [`CREDITOS.md`](CREDITOS.md).

El código se publica con la licencia MIT ([`LICENSE`](LICENSE)): puedes usarlo, copiarlo y modificarlo, también con
fines comerciales, si conservas el aviso de autoría.

La licencia no cubre dos cosas:

- El nombre y el logotipo de EntelequIA y el sistema de diseño Tierra 27 (`www/t27/`). Son de EntelequIA y vienen
  incluidos para que la app pueda probarse tal como es. Para publicar tu propia versión, cambia la marca y el
  diseño.
- Los límites de `datos/limites/`. Son de sus fuentes y conservan sus licencias, que están en `CREDITOS.md`.

## In English

Tierra Abierta ("open ground") is a public Shiny app for citizen reports (potholes, broken streetlights, water
leaks) sent through WhatsApp, with nothing to install and no account. A report shows up on a public, live map about
ten seconds later. Whoever handles it changes its status in a Google Sheet and the map follows, with the date and
the repair photo next to the original.

Everything except the bridge (a small Apps Script service and a bot that only relays messages) is R: one
non-blocking read loop shared by all visitors (`httr2`, `promises`, `later`), redraws only when a content hash
changes, spatial de-duplication of reports about the same problem (`sf`, `igraph`), boundaries for any country
(`rnaturalearthdata`, geoBoundaries), accountability views and a Word report (`officer`).

It is a working prototype, tested end to end with simulated reports; it has not had a real-world pilot yet. The
documentation is in Spanish. To try it locally without WhatsApp, follow the three commands under "Pruébala en tu
máquina".

The code is released under the MIT license. The EntelequIA name and logo and the Tierra 27 design system
(`www/t27/`) are not covered by it, and the boundary files keep the licenses of their sources (see `CREDITOS.md`).
