# Arranca la app en esta máquina.
#   Rscript arranca_local.R [puerto] [archivo de variables]
# Sin argumentos: puerto 8845 y las variables de interno/local.env (el servicio real de la instalación; si ese
# archivo no existe, la app abre con la muestra).
# Con servicio/prueba.env: el servicio de esta máquina (node servicio/servidor_local.js), para ensayar sin tocar
# la hoja real.
a <- commandArgs(trailingOnly = TRUE)
f <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))[1]
raiz <- normalizePath(dirname(f), winslash = "/")
if (length(a) >= 2) Sys.setenv(TA_ENV = a[2])
shiny::runApp(raiz, port = as.integer(if (length(a)) a[1] else 8845), host = "127.0.0.1", launch.browser = FALSE)
