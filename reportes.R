# reportes.R · lectura en vivo, limpieza, cotejo y muestra de los reportes
#
# La lectura es una sola para todo el proceso (no una por persona conectada) y no detiene la app mientras espera:
# se pide con una promesa (httr2 + later) y, cuando llega algo distinto, cambia PULSO y cada pantalla se redibuja.

COLS_SERVICIO <- c("FOLIO", "FECHA_HORA", "CATEGORIA", "DESCRIPCION", "LAT", "LNG", "EVIDENCIA", "ESTADO", "RESPUESTA",
                   "EVIDENCIA_ATENCION", "FECHA_PROCESO", "FECHA_ATENCION", "QUIEN", "TS")

.a_fecha <- function(x) {
  x <- trimws(as.character(x)); x[!nzchar(x)] <- NA_character_
  as.POSIXct(x, format = "%Y-%m-%d %H:%M:%S", tz = ZONA)
}
.a_num <- function(x) suppressWarnings(as.numeric(as.character(x)))

# ---- evidencia: fotos, videos y notas de voz ----------------------------------------------------------------------
# Sólo se aceptan ligas http(s) (o las ilustraciones de la muestra); lo demás se descarta.
ligas <- function(txt) {
  if (is.null(txt) || !length(txt) || is.na(txt) || !nzchar(txt)) return(character())
  u <- strsplit(trimws(txt), "\\s+")[[1]]
  u[grepl("^(https?://|muestra/)[^\"'<>]+$", u)]
}
tipo_liga <- function(u) {
  ext <- tolower(sub("^.*\\.([A-Za-z0-9]{2,5})(?:[?#].*)?$", "\\1", u, perl = TRUE))
  out <- rep("archivo", length(u))
  out[ext %in% c("jpg", "jpeg", "png", "webp", "gif", "svg")] <- "foto"
  out[ext %in% c("mp4", "mov", "m4v", "webm", "3gp")] <- "video"
  out[ext %in% c("ogg", "oga", "opus", "mp3", "m4a", "aac", "amr", "wav")] <- "audio"
  out
}

# ---- limpieza -----------------------------------------------------------------------------------------------------
normaliza <- function(filas) {
  d <- if (!NROW(filas)) {
    as.data.table(stats::setNames(replicate(length(COLS_SERVICIO), character(0), simplify = FALSE), COLS_SERVICIO))
  } else as.data.table(filas)
  for (k in setdiff(COLS_SERVICIO, names(d))) set(d, j = k, value = "")
  d <- d[, COLS_SERVICIO, with = FALSE]
  for (k in COLS_SERVICIO) { v <- as.character(d[[k]]); v[is.na(v)] <- ""; set(d, j = k, value = v) }

  d[, FOLIO := suppressWarnings(as.integer(.a_num(FOLIO)))]
  d <- unique(d[!is.na(FOLIO) & FOLIO > 0], by = "FOLIO")
  d[, CATEGORIA := fifelse(CATEGORIA %in% CATEGORIAS, CATEGORIA, "Otro")]
  d[, ESTADO := fifelse(ESTADO %in% ESTADOS, ESTADO, "Recibido")]
  d[, DESCRIPCION := substr(gsub("\\s+", " ", trimws(DESCRIPCION)), 1, 500)]
  d[, RESPUESTA := substr(gsub("\\s+", " ", trimws(RESPUESTA)), 1, 500)]

  d[, LAT := .a_num(LAT)][, LNG := .a_num(LNG)]
  d[, UBI := is.finite(LAT) & is.finite(LNG) & abs(LAT) <= 90 & abs(LNG) <= 180 & !(LAT == 0 & LNG == 0)]
  d[UBI == FALSE, `:=`(LAT = NA_real_, LNG = NA_real_)]

  # El instante del reporte: la marca del servicio (TS, milisegundos) y, si falta, la fecha escrita en la hoja
  ts <- .a_num(d$TS)
  seg <- ifelse(is.finite(ts) & ts > 1e12, ts / 1000, as.numeric(.a_fecha(d$FECHA_HORA)))
  d[, CUANDO := as.POSIXct(seg, origin = "1970-01-01", tz = "UTC")]
  d <- d[!is.na(CUANDO)]
  d[, CUANDO_PROC := .a_fecha(FECHA_PROCESO)][, CUANDO_ATEN := .a_fecha(FECHA_ATENCION)]
  d[, DIAS := fifelse(ESTADO %in% c("Resuelto", "No procede") & !is.na(CUANDO_ATEN),
                      pmax(0, as.numeric(difftime(CUANDO_ATEN, CUANDO, units = "days"))), NA_real_)]
  d[, ABIERTO := ESTADO %in% ABIERTOS]

  ev <- lapply(d$EVIDENCIA, ligas)
  d[, N_EVI := lengths(ev)]
  d[, FOTO := vapply(ev, function(u) { f <- u[tipo_liga(u) == "foto"]; if (length(f)) f[1] else "" }, "")]
  d[, TIPOS := vapply(ev, function(u) paste(unique(tipo_liga(u)), collapse = " "), "")]
  d[, c("TS", "FECHA_HORA", "FECHA_PROCESO", "FECHA_ATENCION") := NULL]
  setorder(d, -CUANDO, -FOLIO)
  d[]
}

