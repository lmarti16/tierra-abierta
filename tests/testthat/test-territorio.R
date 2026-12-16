# Países y límites: cada reporte cae en su país, su estado y su municipio, en cualquier parte del mundo.

lugares <- function() enriquece(normaliza(filas(
  fila(FOLIO = "1", LAT = "19.4326", LNG = "-99.1332"),           # Zócalo, Ciudad de México
  fila(FOLIO = "2", LAT = "20.6767", LNG = "-103.3475"),          # centro de Guadalajara
  fila(FOLIO = "3", LAT = "-33.4372", LNG = "-70.6506"),          # Plaza de Armas, Santiago
  fila(FOLIO = "4", LAT = "40.4168", LNG = "-3.7038"),            # Puerta del Sol, Madrid
  fila(FOLIO = "5", LAT = "-20", LNG = "-140"),                   # en medio del Pacífico
  fila(FOLIO = "6", LAT = "", LNG = ""))))                        # sin ubicación

test_that("cada punto cae en su país", {
  d <- lugares()[order(FOLIO)]
  expect_identical(d$PAIS, c("MEX", "MEX", "CHL", "ESP", NA, NA))
  expect_identical(nombre_pais(c("MEX", "CHL", "ESP")), c("México", "Chile", "España"))
  expect_identical(nombre_pais("ZZZ"), "ZZZ")
})

test_that("México: alcaldía y estado, con el nombre que usa la gente", {
  withr::local_dir(RAIZ)
  d <- lugares()
  a <- asigna_territorio(d, "MEX", "local")[order(FOLIO)]
  expect_identical(a$FOLIO, c(1L, 2L))
  expect_identical(a$TERR, c("Cuauhtémoc", "Guadalajara"))
  e <- asigna_territorio(d, "MEX", "estado")[order(FOLIO)]
  expect_identical(e$TERR, c("Ciudad de México", "Jalisco"))
  expect_true(limites_en_memoria("MEX", "local"))
})

test_that("Chile: la comuna es el tercer nivel y los acentos llegan bien", {
  withr::local_dir(RAIZ)
  d <- lugares()
  expect_identical(nivel_adm("CHL", "local"), "ADM3")
  expect_identical(nivel_adm("MEX", "local"), "ADM2")
  expect_identical(asigna_territorio(d, "CHL", "local")$TERR, "Santiago")
  reg <- asigna_territorio(d, "CHL", "estado")$TERR
  expect_match(reg, "Metropolitana")
  expect_false(any(grepl("\u00c3", limites("CHL", "estado")$TERR)))
})

test_that("la tabla por territorio cuadra con los reportes", {
  withr::local_dir(RAIZ)
  d <- lugares()
  r <- resumen_territorio(d[PAIS == "MEX"], asigna_territorio(d, "MEX", "local"))
  expect_equal(sum(r$REPORTES), 2L)
  expect_equal(sum(r$ABIERTOS), 2L)
  expect_true(all(r$PCT == 0))
  vacio <- resumen_territorio(d[0], asigna_territorio(d[0], "MEX", "local"))
  expect_equal(nrow(vacio), 0L)
})

test_that("un código de país que no es código no sale a buscar nada", {
  expect_null(limites("mx"))
  expect_null(limites(NA))
  expect_null(limites("MEXICO"))
})

test_that("los nombres con acentos rotos se reparan", {
  g <- data.frame(TERR = c("Regi\u00c3\u00b3n de Valpara\u00c3\u00adso", "Jalisco", "Distrito Federal"), stringsAsFactors = FALSE)
  expect_identical(arregla_nombres(g, "MEX_ADM1")$TERR, c("Región de Valparaíso", "Jalisco", "Ciudad de México"))
  expect_identical(arregla_nombres(g, "OTRO")$TERR[3], "Distrito Federal")
  expect_identical(arregla_nombres(data.frame(TERR = c("Bogotá, D.c.", "San José")), "COL_ADM2")$TERR, c("Bogotá, D.C.", "San José"))
})
