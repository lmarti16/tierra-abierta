# mod_vivo.R · «En vivo»: el mapa de reportes, lo último que llegó y los problemas que varias personas repiten

# Cada burbuja de agrupación del mapa es una dona con la mezcla de colores de los puntos que contiene
JS_DONA <- htmlwidgets::JS("function(cluster){
  var ms = cluster.getAllChildMarkers(), n = ms.length, c = {}, orden = [];
  for (var i = 0; i < n; i++) { var k = ms[i].options.fillColor || '#8C938B'; if (!c[k]) { c[k] = 0; orden.push(k); } c[k]++; }
  orden.sort(function(a, b){ return c[b] - c[a]; });
  var s = n < 10 ? 36 : n < 100 ? 44 : 52, r = s / 2, g = 5, R = r - g / 2 - 1, C = 2 * Math.PI * R, off = 0, arcos = '';
  orden.forEach(function(k){
    var f = c[k] / n * C;
    arcos += '<circle r=\"' + R + '\" cx=\"' + r + '\" cy=\"' + r + '\" fill=\"none\" stroke=\"' + k + '\" stroke-width=\"' + g + '\" stroke-dasharray=\"' + f + ' ' + (C - f) + '\" stroke-dashoffset=\"' + (-off) + '\" transform=\"rotate(-90 ' + r + ' ' + r + ')\"/>';
    off += f;
  });
  var html = '<svg width=\"' + s + '\" height=\"' + s + '\" viewBox=\"0 0 ' + s + ' ' + s + '\"><circle r=\"' + (r - 1) + '\" cx=\"' + r + '\" cy=\"' + r + '\" fill=\"#0E1110\" fill-opacity=\".94\"/>' + arcos +
    '<text x=\"50%\" y=\"50%\" text-anchor=\"middle\" dominant-baseline=\"central\" fill=\"#EEF1EC\" font-family=\"Inter,sans-serif\" font-weight=\"800\" font-size=\"' + (n < 100 ? 13 : 12) + '\">' + n + '</text></svg>';
  return L.divIcon({ html: html, className: 'ta-dona', iconSize: L.point(s, s) });
}")

vivo_ui <- function(id) {
  ns <- NS(id)
  tagList(
    t27_head(
      uiOutput(ns("rotulo"), inline = TRUE), "Lo que la gente reporta, en el mapa",
      "Baches, luminarias apagadas, fugas, basura. Cada punto llegó por WhatsApp con su ubicación y su foto, sin descargar nada. El mapa se actualiza solo.",
      boton_wa()
    ),
    uiOutput(ns("aviso")),
    uiOutput(ns("cifras"), class = "ta-espera ta-espera-cifras"),
    tags$details(class = "ta-filtros-d", open = NA, tags$summary(icono("sliders"), "Filtros"),      # en el celular abre plegado
    div(class = "ta-filtros",
        div(class = "ta-f ta-f-tipo", div(class = "t27-lbl", "Tipo de reporte"),
            div(class = "ta-chips", checkboxGroupInput(
              ns("cats"), NULL, inline = TRUE, selected = CATEGORIAS, choiceValues = as.list(CATEGORIAS),
              choiceNames = lapply(CATEGORIAS, function(k) tagList(punto_cat(k), CAT_CORTA[[k]]))))),
        div(class = "ta-f", div(class = "t27-lbl", "Estado"),
            div(class = "segmented-tabs", radioButtons(ns("estado"), NULL, inline = TRUE,
              choices = c("Todos" = "todos", "Sin atender" = "Recibido", "En proceso" = "En proceso", "Resueltos" = "Resuelto")))),
        div(class = "ta-f", div(class = "t27-lbl", "Periodo"),
            div(class = "segmented-tabs", radioButtons(ns("periodo"), NULL, inline = TRUE,
              choices = c("Hoy" = "1", "7 días" = "7", "30 días" = "30", "Todo" = "0"), selected = "0"))),
        div(class = "ta-f ta-f-lugar", div(class = "t27-lbl", "Ir a"),
            selectInput(ns("lugar"), NULL, choices = c("Todo el mapa" = ""), selectize = FALSE, width = "100%"))
    )),
    div(class = "ta-dos",
        tarjeta(
          clase = "ta-mapa-card", titulo = "Mapa de reportes", nota = textOutput(ns("nota_mapa"), inline = TRUE),
          acciones = tagList(
            div(class = "segmented-tabs ta-seg-s", radioButtons(ns("color"), NULL, inline = TRUE, choices = c("Por tipo" = "cat", "Por estado" = "est"))),
            div(class = "segmented-tabs ta-seg-s", radioButtons(ns("ver"), NULL, inline = TRUE, choices = c("Puntos" = "puntos", "Calor" = "calor")))),
          div(class = "ta-mapa", leafletOutput(ns("mapa"), height = "100%")),
          uiOutput(ns("leyenda")),
          div(class = "ta-seguir", bslib::input_switch(ns("seguir"), "Seguir lo nuevo: el mapa vuela a cada reporte que llega", FALSE))
        ),
        tarjeta(clase = "ta-lista-card", titulo = "Lo último que llegó", nota = "Toca un reporte para ver la foto, el video y en qué va.",
                uiOutput(ns("lista"), class = "ta-espera ta-espera-lista"))
    ),
    div(class = "ta-dos ta-dos-b",
        tarjeta(titulo = "El mismo problema, varias personas",
                nota = sprintf("Los reportes del mismo tipo a menos de %d metros cuentan como un solo problema. Entre más personas lo repiten, más urge.", RADIO_COTEJO),
                uiOutput(ns("repetidos"))),
        tarjeta(titulo = "Qué se reporta más", nota = "Reportes por tipo, con los filtros de arriba.",
                plotlyOutput(ns("por_tipo"), height = "290px"))
    )
  )
}