# ---- cotejo: el mismo problema reportado por varias personas ------------------------------------------------------
# Dos reportes del mismo tipo, a menos de `metros` y con menos de `dias` de diferencia, son el mismo problema.
# La cercanía se calcula sobre la esfera (sf + s2) y los grupos son los componentes conexos de esa red (igraph):
# si A está cerca de B y B de C, los tres son un grupo aunque A y C queden un poco más lejos.
agrupa_cercanos <- function(d, metros = RADIO_COTEJO, dias = DIAS_COTEJO) {
  d <- copy(d)
  d[, `:=`(GRUPO = NA_integer_, N_GRUPO = 1L, PERSONAS = 1L)]
  idx <- which(d$UBI & d$ESTADO != "No procede")
  if (length(idx) < 2) return(d[])
  pts <- sf::st_as_sf(d[idx, .(LNG, LAT)], coords = c("LNG", "LAT"), crs = 4326)
  par <- as.data.table(as.data.frame(sf::st_is_within_distance(pts, dist = metros)))
  par <- par[row.id < col.id]
  if (!nrow(par)) return(d[])
  a <- idx[par$row.id]; b <- idx[par$col.id]
  par <- par[d$CATEGORIA[a] == d$CATEGORIA[b] &
             abs(as.numeric(difftime(d$CUANDO[a], d$CUANDO[b], units = "days"))) <= dias]
  if (!nrow(par)) return(d[])
  g <- igraph::graph_from_data_frame(par[, .(row.id, col.id)], directed = FALSE,
                                     vertices = data.frame(name = seq_along(idx)))
  comp <- igraph::components(g)
  solo <- comp$csize[comp$membership] < 2L
  grupo <- as.integer(comp$membership); grupo[solo] <- NA_integer_
  set(d, i = idx, j = "GRUPO", value = grupo)
  d[!is.na(GRUPO), `:=`(N_GRUPO = .N, PERSONAS = max(1L, uniqueN(QUIEN[nzchar(QUIEN)]))), by = GRUPO]
  d[]
}

