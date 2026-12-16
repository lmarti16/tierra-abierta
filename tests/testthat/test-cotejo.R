# El cotejo: el mismo problema reportado por varias personas cuenta como uno.
M <- 1 / 111320      # un metro, en grados de latitud

test_that("tres reportes del mismo tipo a unos metros son un solo problema", {
  d <- agrupa_cercanos(normaliza(filas(
    fila(FOLIO = "1", QUIEN = "a"), fila(FOLIO = "2", QUIEN = "b", LAT = as.character(19.4326 + 8 * M)),
    fila(FOLIO = "3", QUIEN = "c", LAT = as.character(19.4326 - 9 * M)))))
  expect_equal(uniqueN(d$GRUPO), 1L)
  expect_false(anyNA(d$GRUPO))
  expect_true(all(d$N_GRUPO == 3L))
  expect_true(all(d$PERSONAS == 3L))
  g <- grupos(d)
  expect_equal(nrow(g), 1L)
  expect_equal(g$N, 3L)
  expect_true(g$ABIERTO)
})

test_that("la misma persona tres veces cuenta como una persona", {
  d <- agrupa_cercanos(normaliza(filas(fila(FOLIO = "1"), fila(FOLIO = "2"), fila(FOLIO = "3"))))
  expect_true(all(d$N_GRUPO == 3L))
  expect_true(all(d$PERSONAS == 1L))
})

test_that("otro tipo, otro lugar u otra época no se juntan", {
  d <- agrupa_cercanos(normaliza(filas(
    fila(FOLIO = "1"),
    fila(FOLIO = "2", CATEGORIA = "Basura"),                                   # mismo lugar, otro tipo
    fila(FOLIO = "3", LAT = as.character(19.4326 + 200 * M)),                  # mismo tipo, a 200 metros
    fila(FOLIO = "4", FECHA_HORA = "2026-09-01 10:00:00"))))                   # mismo lugar y tipo, tres meses antes
  expect_true(all(is.na(d$GRUPO)))
  expect_true(all(d$N_GRUPO == 1L))
  expect_equal(nrow(grupos(d)), 0L)
})

test_that("la cercanía se encadena: A cerca de B y B cerca de C", {
  d <- agrupa_cercanos(normaliza(filas(
    fila(FOLIO = "1"), fila(FOLIO = "2", LAT = as.character(19.4326 + 25 * M)), fila(FOLIO = "3", LAT = as.character(19.4326 + 50 * M)))))
  expect_equal(uniqueN(d$GRUPO), 1L)
  expect_true(all(d$N_GRUPO == 3L))
})

test_that("lo que no procede y lo que no tiene ubicación no entra al cotejo", {
  d <- agrupa_cercanos(normaliza(filas(
    fila(FOLIO = "1"), fila(FOLIO = "2", ESTADO = "No procede"), fila(FOLIO = "3", LAT = "", LNG = ""))))
  expect_true(all(is.na(d$GRUPO)))
})

test_that("el radio es el que dice la configuración", {
  cerca <- agrupa_cercanos(normaliza(filas(fila(FOLIO = "1"), fila(FOLIO = "2", LAT = as.character(19.4326 + (RADIO_COTEJO - 4) * M)))))
  lejos <- agrupa_cercanos(normaliza(filas(fila(FOLIO = "1"), fila(FOLIO = "2", LAT = as.character(19.4326 + (RADIO_COTEJO + 6) * M)))))
  expect_true(all(cerca$N_GRUPO == 2L))
  expect_true(all(lejos$N_GRUPO == 1L))
})
