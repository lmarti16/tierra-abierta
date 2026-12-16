# Lo que llega del servicio es texto escrito por cualquiera: aquí se vuelve una tabla confiable.

test_that("un reporte bien formado queda con sus tipos", {
  d <- normaliza(fila())
  expect_equal(nrow(d), 1L)
  expect_identical(d$FOLIO, 1L)
  expect_true(d$UBI)
  expect_equal(d$LAT, 19.4326)
  expect_equal(as.numeric(d$CUANDO), as.numeric(as.POSIXct("2026-12-01 10:00:00", tz = ZONA)))
  expect_true(d$ABIERTO)
  expect_true(is.na(d$DIAS))
})

test_that("sin filas devuelve la misma tabla, vacía", {
  d <- normaliza(NULL)
  expect_equal(nrow(d), 0L)
  expect_true(all(c("FOLIO", "CUANDO", "UBI", "ABIERTO", "DIAS", "N_EVI", "FOTO", "TIPOS") %in% names(d)))
  expect_identical(names(d), names(normaliza(fila())))
})

test_that("una ubicación que no es ubicación no llega al mapa", {
  d <- normaliza(filas(fila(FOLIO = "1", LAT = "abc"), fila(FOLIO = "2", LAT = "0", LNG = "0"),
                       fila(FOLIO = "3", LAT = "95"), fila(FOLIO = "4", LNG = "-190"), fila(FOLIO = "5", LAT = "", LNG = "")))
  expect_equal(nrow(d), 5L)
  expect_false(any(d$UBI))
  expect_true(all(is.na(d$LAT)) && all(is.na(d$LNG)))
})

test_that("tipos y estados desconocidos caen en un valor seguro", {
  d <- normaliza(fila(CATEGORIA = "<b>Raro</b>", ESTADO = "Hackeado"))
  expect_identical(d$CATEGORIA, "Otro")
  expect_identical(d$ESTADO, "Recibido")
})

test_that("folios repetidos o que no son número no se duplican ni entran", {
  d <- normaliza(filas(fila(FOLIO = "7"), fila(FOLIO = "7", DESCRIPCION = "otro"), fila(FOLIO = "x"), fila(FOLIO = "-3"), fila(FOLIO = "")))
  expect_identical(d$FOLIO, 7L)
})

test_that("la marca de tiempo del servicio manda sobre la fecha escrita", {
  t <- as.POSIXct("2026-12-05 08:30:00", tz = "UTC")
  d <- normaliza(fila(TS = sprintf("%.0f", as.numeric(t) * 1000), FECHA_HORA = "2020-01-01 00:00:00"))
  expect_equal(as.numeric(d$CUANDO), as.numeric(t))
  expect_equal(nrow(normaliza(fila(FECHA_HORA = "no es fecha"))), 0L)
})

test_that("los días para resolver se cuentan del reporte a la atención", {
  d <- normaliza(fila(ESTADO = "Resuelto", FECHA_PROCESO = "2026-12-02 10:00:00", FECHA_ATENCION = "2026-12-03 10:00:00"))
  expect_equal(d$DIAS, 2)
  expect_false(d$ABIERTO)
  # una fecha de atención anterior al reporte (error de captura) no da días negativos
  expect_equal(normaliza(fila(ESTADO = "Resuelto", FECHA_ATENCION = "2026-11-30 10:00:00"))$DIAS, 0)
})

test_that("la descripción se recorta y se limpia de saltos de línea", {
  d <- normaliza(fila(DESCRIPCION = paste0("  hola\n\n  mundo  ", strrep("x", 900))))
  expect_lte(nchar(d$DESCRIPCION), 500L)
  expect_true(startsWith(d$DESCRIPCION, "hola mundo"))
})

test_that("sólo se aceptan ligas de evidencia que son ligas", {
  u <- ligas('https://a.b/x.jpg javascript:alert(1) "https://x.y/z.png" https://c.d/v.mp4 ftp://e.f/g.jpg data:text/html,hola')
  expect_identical(u, c("https://a.b/x.jpg", "https://c.d/v.mp4"))
  expect_identical(ligas(""), character())
  expect_identical(ligas(NA), character())
  expect_identical(tipo_liga(c("https://a/x.JPG", "https://a/v.mp4?x=1", "https://a/n.ogg", "https://a/archivo", "muestra/bache.svg")),
                   c("foto", "video", "audio", "archivo", "foto"))
  d <- normaliza(fila(EVIDENCIA = "https://a.b/v.mp4 https://a.b/f.jpg https://a.b/n.opus"))
  expect_equal(d$N_EVI, 3L)
  expect_identical(d$FOTO, "https://a.b/f.jpg")
  expect_setequal(strsplit(d$TIPOS, " ")[[1]], c("foto", "video", "audio"))
})
