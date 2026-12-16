# mod_datos.R · «Datos»: la tabla completa y las descargas (datos abiertos)
# mod_reportar · «Cómo reportar»: el código QR, los pasos y qué pasa con lo que mandas

datos_ui <- function(id) {
  ns <- NS(id)
  tagList(
    t27_head(
      "Datos", "Todos los reportes, para quien quiera revisarlos",
      "La tabla completa y dos descargas: una hoja de cálculo y un archivo de mapa. No incluyen nombres ni teléfonos: quien reporta sólo aparece como un código que no se puede revertir.",
      downloadButton(ns("csv"), "Descargar tabla (CSV)", class = "btn-default"),
      downloadButton(ns("geojson"), "Descargar mapa (GeoJSON)", class = "btn-default")
    ),
    tarjeta(titulo = "Reportes", nota = textOutput(ns("nota"), inline = TRUE), DTOutput(ns("tabla")))
  )
}

datos_server <- function(id, datos, tz, abrir) {
  moduleServer(id, function(input, output, session) {
    ns <- session$ns
    observeEvent(input$ver_folio, abrir(input$ver_folio))

    # lo que se descarga: columnas con nombre claro y fechas en la zona de quien mira
    exporta <- function(d, z) {
      d[, .(folio = FOLIO, fecha = format(CUANDO, tz = z, format = "%Y-%m-%d %H:%M:%S"), zona_horaria = z, tipo = CATEGORIA, descripcion = DESCRIPCION,
            estado = ESTADO, lat = LAT, lng = LNG, pais = PAIS,
            fecha_en_proceso = ifelse(is.na(CUANDO_PROC), "", format(CUANDO_PROC, tz = z, format = "%Y-%m-%d %H:%M:%S")),
            fecha_atencion = ifelse(is.na(CUANDO_ATEN), "", format(CUANDO_ATEN, tz = z, format = "%Y-%m-%d %H:%M:%S")),
            dias_para_resolver = round(DIAS, 2), respuesta = RESPUESTA, evidencia = EVIDENCIA, evidencia_atencion = EVIDENCIA_ATENCION,
            mismo_problema = GRUPO, reportes_del_mismo_problema = N_GRUPO, quien = QUIEN)]
    }
    output$nota <- renderText({
      d <- datos()
      sprintf("%s · %s con ubicación · %s con foto, video o audio. Toca un folio para abrir el reporte.",
              plural(nrow(d), "reporte", "reportes"), num(sum(d$UBI)), num(sum(d$N_EVI > 0)))
    })
    output$tabla <- renderDT({
      d <- datos(); z <- tz()
      validate(need(nrow(d) > 0, "Todavía no hay reportes."))
      x <- data.frame(
        Folio = sprintf('<button type="button" class="ta-folio" onclick="Shiny.setInputValue(\'%s\', %d, {priority:\'event\'})">%d</button>', ns("ver_folio"), d$FOLIO, d$FOLIO),
        Fecha = fecha_txt(d$CUANDO, z), Tipo = chip_cat_html(d$CATEGORIA), Estado = pill_estado_html(d$ESTADO),
        `Descripción` = esc(d$DESCRIPCION), `Días` = ifelse(is.na(d$DIAS), NA, round(d$DIAS, 1)),
        `País` = ifelse(is.na(d$PAIS), "", nombre_pais(d$PAIS)),
        Evidencia = ifelse(d$N_EVI > 0, gsub("foto", "Foto", gsub("video", "Video", gsub("audio", "Audio", gsub("archivo", "Archivo", gsub(" ", ", ", d$TIPOS))))), ""),
        `Se repite` = ifelse(d$N_GRUPO > 1, d$N_GRUPO, NA), ts = as.numeric(d$CUANDO), check.names = FALSE, stringsAsFactors = FALSE
      )
      datatable(x, rownames = FALSE, escape = FALSE, selection = "none", class = "compact hover",
                # la tabla va en su propia caja con desplazamiento lateral: así el encabezado nunca se desfasa de las columnas
                options = list(dom = "<'ta-dt-arriba'lf><'ta-dt-x't><'ta-dt-abajo'ip>", pageLength = 15, lengthMenu = c(15, 50, 100),
                               order = list(), autoWidth = FALSE,
                               columnDefs = list(list(orderData = 9, targets = 1), list(visible = FALSE, searchable = FALSE, targets = 9),
                                                 list(className = "dt-right", targets = c(5, 8)), list(targets = 5, render = JS_DIAS),
                                                 list(className = "ta-nw", targets = 1:3),
                                                 list(width = "34%", targets = 4))))
    }, server = FALSE)

    output$csv <- downloadHandler(
      filename = function() sprintf("tierra_abierta_reportes_%s.csv", format(Sys.time(), "%Y%m%d_%H%M", tz = tz())),
      content = function(file) fwrite(exporta(datos(), tz()), file, bom = TRUE)
    )
    output$geojson <- downloadHandler(
      filename = function() sprintf("tierra_abierta_reportes_%s.geojson", format(Sys.time(), "%Y%m%d_%H%M", tz = tz())),
      content = function(file) {
        x <- exporta(datos()[UBI == TRUE], tz())
        g <- sf::st_as_sf(x, coords = c("lng", "lat"), crs = 4326, remove = FALSE)
        sf::st_write(g, file, driver = "GeoJSON", quiet = TRUE, delete_dsn = TRUE)
      }
    )
  })
}

