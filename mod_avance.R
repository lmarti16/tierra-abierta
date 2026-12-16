# mod_avance.R · «Avance»: la vista de quien atiende. Qué se resolvió, qué falta, dónde y en cuánto tiempo.

avance_ui <- function(id) {
  ns <- NS(id)
  tagList(
    t27_head(
      "Avance", "Qué se ha atendido y qué falta",
      "La misma información, vista desde el gobierno: por estado o municipio, por tipo de problema y por semana. Sirve para repartir cuadrillas y para rendir cuentas.",
      downloadButton(ns("corte"), "Descargar corte en Word", class = "btn-default")
    ),
    ayuda(
      "Todos los reportes del país elegido, agrupados por territorio, por tipo y por semana.",
      "Un reporte está resuelto cuando la autoridad lo marca así en su hoja de trabajo. El porcentaje no cuenta los que no proceden. El tiempo es el típico (la mitad tardó menos, la mitad más).",
      "Para ver dónde se junta el rezago, qué tipo de problema tarda más y si se resuelve al ritmo al que llegan los reportes."
    ),
    div(class = "ta-filtros",
        div(class = "ta-f ta-f-lugar", div(class = "t27-lbl", "País"),
            selectInput(ns("pais"), NULL, choices = c("Cargando" = ""), selectize = FALSE, width = "100%")),
        div(class = "ta-f", div(class = "t27-lbl", "Agrupar por"),
            div(class = "segmented-tabs", radioButtons(ns("nivel"), NULL, inline = TRUE, choices = NIVELES))),
        div(class = "ta-f", div(class = "t27-lbl", "Periodo"),
            div(class = "segmented-tabs", radioButtons(ns("periodo"), NULL, inline = TRUE,
              choices = c("30 días" = "30", "90 días" = "90", "Todo" = "0"), selected = "0")))
    ),
    uiOutput(ns("cifras"), class = "ta-espera ta-espera-cifras"),
    div(class = "ta-dos",
        tarjeta(
          clase = "ta-mapa-card", titulo = "Dónde está el trabajo", nota = textOutput(ns("nota_mapa"), inline = TRUE),
          acciones = div(class = "segmented-tabs ta-seg-s", radioButtons(ns("metrica"), NULL, inline = TRUE,
            choices = c("Abiertos" = "ABIERTOS", "% resuelto" = "PCT", "Reportes" = "REPORTES"))),
          div(class = "ta-mapa ta-mapa-b", leafletOutput(ns("mapa"), height = "100%"))
        ),
        tarjeta(clase = "ta-lista-card", titulo = "Por territorio", nota = "Toca un encabezado para ordenar, o un renglón para ir a ese lugar en el mapa.",
                DTOutput(ns("tabla")))
    ),
    div(class = "ta-dos ta-dos-b",
        tarjeta(titulo = "¿Se resuelve al ritmo al que llegan?", nota = "Reportes que llegaron y reportes que se resolvieron cada semana; la línea es lo que sigue abierto.",
                plotlyOutput(ns("serie"), height = "310px")),
        tarjeta(titulo = "En qué va cada tipo de problema", nota = "Reportes por tipo, partidos por estado.",
                plotlyOutput(ns("tipo_estado"), height = "310px"))
    ),
    div(class = "ta-dos ta-dos-b",
        tarjeta(titulo = "Cuánto tarda cada tipo", nota = "Días típicos entre el reporte y la solución, sólo de los ya resueltos.",
                plotlyOutput(ns("tiempos"), height = "280px")),
        tarjeta(titulo = "Lo más viejo sin resolver", nota = "Los reportes abiertos con más días. Toca uno para verlo.",
                uiOutput(ns("viejos")))
    )
  )
}