# Un renglón por problema repetido (dos reportes o más)
grupos <- function(d) {
  g <- d[!is.na(GRUPO)]
  if (!nrow(g)) return(data.table(GRUPO = integer(), CATEGORIA = character(), N = integer(), PERSONAS = integer(),
                                  ABIERTO = logical(), PRIMERO = as.POSIXct(character(), tz = "UTC"),
                                  ULTIMO = as.POSIXct(character(), tz = "UTC"), LAT = numeric(), LNG = numeric(),
                                  FOLIO = integer(), DESCRIPCION = character(), FOTO = character()))
  setorder(g, CUANDO)
  g <- g[, .(CATEGORIA = CATEGORIA[1], N = .N, PERSONAS = PERSONAS[1], ABIERTO = any(ABIERTO),
             PRIMERO = min(CUANDO), ULTIMO = max(CUANDO), LAT = mean(LAT), LNG = mean(LNG), FOLIO = FOLIO[1],
             DESCRIPCION = DESCRIPCION[nzchar(DESCRIPCION)][1] %||% "", FOTO = FOTO[nzchar(FOTO)][1] %||% ""), by = GRUPO]
  setorder(g, -ABIERTO, -N, PRIMERO)
  g[]
}

# Todo lo que se calcula una vez por lectura (y no una vez por persona conectada)
enriquece <- function(d) {
  d <- agrupa_cercanos(d)
  d <- pon_pais(d)          # territorio.R
  d[]
}

# ---- cifras -------------------------------------------------------------------------------------------------------
resumen <- function(d, ahora = Sys.time()) {
  n <- nrow(d); proceden <- d[ESTADO != "No procede"]
  res <- sum(d$ESTADO == "Resuelto")
  edad <- as.numeric(difftime(ahora, d$CUANDO, units = "days"))
  list(
    total = n,
    ult24 = sum(edad <= 1),
    recibidos = sum(d$ESTADO == "Recibido"),
    proceso = sum(d$ESTADO == "En proceso"),
    resueltos = res,
    no_procede = sum(d$ESTADO == "No procede"),
    abiertos = sum(d$ABIERTO),
    pct_resuelto = if (nrow(proceden)) res / nrow(proceden) else NA_real_,
    mediana_dias = if (res > 0 && any(!is.na(d$DIAS[d$ESTADO == "Resuelto"]))) stats::median(d$DIAS[d$ESTADO == "Resuelto"], na.rm = TRUE) else NA_real_,
    rezago = sum(d$ABIERTO & edad > DIAS_REZAGO),
    personas = uniqueN(d$QUIEN[nzchar(d$QUIEN)]),
    con_evidencia = sum(d$N_EVI > 0),
    sin_ubicacion = sum(!d$UBI)
  )
}

# ---- lectura en vivo ----------------------------------------------------------------------------------------------
.ta <- new.env(parent = emptyenv())
.ta$d <- NULL; .ta$firma <- ""; .ta$t_ok <- NA_real_; .ta$t_pide <- 0; .ta$ocupado <- FALSE
.ta$error <- ""; .ta$n <- 0L; .ta$m <- 0L; .ta$sesiones <- 0L
PULSO  <- shiny::reactiveVal(0L)     # cambia cuando cambian los reportes
LATIDO <- shiny::reactiveVal(0L)     # cambia cada vez que termina una lectura, buena o mala

fuente_viva <- function() nzchar(FUENTE_URL) && nzchar(FUENTE_LLAVE)

.peticion <- function() {
  httr2::request(FUENTE_URL) |>
    httr2::req_body_json(list(accion = "leer", llave = FUENTE_LLAVE)) |>     # la llave va en el cuerpo, no en la liga
    httr2::req_timeout(25) |>
    httr2::req_user_agent("tierra-abierta")
}
.recibe <- function(txt) {
  x <- jsonlite::fromJSON(txt, simplifyVector = TRUE)
  if (!isTRUE(x$ok)) stop(as.character(x$texto %||% "la fuente contestó con un error"))
  f <- rlang::hash(x$filas)
  if (is.null(.ta$d) || !identical(f, .ta$firma)) {
    .ta$d <- enriquece(normaliza(x$filas)); .ta$firma <- f
    .ta$n <- .ta$n + 1L; PULSO(.ta$n)
  }
  .ta$t_ok <- as.numeric(Sys.time()); .ta$error <- ""
  invisible(TRUE)
}
.termina <- function(error = "") {
  if (nzchar(error)) .ta$error <- substr(error, 1, 200)
  .ta$ocupado <- FALSE
  .ta$m <- .ta$m + 1L; LATIDO(.ta$m)
}

