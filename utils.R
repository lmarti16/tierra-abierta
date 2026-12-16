# utils.R · piezas de pantalla y de texto que usan todos los módulos

# ---- encabezado de pestaña y ayuda (mismas piezas que Tierra 27) --------------------------------------------------
t27_head <- function(kicker, title, lede = NULL, ...) {
  acciones <- Filter(Negate(is.null), list(...))
  tags$header(
    class = "t27-head",
    div(class = "t27-head-txt",
        div(class = "t27-kicker", kicker),
        tags$h1(class = "t27-h1", title),
        if (!is.null(lede)) tags$p(class = "t27-lede", lede)),
    if (length(acciones)) div(class = "t27-head-acc", acciones)
  )
}

ayuda <- function(que, como, para) {
  tags$details(
    class = "t27-ayuda",
    tags$summary(tags$span(class = "t27-ayuda-i", `aria-hidden` = "true", "?"), tags$span("Cómo leer esta pantalla")),
    div(class = "t27-ayuda-grid",
        div(class = "t27-ayuda-item", div(class = "t27-ayuda-k", "Qué muestra"), tags$p(que)),
        div(class = "t27-ayuda-item", div(class = "t27-ayuda-k", "Cómo leerlo"), tags$p(como)),
        div(class = "t27-ayuda-item", div(class = "t27-ayuda-k", "Para qué sirve"), tags$p(para)))
  )
}

tarjeta <- function(titulo = NULL, nota = NULL, ..., clase = NULL, acciones = NULL) {
  div(class = paste("card-panel", clase),
      if (!is.null(titulo) || !is.null(acciones))
        div(class = "ta-cab",
            div(if (!is.null(titulo)) tags$h2(class = "blockTitle", titulo),
                if (!is.null(nota)) div(class = "smallHelp", nota)),
            if (!is.null(acciones)) div(class = "ta-cab-acc", acciones)),
      ...)
}

# Una cifra de la fila de cifras. `id` deja animar el cambio (www/ta.js cuenta de la cifra anterior a la nueva).
cifra <- function(id, etiqueta, valor, nota = NULL, sufijo = "", decimales = 0) {
  txt <- if (is.na(valor)) "—" else paste0(formatC(valor, format = "f", digits = decimales, big.mark = ","), sufijo)
  div(class = "kpi",
      div(class = "t", etiqueta),
      div(class = "v", `data-k` = id, `data-v` = if (is.na(valor)) "" else valor, `data-d` = decimales, `data-suf` = sufijo, txt),
      if (!is.null(nota)) div(class = "s", nota))
}

icono <- function(nombre, ...) {
  tryCatch(bsicons::bs_icon(nombre, ...), error = function(e) tags$span(class = "ta-ico-falta"))
}

# El botón que abre WhatsApp. Si la instalación no tiene número (TA_WA_NUMERO), no se dibuja.
boton_wa <- function(texto = "Reportar por WhatsApp", clase = "btn btn-accent", liga = WA_LIGA) {
  if (!nzchar(liga)) return(NULL)
  tags$a(class = clase, href = liga, target = "_blank", rel = "noopener", icono("whatsapp"), texto)
}

# ---- gráficas -----------------------------------------------------------------------------------------------------
t27_layout <- function(p) {
  eje <- list(gridcolor = GRID, zerolinecolor = AXIS, linecolor = AXIS, tickfont = list(color = TXT_SEC, size = 11.5))
  p <- plotly::layout(
    p, paper_bgcolor = "rgba(0,0,0,0)", plot_bgcolor = "rgba(0,0,0,0)",
    font = list(family = FONT_BODY, color = TXT_SEC, size = 12.5), separators = ".,",
    xaxis = eje, yaxis = eje,
    legend = list(font = list(color = TXT_SEC, size = 12), bgcolor = "rgba(0,0,0,0)"),
    hoverlabel = list(bgcolor = "#121514", bordercolor = BORDER_2, font = list(family = FONT_BODY, color = TXT, size = 12.5))
  )
  plotly::config(p, displayModeBar = FALSE, locale = "es")
}
grafica_vacia <- function(texto = "Todavía no hay datos para esta gráfica.") {
  plotly::plot_ly(type = "scatter", mode = "markers") |>
    plotly::layout(annotations = list(list(text = texto, showarrow = FALSE, font = list(color = MUTED, size = 13),
                                           xref = "paper", yref = "paper", x = 0.5, y = 0.5)),
                   xaxis = list(visible = FALSE), yaxis = list(visible = FALSE)) |>
    t27_layout()
}

