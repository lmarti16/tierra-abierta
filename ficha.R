# ficha.R · cómo se ve un reporte: renglón de lista, globo del mapa y ficha completa

# Iconos pequeños de lo que trae el reporte (foto, video, nota de voz)
medios_mini <- function(tipos) {
  t <- strsplit(tipos %||% "", " ", fixed = TRUE)[[1]]
  if (!length(t)) return(NULL)
  tags$span(class = "ta-medios",
            if ("foto" %in% t) tags$span(title = "Con foto", icono("camera")),
            if ("video" %in% t) tags$span(title = "Con video", icono("play-btn")),
            if ("audio" %in% t) tags$span(title = "Con nota de voz", icono("mic")))
}

# Renglón de la lista «lo último que llegó»
item_reporte <- function(r, id_ver, ahora = Sys.time(), nuevo = FALSE) {
  tags$button(
    type = "button", class = paste("ta-item", if (nuevo) "nuevo"),
    onclick = sprintf("Shiny.setInputValue('%s', %d, {priority:'event'})", id_ver, r$FOLIO),
    div(class = "ta-item-img",
        if (nzchar(r$FOTO)) tags$img(src = r$FOTO, alt = "", loading = "lazy")
        else div(class = "ta-item-ico", style = paste0("color:", CAT_COLOR[[r$CATEGORIA]]), icono(CAT_ICONO[[r$CATEGORIA]]))),
    div(class = "ta-item-c",
        div(class = "ta-item-t", chip_cat(r$CATEGORIA), tags$span(class = "ta-item-h", `data-ts` = round(as.numeric(r$CUANDO)), hace(r$CUANDO, ahora))),
        div(class = "ta-item-d", if (nzchar(r$DESCRIPCION)) r$DESCRIPCION else "Sin descripción"),
        div(class = "ta-item-e", pill_estado(r$ESTADO), medios_mini(r$TIPOS),
            if (r$N_GRUPO > 1) tags$span(class = "ta-mas", sprintf("%d reportes aquí", r$N_GRUPO)),
            if (!r$UBI) tags$span(class = "ta-mas", "sin ubicación")))
  )
}

# Globo del mapa (texto HTML: todo lo que escribe la gente va escapado)
globo_html <- function(r, tz, id_ver) {
  sprintf(
    paste0('<div class="ta-pop">%s<div class="ta-pop-c"><div class="ta-pop-t">%s<span>Folio %d</span></div>',
           '<div class="ta-pop-m">%s</div>%s<div class="ta-pop-e">%s%s</div>',
           '<button type="button" class="btn btn-accent btn-sm" onclick="Shiny.setInputValue(\'%s\', %d, {priority:\'event\'})">Ver reporte</button></div></div>'),
    if (nzchar(r$FOTO)) sprintf('<img class="ta-pop-img" src="%s" alt="">', esc(r$FOTO)) else "",
    chip_cat_html(r$CATEGORIA), r$FOLIO, esc(fecha_txt(r$CUANDO, tz)),
    if (nzchar(r$DESCRIPCION)) sprintf('<div class="ta-pop-d">%s</div>', esc(r$DESCRIPCION)) else "",
    pill_estado_html(r$ESTADO),
    if (r$N_GRUPO > 1) sprintf('<span class="ta-mas">%d reportes aquí</span>', r$N_GRUPO) else "",
    id_ver, r$FOLIO
  )
}

# Una pieza de evidencia según lo que sea
medio <- function(u, tipo, pie = NULL) {
  pieza <- switch(
    tipo,
    foto  = tags$img(src = u, alt = "Foto del reporte", loading = "lazy", class = "ta-ampliable", tabindex = "0",
                     title = "Toca para ver en grande"),
    video = tags$video(src = u, controls = NA, playsinline = NA, preload = "metadata"),
    audio = tags$audio(src = u, controls = NA, preload = "metadata"),
    tagList(
      tags$img(src = u, alt = "Archivo del reporte", loading = "lazy", class = "ta-ampliable", tabindex = "0", onerror = "taNoEsFoto(this)"),
      tags$a(class = "btn btn-default btn-sm ta-abre", href = u, target = "_blank", rel = "noopener noreferrer", hidden = NA,
             icono("box-arrow-up-right"), "Abrir el archivo")
    )
  )
  tags$figure(class = paste("ta-medio", paste0("ta-medio-", tipo)), pieza, if (!is.null(pie)) tags$figcaption(pie))
}

