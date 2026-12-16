# territorio.R · países y límites administrativos de cualquier parte del mundo
#
# País de cada reporte: Natural Earth (paquete rnaturalearthdata), punto dentro de polígono.
# Estados y municipios: geoBoundaries (www.geoboundaries.org, datos abiertos; la fuente y la licencia de cada
# archivo están en CREDITOS.md). Los de México y Chile vienen de fábrica en datos/limites/; los de cualquier otro
# país se bajan la primera vez que hacen falta y se guardan mientras viva el proceso.

.terr <- new.env(parent = emptyenv())
.terr$lim <- list(); .terr$falla <- list(); .terr$asig <- list()

paises <- function() {
  if (!is.null(.terr$paises)) return(.terr$paises)
  p <- sf::st_as_sf(rnaturalearthdata::countries50)
  iso <- as.character(p$iso_a3_eh)
  malo <- is.na(iso) | iso == "-99"
  iso[malo] <- as.character(p$adm0_a3)[malo]
  iso[iso == "KOS"] <- "XKX"
  nom <- as.character(p$name_es); nom[is.na(nom) | !nzchar(nom)] <- as.character(p$name)[is.na(nom) | !nzchar(nom)]
  p <- sf::st_sf(ISO3 = iso, PAIS = nom, geometry = sf::st_geometry(p))
  .terr$paises <- p[!duplicated(p$ISO3), ]
  .terr$paises
}
nombre_pais <- function(iso3) {
  p <- paises(); out <- p$PAIS[match(iso3, p$ISO3)]
  out[is.na(out)] <- iso3[is.na(out)]
  out
}

# Agrega PAIS (código de tres letras) a cada reporte con ubicación. Un punto en la costa que cae en el agua por
# la simplificación del mapa se asigna al país más cercano, si está a menos de 25 km.
pon_pais <- function(d) {
  d <- copy(d); d[, PAIS := NA_character_]
  idx <- which(d$UBI)
  if (!length(idx)) return(d[])
  p <- tryCatch(paises(), error = function(e) NULL)
  if (is.null(p)) return(d[])
  pts <- sf::st_as_sf(d[idx, .(LNG, LAT)], coords = c("LNG", "LAT"), crs = 4326)
  hit <- tryCatch(suppressMessages(sf::st_intersects(pts, p)), error = function(e) NULL)
  if (is.null(hit)) return(d[])
  cual <- vapply(hit, function(h) if (length(h)) h[1] else NA_integer_, 1L)
  fuera <- which(is.na(cual))
  if (length(fuera)) {
    cerca <- tryCatch(suppressMessages(sf::st_nearest_feature(pts[fuera, ], p)), error = function(e) rep(NA_integer_, length(fuera)))
    ok <- !is.na(cerca)
    if (any(ok)) {
      dist <- tryCatch(as.numeric(sf::st_distance(pts[fuera[ok], ], p[cerca[ok], ], by_element = TRUE)), error = function(e) rep(Inf, sum(ok)))
      cual[fuera[ok]] <- ifelse(dist <= 25000, cerca[ok], NA_integer_)
    }
  }
  set(d, i = idx, j = "PAIS", value = p$ISO3[cual])
  d[]
}

# ---- límites administrativos --------------------------------------------------------------------------------------
GB_API <- "https://www.geoboundaries.org/api/current/gbOpen/%s/%s/"
NIVEL_LOCAL <- c(CHL = "ADM3")          # en Chile la comuna es el tercer nivel; en casi todos los demás, el segundo
NIVELES <- c("Municipios o comunas" = "local", "Estados o regiones" = "estado")

