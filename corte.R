# corte.R · el corte en Word para quien atiende los reportes (officer + flextable)

corte_word <- function(archivo, d, por_terr = NULL, pais = "", tz = ZONA, ahora = Sys.time()) {
  r <- resumen(d, ahora)
  tabla <- function(x) {
    ft <- flextable::flextable(as.data.frame(x)) |>
      flextable::theme_booktabs() |>
      flextable::bold(part = "header") |>
      flextable::fontsize(size = 9.5, part = "all") |>
      flextable::font(fontname = "Calibri", part = "all") |>
      flextable::autofit()
    numericas <- which(vapply(x, is.numeric, TRUE))
    if (length(numericas)) ft <- flextable::align(ft, j = numericas, align = "right", part = "all")
    ft
  }
  doc <- officer::read_docx() |>
    officer::body_add_par("Reportes ciudadanos: corte de avance", style = "heading 1") |>
    officer::body_add_par(sprintf("%sCorte al %s. Elaborado con Tierra Abierta, de EntelequIA.",
                                  if (nzchar(pais)) paste0(pais, ". ") else "", fecha_txt(ahora, tz)), style = "Normal") |>
    officer::body_add_par("Resumen", style = "heading 2")
  cifras <- data.frame(
    Concepto = c("Reportes recibidos", "Personas distintas que reportaron", "Resueltos", "Porcentaje resuelto (de los que proceden)",
                 "En proceso", "Sin atender", sprintf("Abiertos con más de %d días", DIAS_REZAGO), "Tiempo típico de solución", "No proceden",
                 "Reportes con foto, video o audio"),
    Valor = c(num(r$total), num(r$personas), num(r$resueltos), pct(r$pct_resuelto), num(r$proceso), num(r$recibidos), num(r$rezago),
              dias_txt(r$mediana_dias), num(r$no_procede), num(r$con_evidencia)),
    stringsAsFactors = FALSE
  )
  doc <- flextable::body_add_flextable(doc, tabla(cifras))

  if (nrow(d)) {
    cuenta <- d[, .N, by = .(CATEGORIA, ESTADO)][, ESTADO := factor(ESTADO, ESTADOS)]
    t1 <- dcast(cuenta, CATEGORIA ~ ESTADO, value.var = "N", fill = 0L, drop = c(TRUE, FALSE))
    t1[, Total := rowSums(.SD), .SDcols = ESTADOS]
    setorder(t1, -Total); setnames(t1, "CATEGORIA", "Tipo de reporte")
    doc <- doc |> officer::body_add_par("Por tipo de reporte", style = "heading 2")
    doc <- flextable::body_add_flextable(doc, tabla(t1))
  }
  if (!is.null(por_terr) && nrow(por_terr)) {
    t2 <- head(por_terr, 20)[, .(Territorio = TERR, Reportes = REPORTES, Resueltos = RESUELTOS, Abiertos = ABIERTOS, Rezago = REZAGO,
                                  `% resuelto` = ifelse(is.na(PCT), "", pct(PCT)), `Días típicos` = ifelse(is.na(DIAS), "", formatC(DIAS, format = "f", digits = 1)))]
    doc <- doc |> officer::body_add_par("Por territorio", style = "heading 2")
    if (nrow(por_terr) > 20) doc <- officer::body_add_par(doc, sprintf("Los 20 territorios con más reportes, de %d.", nrow(por_terr)), style = "Normal")
    doc <- flextable::body_add_flextable(doc, tabla(t2))
  }
  viejos <- head(d[ABIERTO == TRUE][order(CUANDO)], 15)
  if (nrow(viejos)) {
    t3 <- viejos[, .(Folio = FOLIO, Fecha = fecha_txt(CUANDO, tz, hora = FALSE), Tipo = unname(CAT_CORTA[CATEGORIA]), Estado = ESTADO,
                     `Días abierto` = round(as.numeric(difftime(ahora, CUANDO, units = "days"))),
                     `Descripción` = substr(DESCRIPCION, 1, 90), `Ubicación` = ifelse(UBI, sprintf("%.5f, %.5f", LAT, LNG), "sin ubicación"))]
    doc <- doc |> officer::body_add_par("Lo más viejo sin resolver", style = "heading 2")
    doc <- flextable::body_add_flextable(doc, tabla(t3))
  }
  g <- head(grupos(d)[ABIERTO == TRUE], 10)
  if (nrow(g)) {
    t4 <- g[, .(Folio = FOLIO, Tipo = unname(CAT_CORTA[CATEGORIA]), Reportes = N, Personas = PERSONAS, Desde = fecha_txt(PRIMERO, tz, hora = FALSE),
                `Ubicación` = sprintf("%.5f, %.5f", LAT, LNG))]
    doc <- doc |> officer::body_add_par("Problemas que varias personas repiten", style = "heading 2")
    doc <- officer::body_add_par(doc, sprintf("Reportes del mismo tipo a menos de %d metros entre sí.", RADIO_COTEJO), style = "Normal")
    doc <- flextable::body_add_flextable(doc, tabla(t4))
  }
  print(doc, target = archivo)
  invisible(archivo)
}