# Pide los reportes sin detener la app. Devuelve de inmediato; el resultado llega solo.
pide <- function(forzar = FALSE) {
  if (!fuente_viva() || .ta$ocupado) return(invisible(FALSE))
  ahora <- as.numeric(Sys.time())
  if (!forzar && ahora - .ta$t_pide < REFRESCO_S * 0.8) return(invisible(FALSE))
  .ta$ocupado <- TRUE; .ta$t_pide <- ahora
  p <- tryCatch(httr2::req_perform_promise(.peticion()), error = function(e) NULL)
  if (is.null(p)) { lee_ahora(); return(invisible(TRUE)) }
  promises::then(
    p,
    onFulfilled = function(resp) {
      err <- tryCatch({ .recibe(httr2::resp_body_string(resp)); "" }, error = function(e) conditionMessage(e))
      .termina(err)
    },
    onRejected = function(e) .termina(conditionMessage(e))
  )
  invisible(TRUE)
}
# Lectura directa (espera la respuesta). Sólo al arrancar el proceso, para que la primera persona ya vea datos.
lee_ahora <- function(espera = 12) {
  if (!fuente_viva()) return(invisible(FALSE))
  .ta$ocupado <- TRUE; .ta$t_pide <- as.numeric(Sys.time())
  err <- tryCatch({
    .recibe(httr2::resp_body_string(httr2::req_perform(httr2::req_timeout(.peticion(), espera)))); ""
  }, error = function(e) conditionMessage(e))
  .termina(err)
  invisible(!nzchar(err))
}
# El ciclo: mientras haya alguien conectado, vuelve a preguntar cada REFRESCO_S segundos.
.ciclo <- function() {
  if (.ta$sesiones > 0L) tryCatch(pide(), error = function(e) .termina(conditionMessage(e)))
  later::later(.ciclo, REFRESCO_S)
}
arranca_lectura <- function() {
  if (!fuente_viva() || isTRUE(.ta$andando)) return(invisible())
  .ta$andando <- TRUE
  lee_ahora()
  later::later(.ciclo, REFRESCO_S)
}
estado_fuente <- function() {
  list(viva = fuente_viva(), ok = is.finite(.ta$t_ok), error = .ta$error,
       hace = if (is.finite(.ta$t_ok)) as.numeric(Sys.time()) - .ta$t_ok else NA_real_)
}
# Qué decir de la conexión: clase de estilo, texto corto y explicación
rotulo_fuente <- function(modo = "vivo") {
  if (identical(modo, "muestra")) return(list(clase = "muestra", texto = "Muestra", nota = "Reportes simulados"))
  e <- estado_fuente()
  if (!e$ok) return(list(clase = "mal", texto = "Conectando", nota = "Todavía no llega la primera lectura"))
  if (e$hace > max(45, REFRESCO_S * 4)) return(list(clase = "mal", texto = "Sin conexión", nota = "Se sigue intentando"))
  list(clase = "", texto = "En vivo", nota = sprintf("Se actualiza cada %d segundos", round(REFRESCO_S)))
}
reportes_vivos <- function() .ta$d %||% .ta$vacio %||% (.ta$vacio <- enriquece(normaliza(NULL)))

