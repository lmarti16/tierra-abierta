# globals.R · Tierra Abierta
# Librerías, colores, catálogos y mapa base.
# Aquí no va ninguna llave: lo que es secreto entra por variables de entorno (ver fuente.R y deploy.R).

suppressPackageStartupMessages({
  library(shiny)
  library(bslib)
  library(htmltools)
  library(data.table)
  library(sf)
  library(leaflet)
  library(leaflet.extras)
  library(plotly)
  library(DT)
})

options(scipen = 999, DT.options = list(language = list(
  search = "Buscar:", lengthMenu = "Ver _MENU_", info = "_START_ a _END_ de _TOTAL_",
  infoEmpty = "Sin registros", infoFiltered = "(de _MAX_)", zeroRecords = "Nada coincide con la búsqueda",
  emptyTable = "Todavía no hay reportes", paginate = list(previous = "Anterior", `next` = "Siguiente")
)))

`%||%` <- function(a, b) if (is.null(a) || !length(a) || (length(a) == 1 && is.na(a))) b else a

# ---- diseño (los mismos valores que Tierra 27; la hoja de estilos vive en www/t27/) -------------------------------
ACCENT <- "#3CE856"; ACCENT_INK <- "#06130A"
BG <- "#060807"; CARD_BG <- "#0E1110"; CARD_2 <- "#141816"
BORDER <- "#232826"; BORDER_2 <- "#2F3532"
TXT <- "#EEF1EC"; TXT_SEC <- "#B7BDB5"; MUTED <- "#8C938B"
SUCCESS <- "#3CE856"; DANGER <- "#FF6B6B"; WARN <- "#F2B84B"; INFO <- "#5AD8E6"
GRID <- "#1E2321"; AXIS <- "#343A37"; MAP_STROKE <- "#0A0C0B"
FONT_BODY <- "Inter, system-ui, sans-serif"
FONT_DISPLAY <- "'Bricolage Grotesque', Inter, sans-serif"

tema <- bs_theme(
  version = 5, bg = BG, fg = TXT, primary = ACCENT, secondary = MUTED,
  success = SUCCESS, danger = DANGER, warning = WARN, info = INFO,
  base_font = font_collection("Inter", "system-ui", "sans-serif"),
  heading_font = font_collection("Bricolage Grotesque", "Inter", "sans-serif"),
  font_scale = 0.95
)

# ---- catálogos (los mismos del servicio de la hoja) ---------------------------------------------------------------
CATEGORIAS <- c("Bache", "Luminaria apagada", "Fuga de agua", "Basura", "Semáforo o señal", "Otro")
CAT_CORTA  <- c("Bache" = "Bache", "Luminaria apagada" = "Luminaria", "Fuga de agua" = "Fuga de agua",
                "Basura" = "Basura", "Semáforo o señal" = "Semáforo", "Otro" = "Otro")
CAT_ICONO  <- c("Bache" = "cone-striped", "Luminaria apagada" = "lightbulb-off", "Fuga de agua" = "droplet-half",
                "Basura" = "trash3", "Semáforo o señal" = "stoplights", "Otro" = "chat-square-dots")
ESTADOS    <- c("Recibido", "En proceso", "Resuelto", "No procede")
ABIERTOS   <- c("Recibido", "En proceso")

# Color: cada gráfica usa UNA sola clave (tipo de reporte o estado), siempre con su leyenda.
#   Tipo   : subconjunto de Okabe-Ito, distinguible con daltonismo y con contraste sobre fondo oscuro.
#   Estado : los tonos de aviso del diseño (ámbar = llegó, cian = se trabaja, verde = quedó, gris = no procede).
CAT_COLOR <- c("Bache" = "#E69F00", "Luminaria apagada" = "#F0E442", "Fuga de agua" = "#56B4E9",
               "Basura" = "#CC79A7", "Semáforo o señal" = "#D55E00", "Otro" = "#9AA3A0")
EST_COLOR <- c("Recibido" = "#F2B84B", "En proceso" = "#5AD8E6", "Resuelto" = "#3CE856", "No procede" = "#8C938B")
SIN_DATO  <- "#3A403D"
# Escalas continuas: en fondo oscuro, más claro = más. Las dos son de viridis (se leen igual con daltonismo).
ESCALA_AVANCE <- viridisLite::viridis(9, begin = 0.18, end = 1)          # % resuelto
ESCALA_CARGA  <- viridisLite::inferno(9, begin = 0.28, end = 0.96)       # pendientes y conteos
CALOR <- c("#2A1158", "#8C2981", "#DE4968", "#FE9F6D", "#FCFDBF")              # mapa de calor (magma)

# ---- mapa base ----------------------------------------------------------------------------------------------------
# Con llave de CARTO (variable de entorno CARTO_BASEMAPS_KEY) usa sus mapas; sin llave, mapas de Esri que no la piden.
CARTO_KEY <- Sys.getenv("CARTO_BASEMAPS_KEY", "")
ATRIB_CARTO <- paste0('&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> ',
                      '&copy; <a href="https://carto.com/attributions">CARTO</a>')
pon_mapa_base <- function(m, capas = TRUE) {
  if (nzchar(CARTO_KEY)) {
    u <- function(v) sprintf("https://{s}.basemaps.cartocdn.com/%s/{z}/{x}/{y}{r}.png?key=%s", v, CARTO_KEY)
    op <- tileOptions(subdomains = "abcd", maxZoom = 20)
    m <- addTiles(m, urlTemplate = u("dark_all"), attribution = ATRIB_CARTO, group = "Oscuro", options = op)
    if (capas) m <- addTiles(m, urlTemplate = u("rastertiles/voyager"), attribution = ATRIB_CARTO, group = "Calles", options = op)
  } else {
    m <- addProviderTiles(m, providers$Esri.WorldDarkGrayCanvas, group = "Oscuro",
                          options = providerTileOptions(maxNativeZoom = 16, maxZoom = 20))
    if (capas) m <- addProviderTiles(m, providers$Esri.WorldStreetMap, group = "Calles",
                                     options = providerTileOptions(maxNativeZoom = 19, maxZoom = 20))
  }
  if (!capas) return(m)
  m <- addProviderTiles(m, providers$Esri.WorldImagery, group = "Satélite",
                        options = providerTileOptions(maxNativeZoom = 19, maxZoom = 20))
  addLayersControl(m, baseGroups = c("Oscuro", "Calles", "Satélite"), position = "bottomright",
                   options = layersControlOptions(collapsed = TRUE))
}
