# app.R · Tierra Abierta
# Reportes ciudadanos (baches, luminarias, fugas, basura) que llegan por WhatsApp y aparecen en el mapa en vivo.
# Pública y sin cuentas. Usa el sistema de diseño de Tierra 27 (www/t27), otra app de EntelequIA.
#
#   En la máquina :  Rscript arranca_local.R   (o  shiny::runApp(".", port = 8845))
#   En línea      :  Rscript deploy.R
#
# Ligas útiles:  ?folio=12 abre ese reporte · ?muestra=1 abre la muestra · ?seguir=1 hace que el mapa vuele a lo nuevo
# De dónde salen los reportes y cómo se configura: fuente.R y README.md.

app_env <- environment()
for (f in c("globals.R", "fuente.R", "utils.R", "territorio.R", "reportes.R", "ficha.R", "corte.R",
            "mod_vivo.R", "mod_avance.R", "mod_datos.R")) {
  source(f, local = app_env, encoding = "UTF-8")
}
TA_V <- format(max(file.info(c("www/ta.css", "www/ta.js", "www/t27/tierra27.css"))$mtime), "%y%m%d%H%M")   # rompe la caché del navegador

arranca_lectura()      # primera lectura y ciclo de actualización (no hace nada si no hay fuente configurada)

cabecera <- function() {
  tagList(
    tags$link(rel = "preconnect", href = "https://fonts.googleapis.com"),
    tags$link(rel = "preconnect", href = "https://fonts.gstatic.com", crossorigin = ""),
    tags$link(rel = "stylesheet", href = paste0(
      "https://fonts.googleapis.com/css2?family=Bricolage+Grotesque:opsz,wght@12..96,500;12..96,700;12..96,800",
      "&family=Inter:wght@400;500;600;700&family=JetBrains+Mono:wght@500;700;800&display=swap")),
    tags$link(rel = "stylesheet", href = paste0("t27/tierra27.css?v=", TA_V)),
    tags$link(rel = "stylesheet", href = paste0("ta.css?v=", TA_V)),
    tags$link(rel = "icon", type = "image/png", href = "t27/entelequia-icon.png"),
    tags$meta(name = "robots", content = "noindex, nofollow"),
    tags$meta(name = "theme-color", content = BG),
    tags$meta(name = "description", content = "Reportes ciudadanos por WhatsApp, en el mapa y en vivo."),
    tags$meta(property = "og:title", content = "Tierra Abierta · reportes ciudadanos en vivo"),
    tags$meta(property = "og:description",
              content = "Baches, luminarias, fugas y basura reportados por WhatsApp, con foto y ubicación. Mira en qué va cada uno."),
    tags$script(src = paste0("ta.js?v=", TA_V))
  )
}
marca <- function() {
  tags$span(class = "t27-marca",
            tags$img(src = "t27/entelequia-logo-blanco.png", alt = "EntelequIA"),
            tags$span(class = "t27-marca-n", "TIERRA", tags$b("ABIERTA")))
}

ui <- page_navbar(
  title = marca(), id = "main_tabs", theme = tema, fillable = FALSE, lang = "es",
  window_title = "Tierra Abierta · reportes ciudadanos",
  navbar_options = navbar_options(bg = BG, theme = "dark", underline = FALSE),
  header = tags$head(cabecera()),
  nav_panel("En vivo", value = "vivo", vivo_ui("vivo")),
  nav_panel("Avance", value = "avance", avance_ui("avance")),
  nav_panel("Datos", value = "datos", datos_ui("datos")),
  nav_panel("Cómo reportar", value = "reportar", reportar_ui("reportar")),
  nav_spacer(),
  nav_item(div(class = "t27-cuenta", uiOutput("estado_fuente", inline = TRUE))),
  footer = tags$footer(
    class = "ta-pie",
    tags$span("Tierra Abierta, de EntelequIA."),
    tags$span("Mapa base: OpenStreetMap y CARTO. Límites: geoBoundaries. Países: Natural Earth.")
  )
)