nivel_adm <- function(iso3, nivel) {
  if (identical(nivel, "estado")) "ADM1" else if (iso3 %in% names(NIVEL_LOCAL)) NIVEL_LOCAL[[iso3]] else "ADM2"
}
# Deja el mapa con dos columnas (TERR_ID, TERR), geometrías válidas y en coordenadas geográficas
.limpia_limites <- function(g) {
  g <- sf::st_transform(sf::st_zm(g, drop = TRUE), 4326)
  nom <- if ("shapeName" %in% names(g)) as.character(g$shapeName) else as.character(seq_len(nrow(g)))
  id  <- if ("shapeID" %in% names(g)) as.character(g$shapeID) else as.character(seq_len(nrow(g)))
  g <- sf::st_sf(TERR_ID = id, TERR = nom, geometry = sf::st_geometry(g))
  g <- g[!sf::st_is_empty(g), ]
  malo <- !sf::st_is_valid(g); malo[is.na(malo)] <- TRUE
  if (any(malo)) g <- tryCatch(sf::st_make_valid(g), error = function(e) g[!malo, ])
  g[!duplicated(g$TERR_ID), ]
}
baja_limites <- function(iso3, adm, espera = 45) {
  tryCatch({
    meta <- httr2::request(sprintf(GB_API, iso3, adm)) |> httr2::req_timeout(20) |> httr2::req_user_agent("tierra-abierta") |>
      httr2::req_perform() |> httr2::resp_body_json()
    url <- meta$simplifiedGeometryGeoJSON %||% meta$gjDownloadURL
    if (is.null(url) || !grepl("^https://", url)) stop("sin liga")
    tmp <- tempfile(fileext = ".geojson"); on.exit(unlink(tmp), add = TRUE)
    httr2::request(url) |> httr2::req_timeout(espera) |> httr2::req_user_agent("tierra-abierta") |> httr2::req_perform(path = tmp)
    .limpia_limites(sf::st_read(tmp, quiet = TRUE))
  }, error = function(e) NULL)
}
# Los nombres llegan como los escribió cada fuente: algunos con los acentos rotos («RegiÃ³n») y otros con el nombre
# legal largo o viejo. Lo primero se repara para cualquier país; lo segundo, con una lista corta por país.
NOMBRES_TERR <- list(
  MEX_ADM1 = c("Distrito Federal" = "Ciudad de México", "Mexico" = "Estado de México", "Michoacan de Ocampo" = "Michoacán",
               "Nuevo Leon" = "Nuevo León", "Queretaro de Arteaga" = "Querétaro", "San Luis Potosi" = "San Luis Potosí",
               "Yucatan" = "Yucatán", "Coahuila de Zaragoza" = "Coahuila", "Veracruz de Ignacio de la Llave" = "Veracruz")
)
arregla_nombres <- function(g, clave) {
  n <- enc2utf8(as.character(g$TERR))
  roto <- grepl("\u00c3|\u00c2", n)
  if (any(roto)) {
    y <- suppressWarnings(iconv(n[roto], "UTF-8", "latin1")); Encoding(y) <- "UTF-8"
    bien <- !is.na(y) & validUTF8(y) & !grepl("\u00c3|\u00c2", y)
    n[roto][bien] <- y[bien]
  }
  n <- gsub("\\b([A-Z])\\.([a-z])\\.", "\\1.\\U\\2.", n, perl = TRUE)      # «Bogotá, D.c.» -> «Bogotá, D.C.»
  dic <- NOMBRES_TERR[[clave]]
  if (!is.null(dic)) { m <- match(n, names(dic)); n[!is.na(m)] <- unname(dic[m[!is.na(m)]]) }
  g$TERR <- n
  g
}
limites_en_memoria <- function(iso3, nivel = "local") !is.null(.terr$lim[[paste(iso3, nivel_adm(iso3, nivel), sep = "_")]])
# Mapa de un país en un nivel. NULL si no se pudo conseguir (la pantalla lo dice y sigue).
limites <- function(iso3, nivel = "local") {
  if (is.null(iso3) || is.na(iso3) || !grepl("^[A-Z]{3}$", iso3)) return(NULL)
  adm <- nivel_adm(iso3, nivel); clave <- paste(iso3, adm, sep = "_")
  if (!is.null(.terr$lim[[clave]])) return(.terr$lim[[clave]])
  ult <- .terr$falla[[clave]]
  if (!is.null(ult) && as.numeric(Sys.time()) - ult < 600) return(NULL)      # no insistir enseguida tras una falla
  g <- NULL
  rutas <- c(file.path("datos", "limites", paste0(clave, ".rds")), file.path(tempdir(), paste0("ta_", clave, ".rds")))
  for (f in rutas) if (is.null(g) && file.exists(f)) g <- tryCatch(readRDS(f), error = function(e) NULL)
  if (is.null(g)) {
    g <- baja_limites(iso3, adm)
    if (!is.null(g)) try(saveRDS(g, rutas[2]), silent = TRUE)
  }
  if (is.null(g) && adm != "ADM1" && !identical(nivel, "estado")) g <- limites(iso3, "estado")   # países sin ese nivel
  if (is.null(g)) { .terr$falla[[clave]] <- as.numeric(Sys.time()); return(NULL) }
  g <- arregla_nombres(g, clave)
  .terr$lim[[clave]] <- g
  g
}

