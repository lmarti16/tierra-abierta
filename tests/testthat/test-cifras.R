# Las cifras de arriba y las frases que las acompañan.

test_that("el porcentaje resuelto no cuenta lo que no procede", {
  ahora <- as.POSIXct("2026-12-11 10:00:00", tz = ZONA)
  d <- normaliza(filas(
    fila(FOLIO = "1", FECHA_HORA = "2026-12-01 10:00:00"),                                                   # abierto hace 10 días: rezago
    fila(FOLIO = "2", FECHA_HORA = "2026-12-10 12:00:00", ESTADO = "En proceso", FECHA_PROCESO = "2026-12-10 18:00:00", QUIEN = "b"),
    fila(FOLIO = "3", FECHA_HORA = "2026-12-05 10:00:00", ESTADO = "Resuelto", FECHA_ATENCION = "2026-12-07 10:00:00", QUIEN = "c"),
    fila(FOLIO = "4", FECHA_HORA = "2026-12-06 10:00:00", ESTADO = "No procede", FECHA_ATENCION = "2026-12-06 12:00:00", QUIEN = "c")))
  r <- resumen(d, ahora)
  expect_equal(r$total, 4L)
  expect_equal(r$recibidos, 1L); expect_equal(r$proceso, 1L); expect_equal(r$resueltos, 1L); expect_equal(r$no_procede, 1L)
  expect_equal(r$abiertos, 2L)
  expect_equal(r$pct_resuelto, 1 / 3)
  expect_equal(r$mediana_dias, 2)
  expect_equal(r$rezago, 1L)
  expect_equal(r$ult24, 1L)
  expect_equal(r$personas, 3L)
})

test_that("sin reportes las cifras no truenan", {
  r <- resumen(normaliza(NULL))
  expect_equal(r$total, 0L)
  expect_true(is.na(r$pct_resuelto))
  expect_true(is.na(r$mediana_dias))
})

test_that("«hace cuánto» se dice como se dice", {
  t <- as.POSIXct("2026-12-16 12:00:00", tz = "UTC")
  expect_identical(hace(t - 10, t), "hace un momento")
  expect_identical(hace(t - 5 * 60, t), "hace 5 min")
  expect_identical(hace(t - 3 * 3600, t), "hace 3 h")
  expect_identical(hace(t - 30 * 3600, t), "ayer")
  expect_identical(hace(t - 4 * 86400, t), "hace 4 días")
  expect_identical(hace(as.POSIXct(NA), t), "")
})

test_that("los lapsos se escriben en la unidad que se entiende", {
  expect_identical(dias_txt(0.01), "menos de una hora")
  expect_identical(dias_txt(1 / 24), "1 hora")
  expect_identical(dias_txt(0.2), "5 horas")
  expect_identical(dias_txt(1), "1 día")
  expect_identical(dias_txt(3.44), "3.4 días")
  expect_identical(dias_txt(13.2), "13 días")
  expect_identical(dias_txt(NA_real_), "\u2014")
})

test_that("números, plurales, fechas y distancias", {
  expect_identical(plural(1, "reporte", "reportes"), "1 reporte")
  expect_identical(plural(1200, "reporte", "reportes"), "1,200 reportes")
  expect_identical(pct(0.634), "63%")
  t <- as.POSIXct("2026-12-16 19:05:00", tz = "UTC")
  expect_identical(fecha_txt(t, "America/Mexico_City"), "16 dic, 13:05")
  expect_identical(fecha_txt(t, "America/Santiago"), "16 dic, 16:05")
  expect_identical(fecha_txt(t, "America/Mexico_City", hora = FALSE), "16 dic")
  expect_identical(zona_ok("No/Existe"), ZONA)
  expect_identical(zona_ok("America/Santiago"), "America/Santiago")
  expect_equal(km_entre(19.4326, -99.1332, 20.6736, -103.344), 461, tolerance = 0.03)      # CDMX a Guadalajara
})