# ---- texto --------------------------------------------------------------------------------------------------------
esc <- function(x) htmltools::htmlEscape(as.character(x %||% ""), attribute = TRUE)
num <- function(x, d = 0) ifelse(is.na(x), "—", formatC(x, format = "f", digits = d, big.mark = ","))
pct <- function(x, d = 0) ifelse(is.na(x), "—", paste0(formatC(100 * x, format = "f", digits = d), "%"))
plural <- function(n, uno, varios) paste(num(n), if (isTRUE(n == 1)) uno else varios)

MESES <- c("ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic")
zona_ok <- function(tz) if (is.character(tz) && length(tz) == 1 && nzchar(tz) && tz %in% OlsonNames()) tz else ZONA

# «hace 5 min», «hace 3 h», «ayer», «hace 4 días»
hace <- function(t, ahora = Sys.time()) {
  s <- as.numeric(difftime(ahora, t, units = "secs"))
  out <- ifelse(is.na(s), "",
         ifelse(s < 50, "hace un momento",
         ifelse(s < 3600, paste("hace", pmax(1, round(s / 60)), "min"),
         ifelse(s < 86400, paste("hace", round(s / 3600), "h"),
         ifelse(s < 172800, "ayer", paste("hace", round(s / 86400), "días"))))))
  out
}
# «16 dic, 13:05» en la zona horaria de quien mira
fecha_txt <- function(t, tz = ZONA, hora = TRUE) {
  if (!length(t)) return(character())
  lt <- as.POSIXlt(t, tz = tz)
  out <- paste(lt$mday, MESES[lt$mon + 1L])
  if (hora) out <- paste0(out, ", ", sprintf("%02d:%02d", lt$hour, lt$min))
  out[is.na(t)] <- ""
  out
}
dia_de <- function(t, tz = ZONA) as.Date(format(t, tz = tz, format = "%Y-%m-%d"))
# Un lapso en días, dicho como se dice: «menos de una hora», «5 horas», «3.4 días», «13 días»
dias_txt <- function(d) {
  h <- round(d * 24)
  f <- ifelse(!is.na(d) & d >= 10, formatC(d, format = "f", digits = 0), formatC(d, format = "f", digits = 1))
  ifelse(is.na(d), "—",
  ifelse(d * 24 < 1, "menos de una hora",
  ifelse(d < 1, ifelse(h == 1, "1 hora", paste(h, "horas")),
  ifelse(f == "1.0", "1 día", paste(f, "días")))))
}
# Distancia en kilómetros entre dos puntos (fórmula del semiverseno)
km_entre <- function(lat1, lng1, lat2, lng2) {
  r <- pi / 180
  2 * 6371 * asin(pmin(1, sqrt(sin((lat2 - lat1) * r / 2)^2 + cos(lat1 * r) * cos(lat2 * r) * sin((lng2 - lng1) * r / 2)^2)))
}
# Los mapas no atrapan la rueda ni el dedo mientras se recorre la página (la función vive en www/ta.js)
mapa_suelto <- function(m) htmlwidgets::onRender(m, "function(el, x) { if (window.taMapa) window.taMapa(this, el); }")

# En las tablas, un lapso de menos de 0.1 días no se escribe «0»: se dice que fue menos de eso
JS_DIAS <- htmlwidgets::JS("function(d, tipo) { if (tipo !== 'display' || d === null || d === '') return d; return d < 0.05 ? '&lt;0.1' : (+d).toFixed(1); }")

# ---- piezas de un reporte -----------------------------------------------------------------------------------------
punto_cat <- function(cat) tags$span(class = "ta-punto", style = paste0("background:", CAT_COLOR[[cat]] %||% SIN_DATO))
chip_cat <- function(cat) tags$span(class = "ta-chip", punto_cat(cat), CAT_CORTA[[cat]] %||% cat)
pill_estado <- function(estado) {
  col <- EST_COLOR[[estado]] %||% SIN_DATO
  tags$span(class = "ta-estado", style = sprintf("--e:%s", col), estado)
}
# Lo mismo, como texto HTML (para los globos del mapa y las tablas)
chip_cat_html <- function(cat) sprintf('<span class="ta-chip"><span class="ta-punto" style="background:%s"></span>%s</span>',
                                       unname(CAT_COLOR[cat]), esc(unname(CAT_CORTA[cat])))
pill_estado_html <- function(estado) sprintf('<span class="ta-estado" style="--e:%s">%s</span>', unname(EST_COLOR[estado]), esc(estado))

liga_mapa <- function(lat, lng) sprintf("https://www.google.com/maps?q=%.6f,%.6f", lat, lng)
