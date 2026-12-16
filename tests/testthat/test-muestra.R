# La muestra (reportes simulados) tiene que parecerse en todo a lo real, para que la app se vea igual con una u otra.

test_that("la muestra tiene la misma forma que los reportes reales", {
  m <- muestra()
  expect_gt(nrow(m), 300L)
  expect_identical(names(m), names(reportes_vivos()))
  expect_false(anyDuplicated(m$FOLIO) > 0)
  expect_true(all(m$CATEGORIA %in% CATEGORIAS))
  expect_true(all(m$ESTADO %in% ESTADOS))
  expect_true(all(m$CUANDO <= Sys.time() + 1))
  expect_true(all(m$DIAS[m$ESTADO == "Resuelto"] >= 0))
  expect_gte(uniqueN(m$PAIS[!is.na(m$PAIS)]), 4L)
  expect_gt(sum(m$N_GRUPO > 1), 10L)                 # hay problemas repetidos por varias personas
  expect_true(all(grepl("^muestra/", m$FOTO[nzchar(m$FOTO)])))
})

test_that("la muestra del mismo día es siempre la misma", {
  t <- as.POSIXct("2026-12-16 12:00:00", tz = ZONA)
  expect_identical(muestra_genera(t), muestra_genera(t))
})

test_that("los dibujos de la muestra existen", {
  expect_true(all(file.exists(file.path(RAIZ, "www", c(unname(ARCHIVO_MUESTRA), "muestra/resuelto.svg")))))
})