# Los tres pasos de un reporte, con la fecha de cada uno
linea_avance <- function(r, tz) {
  paso <- function(nombre, cuando, hecho, color, nota = NULL) {
    tags$li(class = if (hecho) "hecho", style = sprintf("--e:%s", color),
            tags$b(nombre), tags$span(if (hecho && !is.na(cuando)) fecha_txt(cuando, tz) else if (hecho) "" else "pendiente"),
            if (!is.null(nota)) tags$em(nota))
  }
  en_proc <- r$ESTADO %in% c("En proceso", "Resuelto") || (!is.na(r$CUANDO_PROC) && r$ESTADO != "Recibido")
  final <- if (r$ESTADO == "No procede") {
    paso("No procede", r$CUANDO_ATEN, TRUE, EST_COLOR[["No procede"]])
  } else {
    paso("Resuelto", r$CUANDO_ATEN, r$ESTADO == "Resuelto", EST_COLOR[["Resuelto"]],
         if (r$ESTADO == "Resuelto" && !is.na(r$DIAS)) paste("en", dias_txt(r$DIAS)))
  }
  tags$ol(class = "ta-avance",
          paso("Recibido", r$CUANDO, TRUE, EST_COLOR[["Recibido"]]),
          paso("En proceso", r$CUANDO_PROC, en_proc, EST_COLOR[["En proceso"]]),
          final)
}

# Ficha completa de un reporte. `d` son todos los reportes (para listar los que repiten el mismo problema).
ficha_reporte <- function(r, d, tz, id_ver) {
  ev <- ligas(r$EVIDENCIA); tp <- tipo_liga(ev)
  ev2 <- ligas(r$EVIDENCIA_ATENCION); tp2 <- tipo_liga(ev2)
  antes <- if (length(ev)) {
    lapply(seq_along(ev), function(i) medio(ev[i], tp[i], if (length(ev2) && i == 1) "Antes: lo que mandó quien reportó"))
  } else {
    div(class = "ta-sin-medio", style = paste0("color:", CAT_COLOR[[r$CATEGORIA]]), icono(CAT_ICONO[[r$CATEGORIA]]),
        tags$span("Este reporte llegó sin foto."))
  }
  despues <- if (length(ev2)) lapply(seq_along(ev2), function(i) medio(ev2[i], tp2[i], if (i == 1) "Después: lo que mandó la autoridad"))
  otros <- if (!is.na(r$GRUPO)) d[GRUPO == r$GRUPO & FOLIO != r$FOLIO][order(-CUANDO)] else d[0]
  div(
    class = "ta-ficha",
    div(class = "ta-ficha-medios", antes, despues),
    div(class = "ta-ficha-info",
        div(class = "ta-ficha-top", pill_estado(r$ESTADO), tags$span(class = "ta-item-h", `data-ts` = round(as.numeric(r$CUANDO)), hace(r$CUANDO))),
        tags$p(class = "ta-ficha-d", if (nzchar(r$DESCRIPCION)) r$DESCRIPCION else "Quien reportó no agregó descripción."),
        div(class = "t27-eti", "En qué va"),
        linea_avance(r, tz),
        if (nzchar(r$RESPUESTA)) div(class = "ta-respuesta", div(class = "t27-eti", "Respuesta de la autoridad"), tags$p(r$RESPUESTA)),
        if (nrow(otros)) div(
          class = "ta-otros",
          div(class = "t27-eti", sprintf("El mismo problema: %s de %s", plural(r$N_GRUPO, "reporte", "reportes"), plural(r$PERSONAS, "persona", "personas"))),
          div(class = "ta-otros-l", lapply(seq_len(min(nrow(otros), 8)), function(i) {
            o <- otros[i]
            tags$button(type = "button", class = "ta-otro",
                        onclick = sprintf("Shiny.setInputValue('%s', %d, {priority:'event'})", id_ver, o$FOLIO),
                        sprintf("Folio %d · %s", o$FOLIO, fecha_txt(o$CUANDO, tz, hora = FALSE)))
          }))),
        if (r$UBI) div(class = "ta-ficha-ubi", icono("geo-alt"),
                       tags$span(sprintf("%.5f, %.5f%s", r$LAT, r$LNG, if (!is.na(r$PAIS)) paste0(" · ", nombre_pais(r$PAIS)) else "")))
        else div(class = "ta-ficha-ubi", icono("geo-alt"), tags$span("Llegó sin ubicación: no aparece en el mapa."))
    )
  )
}