# -------------------------------------------------------------------------------------------------------------------
reportar_ui <- function(id) {
  ns <- NS(id)
  hay_wa <- nzchar(WA_LIGA)
  numero_txt <- numero_wa_txt(WA_NUMERO)
  tagList(
    t27_head("Cómo reportar", "Un mensaje de WhatsApp y ya",
             "No hay que descargar nada ni crear una cuenta. Escribes una palabra, respondes dos preguntas y mandas la ubicación y una foto. En segundos tu reporte está en el mapa.",
             boton_wa()),
    div(class = "t27-guia",
        tarjeta(
          titulo = "Paso a paso",
          tags$ol(class = "t27-pasos",
                  tags$li(div(tags$b(sprintf("Escribe «%s» por WhatsApp", PALABRA)), tags$span(if (hay_wa) sprintf("Al %s. Lo más rápido: apunta la cámara al código QR de esta página o, si estás en el celular, toca el botón verde de arriba.", numero_txt)
                                        else "Al número que publique tu gobierno. Esta copia de la app todavía no tiene uno conectado."))),
                  tags$li(div(tags$b("Di qué pasa"), tags$span("Eliges el tipo con un número (bache, luminaria, fuga, basura, semáforo u otro) y lo cuentas en una línea. También puedes escribirlo con tus palabras."))),
                  tags$li(div(tags$b("Manda la ubicación"), tags$span("Tocas el botón y envías el punto exacto. Puedes mover el mapa si ya no estás ahí. Sin ubicación el reporte no aparece en el mapa."))),
                  tags$li(div(tags$b("Manda la evidencia"), tags$span("Una foto y, si quieres, un video corto o una nota de voz para explicarlo mejor."))),
                  tags$li(div(tags$b("Síguelo"), tags$span("Recibes tu número de folio y la liga directa a tu reporte. Ahí mismo vas a ver cuando la autoridad lo tome y cuando lo resuelva.")))),
          div(class = "t27-nota", tags$b("Tu nombre y tu número no se publican."),
              " En el mapa sólo aparece lo que reportaste: el tipo, la descripción, la ubicación y lo que mandaste de evidencia. Cuida que en la foto no salgan personas ni placas.")
        ),
        div(class = "ta-qr-col",
            if (hay_wa) tarjeta(clase = "ta-qr-card",
                    div(class = "ta-qr", uiOutput(ns("qr"))),
                    div(class = "ta-qr-t", sprintf("Escanea y escribe «%s»", PALABRA)),
                    boton_wa("Abrir WhatsApp", "btn btn-default"),
                    div(class = "smallHelp", sprintf("WhatsApp %s", numero_txt)))
            else tarjeta(titulo = "Sin WhatsApp conectado",
                    div(class = "smallHelp", "Esta copia no tiene un número de WhatsApp configurado (variable TA_WA_NUMERO). Para ensayarla sin teléfono está el simulador: servicio/simula_reporte.js.")),
            tarjeta(titulo = "Para gobiernos",
                    tags$ul(class = "t27-mods",
                            tags$li(tags$b("Una hoja de cálculo es la mesa de trabajo"), tags$span("Cada reporte llega a una hoja. Quien atiende cambia el estado ahí mismo y el mapa se actualiza solo, con la fecha.")),
                            tags$li(tags$b("Antes y después"), tags$span("La foto de quien reportó y la foto de la reparación quedan juntas, a la vista de todos.")),
                            tags$li(tags$b("Sirve en cualquier lugar"), tags$span("Funciona con el mapa de cualquier país, y los tipos de reporte se cambian según lo que cada gobierno atiende."))))
        )
    )
  )
}

reportar_server <- function(id) {
  moduleServer(id, function(input, output, session) {
    output$qr <- renderUI({
      if (!nzchar(WA_LIGA)) return(NULL)
      svg <- tryCatch({
        f <- tempfile(fileext = ".svg"); on.exit(unlink(f), add = TRUE)
        qrcode::generate_svg(qrcode::qr_code(WA_LIGA, ecl = "M"), filename = f, size = 240, foreground = "#06130A", background = "#FFFFFF", show = FALSE)
        paste(readLines(f, warn = FALSE, encoding = "UTF-8"), collapse = "")
      }, error = function(e) "")
      if (nzchar(svg)) HTML(sub("^.*?<svg", "<svg", svg)) else tags$a(href = WA_LIGA, WA_LIGA)
    })
  })
}