vivo_server <- function(id, datos, tz, modo, abrir, nuevos, ir_a, seguir_ini = reactive(FALSE), rotulo = reactive(rotulo_fuente(modo()))) {
  moduleServer(id, function(input, output, session) {
    ns <- session$ns
    # Las cifras que dependen de la hora (últimas 24 horas, rezago) se recalculan cada dos minutos. Las listas no
    # dependen del reloj: su «hace 5 min» lo mantiene al día el navegador (www/ta.js), sin redibujar nada.
    reloj <- reactive({ invalidateLater(120000, session); Sys.time() })
    observeEvent(seguir_ini(), if (isTRUE(seguir_ini())) bslib::update_switch("seguir", value = TRUE, session = session))   # liga con ?seguir=1

    # ---- lo que se ve con los filtros -----------------------------------------------------------------------------
    vista <- reactive({
      d <- datos()
      d <- d[CATEGORIA %in% (input$cats %||% character())]
      est <- input$estado %||% "todos"
      if (est != "todos") d <- d[ESTADO == est]
      per <- as.numeric(input$periodo %||% "0")
      if (per == 1) d <- d[dia_de(CUANDO, tz()) == dia_de(Sys.time(), tz())]
      else if (per > 0) d <- d[CUANDO >= Sys.time() - per * 86400]
      d
    })
    observeEvent(input$ver_folio, abrir(input$ver_folio))

    # el rótulo de arriba dice qué se está viendo: reportes reales en vivo, la muestra o un corte de conexión
    output$rotulo <- renderUI({
      r <- rotulo()
      tags$span(class = paste("ta-rotulo", r$clase), title = r$nota, r$texto)
    })

    # ---- avisos ---------------------------------------------------------------------------------------------------
    # qué aviso toca. Se guarda aparte para no redibujarlo en cada lectura si sigue siendo el mismo.
    aviso <- reactiveVal("")
    observe({
      d <- datos(); LATIDO(); e <- estado_fuente()
      aviso(if (identical(modo(), "muestra")) "muestra"
            else if (!nrow(d) && nzchar(e$error)) "error"
            else if (!nrow(d)) "vacio"
            else if (nrow(d) < 15) paste("pocos", nrow(d))
            else "")
    })
    output$aviso <- renderUI({
      cual <- aviso(); d <- isolate(datos())
      if (identical(cual, "muestra")) {
        return(div(class = "ta-aviso ta-aviso-muestra", icono("stars"),
                   div(tags$b("Estás viendo una muestra."), " Son reportes simulados en varias ciudades, para conocer la app. No son reportes de personas reales."),
                   if (fuente_viva()) actionButton(ns("a_vivo"), "Ver los reportes reales", class = "btn-default btn-sm")))
      }
      if (identical(cual, "error")) {
        return(div(class = "ta-aviso ta-aviso-error", icono("wifi-off"),
                   div(tags$b("No pudimos leer los reportes."), " Se vuelve a intentar solo en unos segundos."),
                   actionButton(ns("a_muestra"), "Ver una muestra", class = "btn-default btn-sm")))
      }
      if (identical(cual, "vacio")) {
        return(div(class = "ta-aviso", icono("megaphone"),
                   div(tags$b("Todavía no hay reportes."), sprintf(" Sé la primera persona: escribe «%s» por WhatsApp y manda la ubicación y una foto.", PALABRA)),
                   actionButton(ns("a_muestra"), "Ver una muestra", class = "btn-default btn-sm")))
      }
      if (startsWith(cual, "pocos")) {
        return(div(class = "ta-aviso ta-aviso-suave", icono("info-circle"),
                   div(sprintf("%s %s. ", if (nrow(d) == 1) "Va" else "Van", plural(nrow(d), "reporte real", "reportes reales")),
                       "Si quieres ver cómo se ve la app con más datos, abre la muestra."),
                   actionButton(ns("a_muestra"), "Ver una muestra", class = "btn-default btn-sm")))
      }
      NULL
    })
    observeEvent(input$a_muestra, modo("muestra"))
    observeEvent(input$a_vivo, modo("vivo"))

    # ---- cifras ---------------------------------------------------------------------------------------------------
    output$cifras <- renderUI({
      r <- resumen(datos(), reloj())
      div(class = "kpiRow ta-cifras",
          cifra("total", "Reportes", r$total, if (r$personas > 0) paste("de", plural(r$personas, "persona", "personas")) else "todavía ninguno"),
          cifra("ult24", "Últimas 24 horas", r$ult24, "llegaron en el último día"),
          cifra("recibidos", "Sin atender", r$recibidos, if (r$rezago > 0) sprintf("%s con más de %d días abiertos", num(r$rezago), DIAS_REZAGO) else "ninguno lleva más de una semana"),
          cifra("proceso", "En proceso", r$proceso, "ya los trabaja la autoridad"),
          cifra("pct", "Resueltos", if (is.na(r$pct_resuelto)) NA else round(100 * r$pct_resuelto), sufijo = "%",
                nota = if (is.na(r$mediana_dias)) sprintf("%s de los que proceden", num(r$resueltos))
                       else sprintf("%s reportes; lo normal es tardar %s", num(r$resueltos), dias_txt(r$mediana_dias))))
    })

    # ---- mapa -----------------------------------------------------------------------------------------------------
    output$mapa <- renderLeaflet({
      leaflet(options = leafletOptions(minZoom = 2, worldCopyJump = TRUE)) |>
        pon_mapa_base() |>
        setView(lng = -60, lat = 8, zoom = 3) |>
        addScaleBar(position = "bottomleft", options = scaleBarOptions(imperial = FALSE)) |>
        leaflet.extras::addFullscreenControl(position = "topleft") |>
        leaflet.extras::addSearchOSM(options = leaflet.extras::searchOptions(
          collapsed = TRUE, zoom = 16, hideMarkerOnCollapse = TRUE, autoCollapse = TRUE, textPlaceholder = "Busca una calle o una ciudad")) |>
        leaflet.extras::addControlGPS(options = leaflet.extras::gpsOptions(position = "topleft", activate = FALSE, autoCenter = TRUE, maxZoom = 16, setView = TRUE)) |>
        mapa_suelto()
    })
    listo <- reactiveVal(FALSE)
    observeEvent(input$mapa_zoom, listo(TRUE), once = TRUE)

    encuadra <- function(d) {
      d <- d[UBI == TRUE]
      if (!nrow(d)) return(invisible())
      p <- leafletProxy("mapa", session)
      if (diff(range(d$LAT)) < 0.004 && diff(range(d$LNG)) < 0.004) setView(p, mean(d$LNG), mean(d$LAT), zoom = 15)
      else fitBounds(p, min(d$LNG), min(d$LAT), max(d$LNG), max(d$LAT),      # deja libre el lado de los botones del mapa
                     options = list(paddingTopLeft = c(72, 36), paddingBottomRight = c(48, 44), maxZoom = 15))
      invisible()
    }
    # al abrir (y al cambiar entre reportes reales y muestra) el mapa se acomoda a lo que hay
    encuadrado <- reactiveVal("")
    observe({
      req(listo()); d <- datos(); m <- modo()
      if (!identical(isolate(encuadrado()), m) && nrow(d[UBI == TRUE])) { encuadra(d); encuadrado(m) }
    })
    observe({
      d <- datos()
      n <- d[!is.na(PAIS), .N, by = PAIS][order(-N)]
      op <- c("Todo el mapa" = "", stats::setNames(n$PAIS, sprintf("%s (%s)", nombre_pais(n$PAIS), num(n$N))))
      act <- isolate(input$lugar) %||% ""
      updateSelectInput(session, "lugar", choices = op, selected = if (act %in% op) act else "")
    })
    observeEvent(input$lugar, {
      req(listo()); d <- datos()
      encuadra(if (nzchar(input$lugar)) d[PAIS == input$lugar] else d)
    }, ignoreInit = TRUE)

    observe({
      req(listo())
      d <- vista()[UBI == TRUE]
      por <- input$color %||% "cat"; ver <- input$ver %||% "puntos"
      p <- leafletProxy("mapa", session) |> clearGroup("puntos") |> clearGroup("calor")
      if (!nrow(d)) return()
      if (ver == "calor") {
        leaflet.extras::addHeatmap(p, lng = d$LNG, lat = d$LAT, intensity = rep(1, nrow(d)), radius = 17, blur = 22, max = 2.5,
                                   minOpacity = 0.3, gradient = CALOR, group = "calor")
      } else {
        addCircleMarkers(
          p, lng = d$LNG, lat = d$LAT, layerId = paste0("r", d$FOLIO), group = "puntos",
          radius = 7, stroke = TRUE, color = MAP_STROKE, weight = 1.4, opacity = 1,
          fillColor = if (por == "est") unname(EST_COLOR[d$ESTADO]) else unname(CAT_COLOR[d$CATEGORIA]), fillOpacity = 0.95,
          label = sprintf("%s · %s", unname(CAT_CORTA[d$CATEGORIA]), d$ESTADO),
          clusterOptions = markerClusterOptions(maxClusterRadius = 46, showCoverageOnHover = FALSE, spiderfyOnMaxZoom = TRUE,
                                                disableClusteringAtZoom = 15, chunkedLoading = TRUE, iconCreateFunction = JS_DONA)
        )
      }
    })
    # el globo se arma al tocar el punto (así el mapa no carga miles de globos de una vez)
    observeEvent(input$mapa_marker_click, {
      id <- input$mapa_marker_click$id
      req(is.character(id), grepl("^[rn][0-9]+$", id))
      r <- datos()[FOLIO == as.integer(sub("^.", "", id))]
      req(nrow(r) == 1, r$UBI)
      leafletProxy("mapa", session) |> clearPopups() |>
        addPopups(r$LNG, r$LAT, globo_html(r, tz(), ns("ver_folio")), options = popupOptions(maxWidth = 270, minWidth = 220))
    })
    output$nota_mapa <- renderText({
      v <- vista(); con <- sum(v$UBI); sin <- nrow(v) - con
      paste0(plural(con, "reporte", "reportes"), " en el mapa",
             if (sin > 0) sprintf(" · %s sin ubicación (%s en la lista)", num(sin), if (sin == 1) "está" else "están") else "")
    })
    output$leyenda <- renderUI({
      v <- vista()[UBI == TRUE]
      if (identical(input$ver, "calor")) {
        return(div(class = "ta-leyenda", tags$span("Menos reportes"),
                   tags$span(class = "ta-ley-grad", style = sprintf("background:linear-gradient(90deg,%s)", paste(CALOR, collapse = ","))),
                   tags$span("Más reportes")))
      }
      if (identical(input$color, "est")) { claves <- ESTADOS; col <- EST_COLOR; n <- table(factor(v$ESTADO, ESTADOS)) }
      else { claves <- CATEGORIAS; col <- CAT_COLOR; n <- table(factor(v$CATEGORIA, CATEGORIAS)) }
      div(class = "ta-leyenda", lapply(claves, function(k) {
        tags$span(class = paste("ta-ley", if (n[[k]] == 0) "cero"), tags$i(style = paste0("background:", col[[k]])), k, tags$b(num(n[[k]])))
      }))
    })

    # ---- lo nuevo: pulso en el mapa, aviso y, si se pidió, vuelo -------------------------------------------------
    t_pulso <- reactiveVal(NA_real_)
    marca <- function(r, volar = FALSE, zoom = 16) {
      r <- r[UBI == TRUE]
      if (!nrow(r) || !isolate(listo())) return(invisible())
      p <- leafletProxy("mapa", session) |> clearGroup("nuevos") |>
        leaflet.extras::addPulseMarkers(lng = r$LNG, lat = r$LAT, layerId = paste0("n", r$FOLIO), group = "nuevos",
                                        icon = leaflet.extras::makePulseIcon(color = TXT, iconSize = 14, heartbeat = 1.3))
      if (volar) flyTo(p, r$LNG[1], r$LAT[1], zoom = max(zoom, isolate(input$mapa_zoom) %||% zoom))
      t_pulso(as.numeric(Sys.time()))
      invisible()
    }
    observeEvent(nuevos(), {
      f <- nuevos()$folios; req(length(f))
      r <- datos()[FOLIO %in% f]; req(nrow(r) > 0)
      marca(r, volar = isTRUE(input$seguir))
      for (i in seq_len(min(nrow(r), 3))) {
        showNotification(tagList(tags$b("Nuevo reporte: "), unname(CAT_CORTA[r$CATEGORIA[i]]),
                                 if (nzchar(r$DESCRIPCION[i])) tags$div(class = "ta-noti-d", r$DESCRIPCION[i])),
                         duration = 7, type = "message")
      }
    })
    observeEvent(ir_a(), {
      r <- datos()[FOLIO == ir_a()$folio]; req(nrow(r) == 1)
      marca(r, volar = TRUE, zoom = 17)
    })
    observe({
      invalidateLater(8000, session)
      t <- isolate(t_pulso())
      if (!is.na(t) && as.numeric(Sys.time()) - t > 40) { leafletProxy("mapa", session) |> clearGroup("nuevos"); t_pulso(NA_real_) }
    })

    # ---- lista ----------------------------------------------------------------------------------------------------
    output$lista <- renderUI({
      v <- vista(); ahora <- Sys.time(); d <- head(v, 40)
      if (!nrow(d)) return(div(class = "ta-vacio", icono("inbox"), tags$span(if (nrow(datos())) "Ningún reporte coincide con los filtros." else "Aquí aparecerán los reportes conforme lleguen.")))
      recientes <- isolate(nuevos())$folios
      tagList(
        div(class = "ta-lista", lapply(seq_len(nrow(d)), function(i) item_reporte(d[i], ns("ver_folio"), ahora, nuevo = d$FOLIO[i] %in% recientes))),
        if (nrow(v) > nrow(d)) div(class = "smallHelp ta-lista-pie", sprintf("Se muestran los %d más recientes de %s. Todos están en la pestaña Datos.", nrow(d), num(nrow(v))))
      )
    })

    # ---- problemas repetidos y tipos ------------------------------------------------------------------------------
    output$repetidos <- renderUI({
      g <- head(grupos(vista()), 6); ahora <- Sys.time()
      if (!nrow(g)) return(div(class = "ta-vacio", icono("people"), tags$span("Todavía no hay dos reportes del mismo problema. Cuando varias personas reporten lo mismo, aquí se juntan.")))
      div(class = "ta-rep", lapply(seq_len(nrow(g)), function(i) {
        x <- g[i]
        tags$button(type = "button", class = "ta-rep-i",
                    onclick = sprintf("Shiny.setInputValue('%s', %d, {priority:'event'})", ns("ver_folio"), x$FOLIO),
                    div(class = "ta-rep-n", x$N, tags$small(if (x$N == 1) "reporte" else "reportes")),
                    div(class = "ta-rep-c",
                        div(class = "ta-item-t", chip_cat(x$CATEGORIA),
                            tags$span(class = "ta-item-h", if (x$ABIERTO) tagList("abierto desde ", tags$span(`data-ts` = round(as.numeric(x$PRIMERO)), hace(x$PRIMERO, ahora)))
                                                           else "ya atendido")),
                        div(class = "ta-item-d", if (nzchar(x$DESCRIPCION)) x$DESCRIPCION else "Sin descripción"),
                        div(class = "ta-item-e", tags$span(class = "ta-mas", plural(x$PERSONAS, "persona distinta", "personas distintas")))))
      }))
    })
    output$por_tipo <- renderPlotly({
      v <- vista()
      if (!nrow(v)) return(grafica_vacia("Sin reportes con estos filtros."))
      n <- v[, .N, by = CATEGORIA][order(N)]
      plot_ly(n, y = ~factor(unname(CAT_CORTA[CATEGORIA]), levels = unname(CAT_CORTA[CATEGORIA])), x = ~N, type = "bar", orientation = "h",
              marker = list(color = unname(CAT_COLOR[n$CATEGORIA])), text = ~num(N), textposition = "outside", cliponaxis = FALSE,
              textfont = list(color = TXT, size = 12.5), hovertemplate = "%{y}: %{x} reportes<extra></extra>") |>
        layout(xaxis = list(title = "", showgrid = TRUE, zeroline = FALSE, fixedrange = TRUE),
               yaxis = list(title = "", fixedrange = TRUE), margin = list(l = 8, r = 40, t = 6, b = 28), bargap = 0.34) |>
        t27_layout()
    })
  })
}
