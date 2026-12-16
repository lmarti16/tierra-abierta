# fuente.R · de dónde salen los reportes
#
# Los reportes viven en una hoja de Google con un servicio pegado (servicio/Code.gs). La app sólo lee.
# Nada de esto se escribe aquí: entra por variables de entorno. En la máquina salen de interno/local.env, que se
# arma copiando ejemplo.env; en línea, de las variables de la app que manda deploy.R. La carpeta interno/ es la
# parte privada de cada instalación: no se publica ni se sube a un repositorio.
#
#   TA_FUENTE_URL    liga del servicio (termina en /exec)
#   TA_FUENTE_LLAVE  llave de lectura
#   TA_REFRESCO_S    cada cuántos segundos se vuelve a preguntar (por defecto 10)
#   TA_WA_NUMERO     número de WhatsApp que recibe los reportes, con clave de país y sin signos
#
# La liga pública de la app no se configura aquí: la app la toma del navegador. Quien sí la necesita es el servicio,
# para contestar por WhatsApp con el enlace directo a cada reporte (APP_URL en servicio/Code.gs).
#
# Sin TA_FUENTE_URL la app no se cae: abre en modo muestra, con reportes simulados y marcados como tales.
# Sin TA_WA_NUMERO tampoco: no dibuja los botones de WhatsApp y lo avisa en «Cómo reportar».

.env_local <- Sys.getenv("TA_ENV", "interno/local.env")     # TA_ENV deja probar contra otro servicio sin tocar local.env
if (file.exists(.env_local)) readRenviron(.env_local)

FUENTE_URL   <- trimws(Sys.getenv("TA_FUENTE_URL", ""))
FUENTE_LLAVE <- trimws(Sys.getenv("TA_FUENTE_LLAVE", ""))
REFRESCO_S   <- suppressWarnings(as.numeric(Sys.getenv("TA_REFRESCO_S", "10")))
if (!is.finite(REFRESCO_S) || REFRESCO_S < 4) REFRESCO_S <- 10

PALABRA <- "reporte"     # la palabra que abre la conversación; es la misma que espera el servicio

# La liga que abre WhatsApp con la palabra ya escrita. Sin número no hay liga, y la app no dibuja el botón.
liga_wa <- function(numero, palabra = PALABRA) {
  numero <- gsub("\\D", "", paste0(numero, collapse = ""))
  if (!nzchar(numero)) return("")
  sprintf("https://wa.me/%s?text=%s", numero, utils::URLencode(palabra, reserved = TRUE))
}

# El número como se lee en pantalla: los de México (52 y diez dígitos) en grupos; los demás, con su clave de país.
numero_wa_txt <- function(numero) {
  numero <- gsub("\\D", "", paste0(numero, collapse = ""))
  if (!nzchar(numero)) return("")
  nacional <- sub("^521?", "", numero)
  if (startsWith(numero, "52") && nchar(nacional) == 10) {
    sprintf("%s %s %s", substr(nacional, 1, 2), substr(nacional, 3, 6), substr(nacional, 7, 10))
  } else paste0("+", numero)
}

WA_NUMERO <- gsub("\\D", "", Sys.getenv("TA_WA_NUMERO", ""))
WA_LIGA   <- liga_wa(WA_NUMERO)

ZONA <- "America/Mexico_City"     # la zona en la que el servicio escribe las fechas
RADIO_COTEJO <- 30                # metros: dos reportes del mismo tipo más cerca que esto cuentan como el mismo problema
DIAS_COTEJO  <- 45                # ... si además llegaron con menos de estos días de diferencia
DIAS_REZAGO  <- 7                 # un reporte abierto más de estos días cuenta como rezago
