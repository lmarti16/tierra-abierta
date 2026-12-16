# deploy.R · publica Tierra Abierta en Posit Connect Cloud
#
#   Rscript deploy.R --check   # corre las pruebas y lista lo que viajaría; no publica
#   Rscript deploy.R           # publica
#
# La cuenta, el número de WhatsApp y las llaves salen de interno/local.env (se arma copiando ejemplo.env). El
# servidor va siempre explícito: si la máquina tiene cuentas en más de uno, rsconnect puede elegir otro.
#
# Qué viaja: sólo lo de la lista (app_files). Nunca interno/ (las llaves y las ligas de la instalación), servicio/,
# tests/, respaldos ni README.
#
# Llaves: se leen de interno/local.env y de las variables de esta máquina, y se mandan como variables de la app
# (envVars). No van en ningún archivo publicado: antes de publicar se busca cada llave, letra por letra, en todo lo
# que viaja, y si aparece se aborta.
#
# Después del primer deploy conviene revisar, en el panel de Connect Cloud (Settings de la app):
#   Runtime : Max worker processes 4 · Startup timeout 120 s · Idle timeout 60 s

.f <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
if (length(.f)) setwd(dirname(normalizePath(.f[1])))
args <- commandArgs(trailingOnly = TRUE)

alto <- function(...) { cat("ABORTA: ", ..., "\n", sep = ""); quit(status = 1) }
`%||%` <- function(a, b) if (is.null(a) || !length(a)) b else a

env <- "interno/local.env"
if (!file.exists(env)) alto("no existe ", env, ": copia ejemplo.env a ", env, " y llénalo.")
readRenviron(env)

APP_NAME  <- Sys.getenv("TA_APP_NOMBRE", "tierra-abierta")
APP_TITLE <- "Tierra Abierta · reportes ciudadanos"
SERVER    <- Sys.getenv("TA_SERVIDOR", "connect.posit.cloud")
ACCOUNT   <- Sys.getenv("TA_CUENTA", "")
if (!nzchar(ACCOUNT)) alto("falta TA_CUENTA en ", env, " (el nombre de la cuenta en ", SERVER, ").")
APP_DIR   <- normalizePath(getwd(), winslash = "/")
RSCRIPT   <- file.path(R.home("bin"), "Rscript")

app_files <- unique(c(
  "app.R", "globals.R", "fuente.R", "utils.R", "territorio.R", "reportes.R", "ficha.R", "corte.R",
  "mod_vivo.R", "mod_avance.R", "mod_datos.R",
  list.files("datos/limites", pattern = "\\.rds$", full.names = TRUE),
  list.files("www", recursive = TRUE, full.names = TRUE)
))

faltan <- app_files[!file.exists(app_files)]
if (length(faltan)) alto("faltan archivos de la lista:\n  - ", paste(faltan, collapse = "\n  - "))
if (length(app_files) < 20) alto("la lista salió demasiado corta (", length(app_files), " archivos): revisa la carpeta.")

# ---- candado 1: nada delicado en la lista --------------------------------------------------------------------------
prohibido <- grepl(paste0("(^|/)\\.Renviron$|(^|/)\\.Rprofile$|^interno/|^servicio/|^tests/|(^|/)\\.git|\\.env$|\\.BAK|\\.bak|\\.bat$|",
                          "README|CREDITOS|\\.Rproj|^rsconnect/|_backup|deploy\\.R$|arranca_local\\.R$|\\.gs$|\\.txt$"), app_files)
if (any(prohibido)) alto("la lista incluye archivos que NO deben viajar:\n  - ", paste(app_files[prohibido], collapse = "\n  - "))

# ---- variables de la app -------------------------------------------------------------------------------------------
VARS <- c("TA_FUENTE_URL", "TA_FUENTE_LLAVE")
vacias <- VARS[!nzchar(Sys.getenv(VARS))]
if (length(vacias)) alto("variables vacías: ", paste(vacias, collapse = ", "))
if (!grepl("^https://", Sys.getenv("TA_FUENTE_URL"))) alto("TA_FUENTE_URL no es una dirección https (¿quedó apuntando al servicio de pruebas?).")
if (nzchar(Sys.getenv("CARTO_BASEMAPS_KEY"))) VARS <- c(VARS, "CARTO_BASEMAPS_KEY") else cat("Aviso: sin CARTO_BASEMAPS_KEY la app usa los mapas base de Esri.\n")
if (!nzchar(Sys.getenv("TA_WA_NUMERO"))) cat("Aviso: sin TA_WA_NUMERO la app no dibuja los botones de WhatsApp.\n")
for (v in c("TA_WA_NUMERO", "TA_REFRESCO_S")) if (nzchar(Sys.getenv(v))) VARS <- c(VARS, v)