# A qué territorio pertenece cada reporte del país. Devuelve FOLIO, TERR_ID y TERR (sólo los que cayeron en alguno).
asigna_territorio <- function(d, iso3, nivel = "local") {
  vacio <- data.table(FOLIO = integer(), TERR_ID = character(), TERR = character())
  sub <- d[UBI == TRUE & PAIS == iso3, .(FOLIO, LNG, LAT)]
  if (!nrow(sub)) return(vacio)
  lim <- limites(iso3, nivel)
  if (is.null(lim)) return(NULL)
  clave <- paste(iso3, nivel, rlang::hash(sub))
  if (!is.null(.terr$asig[[clave]])) return(.terr$asig[[clave]])
  pts <- sf::st_as_sf(sub, coords = c("LNG", "LAT"), crs = 4326)
  hit <- tryCatch(suppressMessages(sf::st_intersects(pts, lim)), error = function(e) {
    # geometrías que la esfera no acepta: se repite en plano, que para «punto dentro de polígono» da lo mismo
    viejo <- suppressMessages(sf::sf_use_s2(FALSE)); on.exit(suppressMessages(sf::sf_use_s2(viejo)))
    suppressMessages(suppressWarnings(sf::st_intersects(pts, lim)))
  })
  cual <- vapply(hit, function(h) if (length(h)) h[1] else NA_integer_, 1L)
  out <- data.table(FOLIO = sub$FOLIO, TERR_ID = lim$TERR_ID[cual], TERR = lim$TERR[cual])[!is.na(TERR_ID)]
  if (length(.terr$asig) > 40) .terr$asig <- list()
  .terr$asig[[clave]] <- out
  out
}

# Tabla por territorio: cuántos llegaron, cuántos se resolvieron, cuántos siguen abiertos y cuánto tardan
resumen_territorio <- function(d, asig, ahora = Sys.time()) {
  x <- merge(d, asig, by = "FOLIO")
  if (!nrow(x)) return(data.table(TERR_ID = character(), TERR = character(), REPORTES = integer(), RESUELTOS = integer(),
                                  ABIERTOS = integer(), REZAGO = integer(), PCT = numeric(), DIAS = numeric()))
  x[, EDAD := as.numeric(difftime(ahora, CUANDO, units = "days"))]
  r <- x[, .(REPORTES = .N, RESUELTOS = sum(ESTADO == "Resuelto"), ABIERTOS = sum(ABIERTO),
             REZAGO = sum(ABIERTO & EDAD > DIAS_REZAGO), PROCEDEN = sum(ESTADO != "No procede"),
             DIAS = if (any(ESTADO == "Resuelto" & !is.na(DIAS))) stats::median(DIAS[ESTADO == "Resuelto"], na.rm = TRUE) else NA_real_),
         by = .(TERR_ID, TERR)]
  r[, PCT := fifelse(PROCEDEN > 0, RESUELTOS / PROCEDEN, NA_real_)][, PROCEDEN := NULL]
  setorder(r, -REPORTES, TERR)
  r[]
}