# ---- muestra: reportes simulados, para ver la app sin esperar a que alguien reporte -------------------------------
CIUDADES_MUESTRA <- data.table(
  ciudad = c("Ciudad de México", "Guadalajara", "Santiago", "Bogotá", "Buenos Aires", "Madrid"),
  lat  = c(19.4200, 20.6736, -33.4550, 4.6486, -34.6150, 40.4250),
  lng  = c(-99.1500, -103.3600, -70.6500, -74.0900, -58.4700, -3.6900),
  sd   = c(0.045, 0.036, 0.040, 0.034, 0.030, 0.028),
  peso = c(0.30, 0.18, 0.22, 0.12, 0.10, 0.08)
)
TEXTOS_MUESTRA <- list(
  "Bache" = c("Bache hondo frente a la escuela", "Hoyo en el carril derecho, ya ponchó dos llantas", "Bache en la esquina, se llena de agua cuando llueve",
              "Hundimiento a media calle", "Varios baches seguidos antes del semáforo", ""),
  "Luminaria apagada" = c("La lámpara de la esquina lleva un mes apagada", "Toda la cuadra está sin alumbrado", "Poste con el foco fundido frente al parque",
                          "La luz parpadea toda la noche", "No enciende ninguna lámpara del andador", ""),
  "Fuga de agua" = c("Fuga de agua limpia en la banqueta", "Sale agua de la coladera desde ayer", "Tubería rota, se está tirando el agua",
                     "Charco permanente junto a la toma", ""),
  "Basura" = c("Montón de basura en el camellón", "Tiradero de escombro en el lote baldío", "No ha pasado el camión en una semana",
               "Bolsas rotas en la esquina, ya hay fauna nociva", ""),
  "Semáforo o señal" = c("Semáforo descompuesto en el cruce", "Señal de alto tirada", "El semáforo peatonal no enciende", "Falta la señal de la escuela"),
  "Otro" = c("Árbol a punto de caer sobre los cables", "Banqueta rota junto a la parada", "Juegos del parque en mal estado", "Coladera sin tapa", "Rampa bloqueada por un poste")
)
RESPUESTAS_MUESTRA <- list(
  proceso = c("Cuadrilla programada para esta semana.", "Ya se revisó en sitio; falta el material.", "Asignado a servicios públicos.", ""),
  resuelto = c("Quedó reparado.", "Se atendió y se verificó en sitio.", "Listo, gracias por avisar.", ""),
  no = c("Corresponde a otra dependencia; ya se canalizó.", "No se encontró el problema en el lugar indicado.", "Es un reporte repetido.")
)
ARCHIVO_MUESTRA <- c("Bache" = "muestra/bache.svg", "Luminaria apagada" = "muestra/luminaria.svg", "Fuga de agua" = "muestra/fuga.svg",
                     "Basura" = "muestra/basura.svg", "Semáforo o señal" = "muestra/semaforo.svg", "Otro" = "muestra/otro.svg")