# ---- candado 2: ninguna llave escrita en lo que viaja --------------------------------------------------------------
lee_env <- function(f) {
  if (!file.exists(f)) return(character())
  l <- grep("^[A-Z_]+=", readLines(f, warn = FALSE, encoding = "UTF-8"), value = TRUE)
  stats::setNames(trimws(sub("^[A-Z_]+=", "", l)), sub("=.*$", "", l))
}
secretos <- c(lee_env(env), lee_env("interno/hoja/llaves.env"), CARTO_BASEMAPS_KEY = Sys.getenv("CARTO_BASEMAPS_KEY"))
secretos <- secretos[!names(secretos) %in% c("TA_CUENTA", "TA_SERVIDOR", "TA_APP_NOMBRE", "TA_REFRESCO_S")]     # no son llaves
if (file.exists("interno/hoja/URL_WEBAPP.txt")) secretos <- c(secretos, URL_WEBAPP = trimws(readLines("interno/hoja/URL_WEBAPP.txt", warn = FALSE)[1]))
secretos <- secretos[nchar(secretos) >= 8]
de_texto <- app_files[grepl("\\.(R|js|css|svg|html|json|md)$", app_files, ignore.case = TRUE)]
for (f in de_texto) {
  txt <- paste(readLines(f, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  for (k in names(secretos)) if (grepl(secretos[[k]], txt, fixed = TRUE)) alto(f, " trae escrito el valor de ", k, ".")
  if (grepl("sk-[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{12,}|AIza[A-Za-z0-9_-]{20,}|script\\.google\\.com/macros/s/", txt)) alto(f, " trae algo con forma de llave o la liga del servicio.")
}

# ---- las pruebas tienen que pasar ----------------------------------------------------------------------------------
if (!"--sin-pruebas" %in% args) {
  cat("Corriendo las pruebas...\n")
  if (system2(RSCRIPT, shQuote(file.path("tests", "corre_pruebas.R"))) != 0) alto("las pruebas no pasaron: no se publica.")
}

acc <- rsconnect::accounts()
if (!any(acc$name == ACCOUNT & acc$server == SERVER)) {
  alto("no está ligada ", ACCOUNT, "@", SERVER, ". Correr una vez en la consola de R: rsconnect::connectCloudUser()")
}

tam <- file.info(app_files)$size
cat(sprintf("\nLo que viaja: %d archivos · %.1f MB\n", length(app_files), sum(tam) / 1e6))
suelto <- !grepl("^www/(t27|muestra)/", app_files)
for (i in which(suelto)) cat(sprintf("  %7.0f KB  %s\n", tam[i] / 1024, app_files[i]))
cat(sprintf("  %7.0f KB  www/t27 y www/muestra (%d archivos de diseño y dibujos)\n", sum(tam[!suelto]) / 1024, sum(!suelto)))
cat("Variables de la app (sólo los nombres):", paste(VARS, collapse = ", "), "\n")
cat("Llaves buscadas en lo que viaja:", length(secretos), "· ninguna aparece.\n")

if ("--check" %in% args) { cat("\n--check: no se publicó nada.\n"); quit(status = 0) }

cat("\nPublicando ", APP_NAME, " en ", SERVER, " ...\n", sep = "")
rsconnect::deployApp(
  appDir = APP_DIR, appName = APP_NAME, appTitle = APP_TITLE,
  account = ACCOUNT, server = SERVER,
  appFiles = app_files, envVars = VARS,
  forceUpdate = TRUE, launch.browser = FALSE
)

# Connect Cloud crea el contenido como privado: se abre la liga (la app es pública, sin cuentas).
d <- rsconnect::deployments(APP_DIR)
d <- d[d$server == SERVER & d$name == APP_NAME, , drop = FALSE]
if (nrow(d) == 1) {
  cl <- rsconnect:::clientForAccount(rsconnect::accountInfo(ACCOUNT, SERVER))
  x <- cl$getContent(d$appId)
  if (!identical(x$access, "public")) {
    cl$withTokenRefreshRetry(rsconnect:::PATCH_JSON, paste0("/contents/", d$appId), list(access = "public"))
    x <- cl$getContent(d$appId)
  }
  cat("\nAcceso de la liga:", x$access, "\n")
  publica <- as.character(x$current_revision$url %||% "")          # la liga que se comparte
  cat("Liga pública :", publica, "\n")
  cat("Panel        :", paste0("https://connect.posit.cloud/", ACCOUNT, "/content/", d$appId), "\n")
  writeLines(c(paste("fecha", format(Sys.time(), "%Y-%m-%d %H:%M"), sep = "="), paste("liga_publica", publica, sep = "="),
               paste("panel", paste0("https://connect.posit.cloud/", ACCOUNT, "/content/", d$appId), sep = "=")), "interno/ULTIMO_DEPLOY.txt")
}
cat("\nListo.\n")
