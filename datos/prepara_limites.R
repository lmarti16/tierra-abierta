# Prepara los límites que la app trae de fábrica (datos/limites/): los baja de geoBoundaries (datos abiertos), los
# simplifica y los guarda. Se corre a mano cuando se quiere agregar otro país de fábrica:
#
#   Rscript datos/prepara_limites.R MEX CHL
#
# Cada país tiene su propia fuente y su propia licencia: al agregar uno, anótalas en CREDITOS.md (las da la misma
# consulta: https://www.geoboundaries.org/api/current/gbOpen/<ISO3>/<ADM>/).
#
# Los países que no estén aquí también funcionan: la app los baja sola la primera vez que hacen falta.
.args_full <- commandArgs(trailingOnly = FALSE)
.f <- sub("^--file=", "", .args_full[grepl("^--file=", .args_full)])
if (length(.f)) setwd(file.path(dirname(normalizePath(.f[1])), ".."))
for (f in c("globals.R", "fuente.R", "territorio.R")) source(f, encoding = "UTF-8")
paises_arg <- commandArgs(trailingOnly = TRUE)
if (!length(paises_arg)) paises_arg <- c("MEX", "CHL")
dir.create("datos/limites", recursive = TRUE, showWarnings = FALSE)
for (iso in toupper(paises_arg)) for (nivel in c("local", "estado")) {
  adm <- nivel_adm(iso, nivel); destino <- file.path("datos", "limites", paste0(iso, "_", adm, ".rds"))
  cat(sprintf("%s %s ... ", iso, adm))
  g <- baja_limites(iso, adm, espera = 180)
  if (is.null(g)) { cat("no se pudo bajar\n"); next }
  n0 <- nrow(g); peso0 <- as.numeric(object.size(g)) / 1e6
  if (peso0 > 1.5) {
    s <- tryCatch(rmapshaper::ms_simplify(g, keep = min(1, 1.5 / peso0), keep_shapes = TRUE), error = function(e) NULL)
    if (!is.null(s) && nrow(s) == n0) g <- sf::st_make_valid(s)
  }
  g <- g[!sf::st_is_empty(g), ]
  saveRDS(g, destino, compress = "xz")
  cat(sprintf("%d polígonos (de %d) · %.1f MB en memoria (antes %.1f) · %.0f KB en disco · válidos: %d\n",
              nrow(g), n0, as.numeric(object.size(g)) / 1e6, peso0, file.size(destino) / 1024, sum(sf::st_is_valid(g))))
}