avance_server <- function(id, datos, tz, abrir) {
  moduleServer(id, function(input, output, session) {
    ns <- session$ns
    reloj <- reactive({ invalidateLater(600000, session); Sys.time() })     # el rezago se cuenta en días: basta cada diez minutos
    observeEvent(input$ver_folio, abrir(input$ver_folio))

    observe({
      d <- datos()
      n <- d[!is.na(PAIS), .N, by = PAIS][order(-N)]
      op <- if (nrow(n)) stats::setNames(n$PAIS, sprintf("%s (%s)", nombre_pais(n$PAIS), num(n$N))) else c("Sin reportes con ubicación" = "")
      act <- isolate(input$pais)
      updateSelectInput(session, "pais", choices = op, selected = if (!is.null(act) && act %in% op) act else unname(op[1]))
    })

    # los reportes del país y el periodo elegidos
    base <- reactive({
      d <- datos(); p <- input$pais %||% ""
      d <- if (nzchar(p)) d[PAIS == p] else d[0]
      per <- as.numeric(input$periodo %||% "0")
      if (per > 0) d <- d[CUANDO >= Sys.time() - per * 86400]
      d
    })
    # a qué territorio pertenece cada uno. NULL = no se pudo conseguir el mapa de ese país.
    asignado <- reactive({
      d <- base(); p <- input$pais %||% ""; req(nzchar(p))
      if (!nrow(d)) return(data.table(FOLIO = integer(), TERR_ID = character(), TERR = character()))
      niv <- input$nivel %||% "local"
      if (!limites_en_memoria(p, niv)) {            # la primera vez de un país hay que traer su mapa: se avisa
        id <- showNotification("Cargando el mapa de ese país…", duration = NULL, type = "message")
        on.exit(removeNotification(id), add = TRUE)
      }
      asigna_territorio(d, p, niv)
    })
    por_terr <- reactive({
      a <- asignado()
      if (is.null(a)) return(NULL)
      resumen_territorio(base(), a, reloj())
    })

    output$cifras <- renderUI({
      d <- base(); r <- resumen(d, reloj())
      div(class = "kpiRow ta-cifras",
          cifra("a_total", "Reportes recibidos", r$total, if (r$no_procede > 0) sprintf("%s no proceden", num(r$no_procede)) else "todos proceden"),
          cifra("a_pct", "Resueltos", if (is.na(r$pct_resuelto)) NA else round(100 * r$pct_resuelto), sufijo = "%",
                nota = sprintf("%s de %s que proceden", num(r$resueltos), num(r$total - r$no_procede))),
          if (!is.na(r$mediana_dias) && r$mediana_dias < 1)
            cifra("a_dias", "Tiempo típico", max(1, round(r$mediana_dias * 24)), sufijo = " h", nota = "del reporte a la solución")
          else
            cifra("a_dias", "Tiempo típico", if (is.na(r$mediana_dias)) NA else round(r$mediana_dias, 1), decimales = 1, sufijo = " días",
                  nota = "del reporte a la solución"),
          cifra("a_abiertos", "Siguen abiertos", r$abiertos, sprintf("%s sin atender y %s en proceso", num(r$recibidos), num(r$proceso))),
          cifra("a_rezago", "Rezago", r$rezago, sprintf("abiertos con más de %d días", DIAS_REZAGO)))
    })

    # ---- mapa por territorio --------------------------------------------------------------------------------------
    output$mapa <- renderLeaflet({
      leaflet(options = leafletOptions(minZoom = 2, worldCopyJump = TRUE)) |> pon_mapa_base(capas = FALSE) |> setView(-60, 8, 3) |> mapa_suelto()
    })
    # Dónde abre el mapa. Con municipios, si los reportes están en ciudades muy separadas, cada una se vería como un
    # punto: el mapa abre en la zona con más reportes y el resto se ve alejándolo.
    enfoque <- reactive({
      r <- por_terr(); a <- asignado()
      if (is.null(r) || !nrow(r)) return(NULL)
      todo <- list(ids = r$TERR_ID, parcial = FALSE)
      if (!identical(input$nivel %||% "local", "local") || nrow(r) < 2) return(todo)
      cen <- merge(base()[, .(FOLIO, LAT, LNG)], a, by = "FOLIO")[, .(lat = mean(LAT), lng = mean(LNG), n = .N), by = TERR_ID]
      ancla <- cen[which.max(n)]
      cen[, km := km_entre(lat, lng, ancla$lat, ancla$lng)]
      if (max(cen$km) <= 150) return(todo)
      list(ids = cen[km <= 60]$TERR_ID, parcial = TRUE)
    })
    listo <- reactiveVal(FALSE)
    observeEvent(input$mapa_zoom, listo(TRUE), once = TRUE)
    encuadre <- reactiveVal("")      # el mapa sólo se vuelve a acomodar al cambiar de país, de nivel o de periodo
    observe({
      req(listo())
      r <- por_terr(); p <- input$pais %||% ""; met <- input$metrica %||% "ABIERTOS"; niv <- input$nivel %||% "local"
      px <- leafletProxy("mapa", session) |> clearGroup("terr") |> clearGroup("fondo") |> clearControls()
      if (is.null(r) || !nrow(r) || !nzchar(p)) return()
      lim <- limites(p, niv); req(!is.null(lim))
      con <- lim$TERR_ID %in% r$TERR_ID
      g <- merge(lim[con, ], as.data.frame(r), by = c("TERR_ID", "TERR"))
      if (!nrow(g)) return()
      # de fondo, los territorios sin reportes: todos si son pocos; si son muchos, sólo los vecinos de los que sí tienen
      fondo <- if (nrow(lim) <= 400) lim[!con, ] else tryCatch({
        i <- unique(unlist(suppressMessages(sf::st_intersects(lim[con, ], lim))))
        lim[setdiff(i, which(con)), ]
      }, error = function(e) lim[0, ])
      if (nrow(fondo)) px <- addPolygons(px, data = fondo, group = "fondo", fillColor = MUTED, fillOpacity = 0.13, color = "#6E7771", weight = 1.2, opacity = 0.9,
                                         label = paste0(fondo$TERR, ": sin reportes"))
      v <- if (met == "PCT") 100 * g$PCT else g[[met]]
      if (met == "PCT") {
        pal <- colorNumeric(ESCALA_AVANCE, domain = c(0, 100), na.color = SIN_DATO)
        tit <- "% resuelto"; fmt <- labelFormat(suffix = "%")
      } else {
        pal <- colorNumeric(ESCALA_CARGA, domain = c(0, max(1, v, na.rm = TRUE)), na.color = SIN_DATO)
        tit <- if (met == "ABIERTOS") "Abiertos" else "Reportes"; fmt <- labelFormat(digits = 0)
      }
      etq <- sprintf("<b>%s</b><br>%s · %s resueltos (%s)<br>%s abiertos%s",
                     esc(g$TERR), ifelse(g$REPORTES == 1, "1 reporte", paste(num(g$REPORTES), "reportes")), num(g$RESUELTOS), pct(g$PCT), num(g$ABIERTOS),
                     ifelse(is.na(g$DIAS), "", paste0("<br>tarda ", dias_txt(g$DIAS))))
      e <- enfoque()
      caja <- sf::st_bbox(if (!is.null(e) && any(g$TERR_ID %in% e$ids)) g[g$TERR_ID %in% e$ids, ] else g)
      px <- px |> addPolygons(data = g, group = "terr", layerId = ~TERR_ID, fillColor = pal(v), fillOpacity = 0.82, color = "#0A0C0B", weight = 1,
                              label = lapply(etq, HTML), highlightOptions = highlightOptions(weight = 2.5, color = TXT, bringToFront = TRUE)) |>
        addLegend(position = "bottomright", pal = pal, values = if (met == "PCT") c(0, 100) else c(0, max(1, v, na.rm = TRUE)), title = tit,
                  labFormat = fmt, opacity = 1, bins = 4)
      clave <- paste(p, niv, input$periodo %||% "0")
      if (!identical(isolate(encuadre()), clave)) {      # un reporte nuevo redibuja los colores, pero no mueve el mapa de quien lo está viendo
        fitBounds(px, caja[["xmin"]], caja[["ymin"]], caja[["xmax"]], caja[["ymax"]], options = list(padding = c(24, 24), maxZoom = 12))
        encuadre(clave)
      }
    })
    output$nota_mapa <- renderText({
      r <- por_terr(); d <- base()
      if (is.null(r)) return("No se pudo conseguir el mapa de este país. Las cifras y las gráficas de abajo sí están completas.")
      fuera <- sum(d$UBI) - sum(r$REPORTES)
      e <- enfoque()
      paste0(plural(nrow(r), "territorio con reportes", "territorios con reportes"),
             if (fuera > 0) sprintf(" · %s quedaron fuera de los límites", plural(fuera, "reporte", "reportes")) else "",
             if (!is.null(e) && e$parcial) ". El mapa abre donde hay más reportes: aléjalo para ver el resto, o toca un renglón de la tabla para ir a ese lugar."
             else ". En gris, los que no tienen reportes.")
    })
    # tocar un renglón de la tabla lleva el mapa a ese territorio
    observeEvent(input$tabla_rows_selected, {
      r <- por_terr(); i <- input$tabla_rows_selected; p <- input$pais %||% ""
      req(listo(), !is.null(r), length(i) == 1, i <= nrow(r), nzchar(p))
      lim <- limites(p, input$nivel %||% "local"); req(!is.null(lim))
      uno <- lim[lim$TERR_ID == r$TERR_ID[i], ]; req(nrow(uno) == 1)
      caja <- sf::st_bbox(uno)
      leafletProxy("mapa", session) |>
        fitBounds(caja[["xmin"]], caja[["ymin"]], caja[["xmax"]], caja[["ymax"]], options = list(padding = c(40, 40), maxZoom = 13))
    })
    output$tabla <- renderDT({
      r <- por_terr()
      validate(need(!is.null(r), "No se pudo conseguir el mapa de este país."), need(nrow(r) > 0, "Sin reportes con ubicación en este periodo."))
      x <- r[, .(Territorio = TERR, Reportes = REPORTES, Abiertos = ABIERTOS, `% resuelto` = round(100 * PCT), `Días` = round(DIAS, 1))]
      datatable(x, rownames = FALSE, selection = "single", class = "compact hover",
                options = list(dom = "tp", pageLength = 9, order = list(list(1, "desc")), autoWidth = FALSE,
                               columnDefs = list(list(className = "dt-right", targets = 1:4), list(targets = 4, render = JS_DIAS))))
    }, server = FALSE)

    # ---- gráficas -------------------------------------------------------------------------------------------------
    output$serie <- renderPlotly({
      d <- base()[ESTADO != "No procede"]
      if (!nrow(d)) return(grafica_vacia())
      z <- tz(); lunes <- function(t) { f <- dia_de(t, z); f - (as.POSIXlt(f)$wday + 6) %% 7 }
      lleg <- d[, .(llegaron = .N), by = .(sem = lunes(CUANDO))]
      res <- d[ESTADO == "Resuelto" & !is.na(CUANDO_ATEN), .(resueltos = .N), by = .(sem = lunes(CUANDO_ATEN))]
      s <- merge(data.table(sem = seq(min(lleg$sem), max(c(lleg$sem, res$sem)), by = "week")), lleg, by = "sem", all.x = TRUE)
      s <- merge(s, res, by = "sem", all.x = TRUE)
      s[is.na(llegaron), llegaron := 0L][is.na(resueltos), resueltos := 0L]
      s[, abiertos := cumsum(llegaron) - cumsum(resueltos)]
      s[, dia := fecha_txt(as.POSIXct(format(sem), tz = z), z, hora = FALSE)][, etq := paste("semana del", dia)]
      s[, dia := factor(dia, levels = unique(dia))]
      marcas <- as.character(s$dia)[seq(1, nrow(s), by = max(1, ceiling(nrow(s) / 9)))]
      plot_ly(s, x = ~dia) |>
        add_bars(y = ~llegaron, name = "Llegaron", marker = list(color = EST_COLOR[["Recibido"]]), customdata = ~etq,
                 hovertemplate = "%{customdata}<br>llegaron %{y}<extra></extra>") |>
        add_bars(y = ~resueltos, name = "Se resolvieron", marker = list(color = EST_COLOR[["Resuelto"]]), customdata = ~etq,
                 hovertemplate = "%{customdata}<br>se resolvieron %{y}<extra></extra>") |>
        add_lines(y = ~abiertos, name = "Siguen abiertos", yaxis = "y2", line = list(color = TXT, width = 2.2, shape = "spline", smoothing = 0.5),
                  customdata = ~etq, hovertemplate = "%{customdata}<br>siguen abiertos %{y}<extra></extra>") |>
        layout(barmode = "group", bargap = 0.28,
               xaxis = list(title = "", type = "category", tickmode = "array", tickvals = marcas, ticktext = marcas, fixedrange = TRUE),
               yaxis = list(title = "Reportes por semana", rangemode = "tozero", fixedrange = TRUE),
               yaxis2 = list(title = list(text = "Abiertos", font = list(color = TXT_SEC)), overlaying = "y", side = "right", rangemode = "tozero",
                             showgrid = FALSE, fixedrange = TRUE, tickfont = list(color = TXT_SEC, size = 11.5)),
               legend = list(orientation = "h", y = 1.14, x = 0), margin = list(l = 8, r = 44, t = 8, b = 28)) |>
        t27_layout()
    })
    output$tipo_estado <- renderPlotly({
      d <- base()
      if (!nrow(d)) return(grafica_vacia())
      n <- d[, .N, by = .(CATEGORIA, ESTADO)]
      orden <- d[, .N, by = CATEGORIA][order(N)]$CATEGORIA
      p <- plot_ly()
      for (e in ESTADOS) {
        x <- n[ESTADO == e]
        y <- factor(unname(CAT_CORTA[orden]), levels = unname(CAT_CORTA[orden]))
        p <- add_bars(p, y = y, x = x$N[match(orden, x$CATEGORIA)], name = e, orientation = "h", marker = list(color = EST_COLOR[[e]]),
                      hovertemplate = paste0("%{y} · ", e, ": %{x}<extra></extra>"))
      }
      p |> layout(barmode = "stack", bargap = 0.34, xaxis = list(title = "", fixedrange = TRUE), yaxis = list(title = "", fixedrange = TRUE),
                  legend = list(orientation = "h", y = 1.14, x = 0, traceorder = "normal"), margin = list(l = 8, r = 16, t = 8, b = 28)) |>
        t27_layout()
    })
    output$tiempos <- renderPlotly({
      d <- base()[ESTADO == "Resuelto" & !is.na(DIAS)]
      if (nrow(d) < 1) return(grafica_vacia("Todavía no hay reportes resueltos para medir el tiempo."))
      m <- d[, .(dias = stats::median(DIAS), n = .N), by = CATEGORIA][order(-dias)]
      horas <- max(m$dias) < 2                      # todo se resuelve rápido: el eje va en horas
      m[, valor := if (horas) dias * 24 else dias][, etq := dias_txt(dias)]
      plot_ly(m, y = ~factor(unname(CAT_CORTA[CATEGORIA]), levels = unname(CAT_CORTA[CATEGORIA])), x = ~valor, type = "bar", orientation = "h",
              marker = list(color = "#5B6661"), text = ~etq, textposition = "outside", cliponaxis = FALSE,
              textfont = list(color = TXT, size = 12.5), customdata = ~paste0(etq, " (de ", n, ifelse(n == 1, " resuelto)", " resueltos)")),
              hovertemplate = "%{y}: %{customdata}<extra></extra>") |>
        layout(xaxis = list(title = if (horas) "horas" else "días", fixedrange = TRUE, rangemode = "tozero", range = c(0, max(m$valor, 0.5) * 1.02)),
               yaxis = list(title = "", fixedrange = TRUE),
               margin = list(l = 8, r = 70, t = 6, b = 28), bargap = 0.36) |>
        t27_layout()
    })
    output$viejos <- renderUI({
      d <- base()[ABIERTO == TRUE][order(CUANDO)]; ahora <- Sys.time(); d <- head(d, 6)
      if (!nrow(d)) return(div(class = "ta-vacio", icono("check2-circle"), tags$span("No hay reportes abiertos en este periodo.")))
      div(class = "ta-lista ta-lista-s", lapply(seq_len(nrow(d)), function(i) item_reporte(d[i], ns("ver_folio"), ahora)))
    })

    # ---- corte en Word para la autoridad --------------------------------------------------------------------------
    output$corte <- downloadHandler(
      filename = function() sprintf("Tierra_Abierta_corte_%s.docx", format(Sys.time(), "%Y%m%d_%H%M", tz = tz())),
      content = function(file) {
        id <- showNotification("Armando el documento…", duration = NULL, type = "message"); on.exit(removeNotification(id), add = TRUE)
        p <- input$pais %||% ""
        corte_word(file, base(), por_terr(), pais = if (nzchar(p)) nombre_pais(p) else "", tz = tz())
      }
    )
  })
}
