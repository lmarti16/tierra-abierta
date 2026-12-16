# Lo que se dibuja: nada de lo que escribe la gente puede volverse código en la página.

malo <- function() enriquece(normaliza(fila(
  DESCRIPCION = "<script>alert(1)</script><img src=x onerror=alert(2)>", RESPUESTA = "<b onmouseover=alert(3)>hola</b>",
  EVIDENCIA = "https://a.b/foto.jpg javascript:alert(4)", ESTADO = "Resuelto", FECHA_ATENCION = "2026-12-02 10:00:00",
  EVIDENCIA_ATENCION = "https://a.b/despues.jpg")))

test_that("el renglón, el globo y la ficha escapan lo que escribe la gente", {
  r <- malo()
  piezas <- c(as.character(item_reporte(r, "ver")), globo_html(r, ZONA, "ver"), as.character(ficha_reporte(r, r, ZONA, "ver")))
  for (h in piezas) {
    expect_false(grepl("<script", h, fixed = TRUE))
    expect_false(grepl("<img src=x", h, fixed = TRUE))
    expect_false(grepl("<b onmouseover", h, fixed = TRUE))
    expect_false(grepl("javascript:", h, fixed = TRUE))
  }
  expect_match(piezas[1], "&lt;script&gt;", fixed = TRUE)
  expect_match(piezas[3], "Antes: lo que mandó quien reportó", fixed = TRUE)
  expect_match(piezas[3], "Después: lo que mandó la autoridad", fixed = TRUE)
  expect_match(piezas[3], "Respuesta de la autoridad", fixed = TRUE)
})

test_that("un reporte sin foto, sin texto y sin ubicación también se dibuja", {
  r <- enriquece(normaliza(fila(DESCRIPCION = "", LAT = "", LNG = "")))
  expect_match(as.character(item_reporte(r, "ver")), "Sin descripción", fixed = TRUE)
  f <- as.character(ficha_reporte(r, r, ZONA, "ver"))
  expect_match(f, "Este reporte llegó sin foto", fixed = TRUE)
  expect_match(f, "Llegó sin ubicación", fixed = TRUE)
})

test_that("la línea de avance marca hasta dónde va cada reporte", {
  hechos <- function(...) lengths(regmatches(x <- as.character(linea_avance(enriquece(normaliza(fila(...))), ZONA)), gregexpr('class="hecho"', x)))
  expect_equal(hechos(), 1L)
  expect_equal(hechos(ESTADO = "En proceso", FECHA_PROCESO = "2026-12-01 12:00:00"), 2L)
  expect_equal(hechos(ESTADO = "Resuelto", FECHA_PROCESO = "2026-12-01 12:00:00", FECHA_ATENCION = "2026-12-02 12:00:00"), 3L)
  expect_match(as.character(linea_avance(enriquece(normaliza(fila(ESTADO = "No procede", FECHA_ATENCION = "2026-12-02 12:00:00"))), ZONA)), "No procede")
})

test_that("una cifra sin dato se escribe con raya, no con NA", {
  expect_match(as.character(cifra("k", "Etiqueta", NA)), "\u2014", fixed = TRUE)
  expect_match(as.character(cifra("k", "Etiqueta", 1234)), "1,234", fixed = TRUE)
  expect_match(as.character(cifra("k", "Etiqueta", 63, sufijo = "%")), "63%", fixed = TRUE)
})

test_that("sin fuente configurada la app dice la verdad sobre lo que muestra", {
  expect_false(fuente_viva())
  expect_identical(rotulo_fuente("muestra")$texto, "Muestra")
  expect_identical(rotulo_fuente("vivo")$texto, "Conectando")
  expect_equal(nrow(reportes_vivos()), 0L)
})

test_that("el corte en Word se arma con reportes y sin reportes", {
  withr::local_dir(RAIZ)
  m <- muestra(); mx <- m[PAIS == "MEX"]
  f1 <- tempfile(fileext = ".docx"); f2 <- tempfile(fileext = ".docx"); f3 <- tempfile(fileext = ".docx")
  on.exit(unlink(c(f1, f2, f3)), add = TRUE)
  corte_word(f1, mx, resumen_territorio(mx, asigna_territorio(mx, "MEX", "local")), pais = "México", tz = ZONA)
  corte_word(f2, m[0], NULL, pais = "", tz = ZONA)
  corte_word(f3, mx, NULL, pais = "México", tz = "America/Santiago")
  expect_gt(file.size(f1), 8000)
  expect_gt(file.size(f2), 4000)
  expect_gt(file.size(f3), 8000)
})

test_that("sin número de WhatsApp no hay liga rota ni botón", {
  expect_identical(liga_wa(""), "")
  expect_identical(liga_wa(character()), "")
  expect_identical(liga_wa("+52 1 55 0000 0000"), "https://wa.me/5215500000000?text=reporte")
  expect_identical(WA_LIGA, "")                    # las pruebas corren sin número configurado
  expect_null(boton_wa())
  b <- as.character(boton_wa(liga = liga_wa("56 9 0000 0000")))
  expect_match(b, 'href="https://wa.me/56900000000?text=reporte"', fixed = TRUE)
  expect_match(b, "Reportar por WhatsApp", fixed = TRUE)
  # el encabezado no deja un hueco cuando el botón no existe
  expect_false(grepl("t27-head-acc", as.character(t27_head("a", "b", "c", boton_wa())), fixed = TRUE))
  expect_true(grepl("t27-head-acc", as.character(t27_head("a", "b", "c", boton_wa(liga = "https://wa.me/1"))), fixed = TRUE))
})

test_that("el número se escribe en grupos si es de México y con su clave si es de otro país", {
  expect_identical(numero_wa_txt("5215512345678"), "55 1234 5678")
  expect_identical(numero_wa_txt("525512345678"), "55 1234 5678")
  expect_identical(numero_wa_txt("56 9 1234 5678"), "+56912345678")
  expect_identical(numero_wa_txt(""), "")
})

test_that("«Cómo reportar» se dibuja con número y sin número", {
  sin <- as.character(reportar_ui("r"))
  expect_match(sin, "Sin WhatsApp conectado", fixed = TRUE)
  expect_false(grepl("wa.me", sin, fixed = TRUE))
})
