# Corre las pruebas de Tierra Abierta. No lee la hoja real, no necesita llaves y no usa internet
# (los países y los límites de México y Chile vienen con la app).
#
#   Rscript tests/corre_pruebas.R
#
# Termina con código 1 si algo falla; deploy.R las corre antes de publicar.

.f <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
RAIZ <- normalizePath(if (length(.f)) file.path(dirname(.f[1]), "..") else ".", winslash = "/")
setwd(RAIZ)
Sys.setenv(TA_ENV = "no_existe.env", TA_FUENTE_URL = "", TA_FUENTE_LLAVE = "", TA_WA_NUMERO = "")     # las pruebas nunca tocan la fuente real

e <- new.env(parent = globalenv())
for (f in c("globals.R", "fuente.R", "utils.R", "territorio.R", "reportes.R", "ficha.R", "corte.R",
            "mod_vivo.R", "mod_avance.R", "mod_datos.R")) source(f, local = e, encoding = "UTF-8")
e$RAIZ <- RAIZ

# Un reporte como lo manda el servicio: todo texto
e$fila <- function(...) {
  base <- list(FOLIO = "1", FECHA_HORA = "2026-12-01 10:00:00", CATEGORIA = "Bache", DESCRIPCION = "Hoyo en la esquina",
               LAT = "19.4326", LNG = "-99.1332", EVIDENCIA = "", ESTADO = "Recibido", RESPUESTA = "", EVIDENCIA_ATENCION = "",
               FECHA_PROCESO = "", FECHA_ATENCION = "", QUIEN = "a1", TS = "")
  as.data.frame(utils::modifyList(base, list(...)), stringsAsFactors = FALSE)
}
e$filas <- function(...) do.call(rbind, list(...))

r <- as.data.frame(testthat::test_dir(file.path(RAIZ, "tests", "testthat"), env = e, reporter = "summary", stop_on_failure = FALSE))
cat(sprintf("\n%d comprobaciones en %d pruebas · %d fallas · %d errores\n", sum(r$nb), nrow(r), sum(r$failed), sum(r$error)))
quit(status = if (sum(r$failed) + sum(r$error) > 0) 1 else 0)