muestra_genera <- function(ahora = Sys.time(), dias = 60L, semilla = 2027L) {
  hoy <- as.Date(format(ahora, tz = ZONA)); ahora_s <- as.numeric(ahora)
  withr::with_seed(semilla + as.integer(hoy) %% 7919L, {
    fechas <- seq(hoy - dias, hoy, by = "day")
    por_dia <- stats::rpois(length(fechas), ifelse(as.POSIXlt(fechas)$wday %in% c(0, 6), 13, 21) * seq(0.75, 1.15, length.out = length(fechas)))
    n <- sum(por_dia)
    dia <- rep(fechas, por_dia)
    hora <- pmin(23.98, pmax(0, ifelse(stats::runif(n) < 0.5, stats::rnorm(n, 9, 1.8), stats::rnorm(n, 18.5, 2.2))))
    seg <- as.numeric(as.POSIXct(paste(dia, "00:00:00"), tz = ZONA)) + hora * 3600
    ci <- sample(nrow(CIUDADES_MUESTRA), n, replace = TRUE, prob = CIUDADES_MUESTRA$peso)
    cat <- sample(CATEGORIAS, n, replace = TRUE, prob = c(0.34, 0.20, 0.14, 0.16, 0.08, 0.08))
    lat <- CIUDADES_MUESTRA$lat[ci] + stats::rnorm(n, 0, CIUDADES_MUESTRA$sd[ci])
    lng <- CIUDADES_MUESTRA$lng[ci] + stats::rnorm(n, 0, CIUDADES_MUESTRA$sd[ci] * 1.15)
    quien <- sprintf("m%09d", sample(700L, n, replace = TRUE))
    o <- order(seg); seg <- seg[o]; ci <- ci[o]; cat <- cat[o]; lat <- lat[o]; lng <- lng[o]; quien <- quien[o]
    # una parte repite un problema que ya reportó otra persona (misma ciudad, mismo tipo, a unos metros)
    for (i in which(stats::runif(n) < 0.14)) {
      antes <- which(seq_len(n) < i & ci == ci[i] & seg > seg[i] - 20 * 86400)
      if (length(antes)) {
        j <- antes[sample.int(length(antes), 1)]
        cat[i] <- cat[j]; lat[i] <- lat[j] + stats::rnorm(1, 0, 6e-5); lng[i] <- lng[j] + stats::rnorm(1, 0, 6e-5)
      }
    }
    des <- vapply(cat, function(k) sample(TEXTOS_MUESTRA[[k]], 1), "")
    evi <- ifelse(stats::runif(n) < 0.86, ARCHIVO_MUESTRA[cat], "")
    # cómo avanza cada uno: algunos nunca se atienden, otros tardan según el tipo
    med <- c("Bache" = 6, "Luminaria apagada" = 4, "Fuga de agua" = 2, "Basura" = 1.5, "Semáforo o señal" = 3, "Otro" = 8)[cat]
    tarda <- stats::rlnorm(n, log(med), 0.7); empieza <- tarda * stats::runif(n, 0.15, 0.6)
    destino <- sample(c("resuelto", "atorado", "nunca", "no"), n, replace = TRUE, prob = c(0.66, 0.10, 0.17, 0.07))
    edad <- (ahora_s - seg) / 86400
    estado <- ifelse(destino == "no" & edad >= pmin(tarda, 2), "No procede",
              ifelse(destino == "resuelto" & edad >= tarda, "Resuelto",
              ifelse(destino %in% c("resuelto", "atorado") & edad >= empieza, "En proceso", "Recibido")))
    t_proc <- ifelse(estado == "Recibido", NA, seg + pmin(empieza, tarda, 2) * 86400)
    t_aten <- ifelse(estado == "Resuelto", seg + tarda * 86400, ifelse(estado == "No procede", seg + pmin(tarda, 2) * 86400, NA))
    resp <- vapply(estado, function(e) switch(e, "En proceso" = sample(RESPUESTAS_MUESTRA$proceso, 1), "Resuelto" = sample(RESPUESTAS_MUESTRA$resuelto, 1),
                                                "No procede" = sample(RESPUESTAS_MUESTRA$no, 1), ""), "")
    evi_at <- ifelse(estado == "Resuelto" & stats::runif(n) < 0.6, "muestra/resuelto.svg", "")
    f <- function(s) ifelse(is.na(s), "", format(as.POSIXct(s, origin = "1970-01-01", tz = ZONA), "%Y-%m-%d %H:%M:%S"))
    data.table(FOLIO = seq_len(n), FECHA_HORA = f(seg), CATEGORIA = cat, DESCRIPCION = des, LAT = lat, LNG = lng, EVIDENCIA = unname(evi),
               ESTADO = estado, RESPUESTA = resp, EVIDENCIA_ATENCION = evi_at, FECHA_PROCESO = f(t_proc), FECHA_ATENCION = f(t_aten),
               QUIEN = quien, TS = sprintf("%.0f", seg * 1000))
  })
}
# La muestra del momento: lo que «ya llegó» a esta hora. Se vuelve a armar cada cinco minutos.
muestra <- function(ahora = Sys.time()) {
  cubo <- floor(as.numeric(ahora) / 300)
  if (is.null(.ta$mu) || !identical(.ta$mu_cubo, cubo)) {
    cruda <- muestra_genera(ahora)
    .ta$mu <- enriquece(normaliza(cruda[as.numeric(TS) / 1000 <= as.numeric(ahora)])); .ta$mu_cubo <- cubo
  }
  .ta$mu
}