server <- function(input, output, session) {
  session$allowReconnect(TRUE)
  .ta$sesiones <- .ta$sesiones + 1L
  session$onSessionEnded(function() .ta$sesiones <- max(0L, .ta$sesiones - 1L))
  if (fuente_viva()) pide()                      # al llegar alguien: lectura fresca si la última ya es vieja

  session$sendCustomMessage("ta_hora", as.numeric(Sys.time()))   # la hora del servidor, para que «hace 5 min» no dependa del reloj de cada teléfono
  tz <- reactive(zona_ok(input$tz))              # la zona horaria del navegador (la manda www/ta.js)
  modo <- reactiveVal(if (fuente_viva()) "vivo" else "muestra")
  # la muestra sólo cambia cada cinco minutos: el contador evita redibujar todo cuando no cambió nada
  tramo <- reactiveVal(floor(as.numeric(Sys.time()) / 300))
  observe({ invalidateLater(30000, session); tramo(floor(as.numeric(Sys.time()) / 300)) })
  datos <- reactive({
    if (identical(modo(), "muestra")) { tramo(); muestra() } else { PULSO(); reportes_vivos() }
  })

  # ---- lo que acaba de llegar (para el pulso del mapa y el aviso) -------------------------------------------------
  vistos <- reactiveVal(NULL)
  nuevos <- reactiveVal(list(n = 0L, folios = integer()))
  observe({
    d <- datos(); m <- modo(); antes <- isolate(vistos())
    if (!is.null(antes) && identical(antes$modo, m)) {
      f <- setdiff(d$FOLIO, antes$folios)
      f <- f[d$CUANDO[match(f, d$FOLIO)] > Sys.time() - 1800]
      if (length(f)) nuevos(list(n = isolate(nuevos())$n + 1L, folios = f))
    }
    vistos(list(modo = m, folios = d$FOLIO))
  })

  # ---- ficha de un reporte ----------------------------------------------------------------------------------------
  abierto <- reactiveVal(NA_integer_)
  ir_a <- reactiveVal(NULL)
  abrir <- function(folio) {
    folio <- suppressWarnings(as.integer(folio))
    d <- isolate(datos())
    r <- if (length(folio) == 1 && !is.na(folio)) d[FOLIO == folio] else d[0]
    if (nrow(r) != 1) {
      showNotification("Ese reporte no está disponible.", type = "warning", duration = 5)
      return(invisible(FALSE))
    }
    abierto(folio)
    showModal(modalDialog(
      title = tagList(chip_cat(r$CATEGORIA), tags$span(class = "ta-ficha-folio", paste("Folio", r$FOLIO))),
      ficha_reporte(r, d, isolate(tz()), "ver_folio"),
      size = "l", easyClose = TRUE,
      footer = tagList(
        if (r$UBI) actionButton("ir_mapa", "Ver en el mapa", class = "btn-default"),
        if (r$UBI) tags$a(class = "btn btn-default", href = liga_mapa(r$LAT, r$LNG), target = "_blank", rel = "noopener", "Cómo llegar"),
        tags$button(type = "button", class = "btn btn-default", onclick = sprintf("taCopia(%d, this)", r$FOLIO), "Copiar liga"),
        modalButton("Cerrar")
      )
    ))
    invisible(TRUE)
  }
  observeEvent(input$ver_folio, abrir(input$ver_folio))
  observeEvent(input$ir_mapa, {
    f <- abierto(); removeModal()
    nav_select("main_tabs", "vivo", session = session)
    ir_a(list(folio = f, n = as.numeric(Sys.time())))
  })

  # ---- liga directa: ?folio=12 abre ese reporte; ?muestra=1 abre la muestra ---------------------------------------
  pendiente <- reactiveVal(NULL)
  seguir_ini <- reactiveVal(FALSE)
  observeEvent(session$clientData$url_search, {
    q <- parseQueryString(session$clientData$url_search %||% "")
    if (isTRUE(q$muestra %in% c("1", "si", "sí"))) modo("muestra")
    if (isTRUE(q$seguir %in% c("1", "si", "sí"))) seguir_ini(TRUE)
    f <- suppressWarnings(as.integer(q$folio %||% NA))
    if (length(f) == 1 && !is.na(f) && f > 0) pendiente(f)
  }, once = TRUE)
  observe({
    f <- pendiente(); req(f)
    d <- datos(); LATIDO()
    if (f %in% d$FOLIO) {
      pendiente(NULL)
      isolate({ abrir(f); ir_a(list(folio = f, n = as.numeric(Sys.time()))) })
    } else if (identical(isolate(modo()), "muestra") || isTRUE(estado_fuente()$ok)) {
      pendiente(NULL)
      showNotification(sprintf("El reporte %d no está en el mapa (puede que todavía no se publique).", f), type = "warning", duration = 8)
    }
  })

  # ---- estado de la conexión, arriba a la derecha -----------------------------------------------------------------
  # Se revisa cada pocos segundos, pero sólo se redibuja cuando cambia (si no, el punto que pulsa daría saltos).
  rotulo <- reactiveVal(rotulo_fuente(if (fuente_viva()) "vivo" else "muestra"))
  observe({ LATIDO(); invalidateLater(6000, session); rotulo(rotulo_fuente(modo())) })
  output$estado_fuente <- renderUI({
    r <- rotulo()
    tags$span(class = paste("t27-lugar", if (nzchar(r$clase)) paste0("ta-lugar-", r$clase)), title = r$nota, r$texto)
  })

  vivo_server("vivo", datos, tz, modo, abrir, nuevos, ir_a, seguir_ini, rotulo)
  avance_server("avance", datos, tz, abrir)
  datos_server("datos", datos, tz, abrir)
  reportar_server("reportar")
}

shinyApp(ui, server)
