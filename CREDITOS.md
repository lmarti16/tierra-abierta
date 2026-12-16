# Créditos y licencias de terceros

Tierra Abierta usa datos y herramientas de otras personas. Aquí está de dónde sale cada cosa y con qué licencia.

## Límites de estados y municipios (`datos/limites/`)

Vienen de [geoBoundaries](https://www.geoboundaries.org), versión gbOpen, consultada el 16 de diciembre de 2026
(compilación del 2 de noviembre de 2026). Se parte de la geometría simplificada que publica geoBoundaries; los
archivos que aún pesaban mucho se simplificaron más con `rmapshaper` (`datos/prepara_limites.R`). Sólo se conservan
el identificador y el nombre de cada territorio, y algunos nombres se corrigen al leerlos (`arregla_nombres()` en
`territorio.R`).

| Archivo | Qué es | Año que representa | Fuente según geoBoundaries | Licencia | Identificador |
|---|---|---|---|---|---|
| `MEX_ADM1.rds` | Estados de México (32) | 2020 | Instituto Nacional de Estadística y Geografía (INEGI) | CC BY 3.0 IGO | `MEX-ADM1-31927357` |
| `MEX_ADM2.rds` | Municipios de México (2,457) | 2012 | Banco Mundial | CC BY 4.0 | `MEX-ADM2-50627088` |
| `CHL_ADM1.rds` | Regiones de Chile (16) | 2020 | Biblioteca del Congreso Nacional de Chile (BCN) y OCHA ROLAC | CC BY 3.0 IGO | `CHL-ADM1-47653553` |
| `CHL_ADM3.rds` | Comunas de Chile (345) | 2020 | Biblioteca del Congreso Nacional de Chile (BCN) y OCHA ROLAC | CC BY 3.0 IGO | `CHL-ADM3-31580391` |

Cita de la base: Runfola, D. et al. (2020). geoBoundaries: A global database of political administrative boundaries.
*PLoS ONE* 15(4): e0231866. <https://doi.org/10.1371/journal.pone.0231866>

Los límites de los demás países no se distribuyen aquí: la app los baja de geoBoundaries cuando alguien los pide.
Cada país tiene su propia fuente y su propia licencia, que se consultan en
`https://www.geoboundaries.org/api/current/gbOpen/<ISO3>/<ADM>/`.

Los límites son una referencia para ubicar reportes. No son límites oficiales ni sirven para resolver a qué
gobierno le toca un punto que cae en una orilla.

## Países

Para saber en qué país cae un punto se usan los polígonos de [Natural Earth](https://www.naturalearthdata.com)
(dominio público), con el paquete `rnaturalearthdata`. No se distribuyen aquí.

## Mapas base

Con una llave de CARTO (`CARTO_BASEMAPS_KEY`) la app usa sus mapas, hechos con datos de OpenStreetMap
(© colaboradores de OpenStreetMap, © CARTO). Sin llave usa los de Esri que ofrece `leaflet`. En los dos casos la
atribución aparece en el propio mapa. Los mosaicos no se distribuyen aquí.

## Tipografías

Bricolage Grotesque, Inter y JetBrains Mono, servidas por Google Fonts con la licencia SIL Open Font. No se
distribuyen aquí.

## Iconos

[Bootstrap Icons](https://icons.getbootstrap.com) (licencia MIT), con el paquete `bsicons`.

## Paquetes de R

`shiny`, `bslib`, `bsicons`, `leaflet`, `leaflet.extras`, `sf`, `data.table`, `httr2`, `promises`, `later`, `rlang`,
`igraph`, `rnaturalearthdata`, `viridisLite`, `plotly`, `DT`, `officer`, `flextable`, `qrcode`, `htmlwidgets`,
`htmltools` y `jsonlite`. Para las pruebas, `testthat` y `withr`; para preparar límites, `rmapshaper`; para
publicar, `rsconnect`. Cada uno tiene su propia licencia.

## Diseño y dibujos

- `www/t27/` es el sistema de diseño Tierra 27, de EntelequIA: la hoja de estilos, el fondo de curvas de nivel
  (un relieve inventado que se genera por código; no es un mapa de ningún lugar) y el logotipo. Son de EntelequIA y la licencia MIT del código no los cubre.
- `www/muestra/` son dibujos hechos para este proyecto. Ilustran los reportes simulados; no son fotos de lugares
  reales. Se publican con la misma licencia que el código.

## Servicios

El puente usa Google Sheets y Apps Script, y un bot de WhatsApp (ManyChat en la instalación de referencia). Son
productos de sus dueños: este proyecto no está afiliado a Google, Meta, WhatsApp ni ManyChat.
