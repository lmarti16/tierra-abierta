/**
 * @OnlyCurrentDoc
 * Con esta marca el permiso que pide Google es sólo sobre esta hoja, no sobre todas las hojas de la cuenta.
 */
// Tierra Abierta · reportes ciudadanos. Vive pegado a la hoja «Tierra Abierta · Reportes».
// Un solo servicio para las tres puntas. Sin la llave no contesta nada.
//
//   El bot de WhatsApp (ManyChat sólo transporta; la conversación vive aquí):
//     POST {action:"start", uid, wa, nombre}                         → {status:"pregunta", texto}
//     POST {action:"answer", uid, texto}                             → {status:"pregunta"|"fin"|"cancel", estado, texto, id}
//     POST {action:"adjuntos", uid, id, ubicacion, foto, audio}      → {status:"ok", texto}   (completa el renglón del folio id)
//   Cualquier otro cliente (un formulario, otra app):
//     POST {accion:"registrar", uid, categoria, descripcion, ubicacion | lat+lng, foto, video}  → {status, texto, folio}
//   La app (lectura pública: nunca salen nombres, teléfonos ni identificadores):
//     GET  ?accion=leer&llave=...                                    → {ok:true, filas:[{FOLIO, FECHA_HORA, ...}], total, leido}
//   Quien atiende (lleva además la llave de la autoridad):
//     POST {accion:"atender", llave_gob, folio, estado, respuesta, evidencia} → {status, texto}
//
// El estado también se cambia a mano en la hoja (columna ESTADO): al hacerlo se sella la fecha sola.
// Publicar: Implementar → Nueva implementación → Aplicación web → Ejecutar como: yo · Acceso: cualquier persona.

var VERSION = 1;
var TZ = "America/Mexico_City";
var LLAVE = "__LLAVE__";            // el bot y la app
var LLAVE_GOB = "__LLAVE_GOB__";    // quien cambia el estado desde fuera de la hoja
var SAL = "__SAL__";                // para que el identificador público de quien reporta no se pueda revertir
var APP_URL = "__APP_URL__";        // liga pública de la app; el cierre manda la liga directa al reporte
var PALABRA = "reporte";            // la palabra que abre el flujo en WhatsApp
var HOJA = "Reportes";
var AUTOPUBLICAR = true;            // false: cada reporte nace oculto hasta que alguien escriba «sí» en PUBLICO
var LIMITE_DIA = 30;                // reportes por persona al día
var ENC = ["FOLIO", "FECHA_HORA", "CATEGORIA", "DESCRIPCION", "UBICACION", "LAT", "LNG", "EVIDENCIA", "ESTADO", "RESPUESTA",
           "EVIDENCIA_ATENCION", "FECHA_PROCESO", "FECHA_ATENCION", "PUBLICO", "QUIEN", "NOMBRE_WA", "CELULAR_WA", "UID", "TS"];
// Lo único que sale por «leer». NOMBRE_WA, CELULAR_WA y UID no están aquí a propósito.
var PUBLICAS = ["FOLIO", "FECHA_HORA", "CATEGORIA", "DESCRIPCION", "LAT", "LNG", "EVIDENCIA", "ESTADO", "RESPUESTA",
                "EVIDENCIA_ATENCION", "FECHA_PROCESO", "FECHA_ATENCION", "QUIEN", "TS"];
var CATEGORIAS = { "1": "Bache", "2": "Luminaria apagada", "3": "Fuga de agua", "4": "Basura", "5": "Semáforo o señal", "6": "Otro" };
var ESTADOS = ["Recibido", "En proceso", "Resuelto", "No procede"];
var CAMPOS = ["accion", "action", "llave", "llave_gob", "uid", "wa", "texto", "id", "folio", "nombre", "categoria", "descripcion",
              "ubicacion", "lat", "lng", "lon", "foto", "audio", "video", "archivo", "estado", "respuesta", "evidencia"];

function ahora() { return Utilities.formatDate(new Date(), TZ, "yyyy-MM-dd HH:mm:ss"); }
function hoy() { return Utilities.formatDate(new Date(), TZ, "yyyy-MM-dd"); }
function fecha(v) { return (v instanceof Date) ? Utilities.formatDate(v, TZ, "yyyy-MM-dd HH:mm:ss") : String(v == null ? "" : v); }
function json(o) { return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON); }
function col(nombre) { return ENC.indexOf(nombre) + 1; }

// La hoja de reportes, con encabezados y listas de opciones. La primera vez toma la «Hoja 1» vacía y le pone nombre.
function hoja() {
  var ss = SpreadsheetApp.getActiveSpreadsheet(), h = ss.getSheetByName(HOJA);
  if (!h) {
    var primera = ss.getSheets()[0];
    h = (primera.getLastRow() === 0) ? primera.setName(HOJA) : ss.insertSheet(HOJA);
  }
  if (h.getLastRow() === 0) {
    h.getRange(1, 1, 1, ENC.length).setValues([ENC]).setFontWeight("bold").setBackground("#060807").setFontColor("#3CE856");
    h.setFrozenRows(1);
    h.getRange("A:A").setNumberFormat("0");
    ["FECHA_HORA", "DESCRIPCION", "UBICACION", "EVIDENCIA", "RESPUESTA", "EVIDENCIA_ATENCION", "FECHA_PROCESO", "FECHA_ATENCION",
     "QUIEN", "NOMBRE_WA", "CELULAR_WA", "UID"].forEach(function (c) { h.getRange(1, col(c), h.getMaxRows(), 1).setNumberFormat("@"); });
    try {
      var lista = function (ops) { return SpreadsheetApp.newDataValidation().requireValueInList(ops, true).setAllowInvalid(true).build(); };
      h.getRange(2, col("ESTADO"), h.getMaxRows() - 1, 1).setDataValidation(lista(ESTADOS));
      h.getRange(2, col("PUBLICO"), h.getMaxRows() - 1, 1).setDataValidation(lista(["sí", "no"]));
    } catch (err) { /* sin listas de opciones la hoja funciona igual */ }
  }
  return h;
}

// Lo que manda el bot: JSON, o formulario. ManyChat no escapa comillas ni saltos de línea: se rescata a mano.
function params(e) {
  var p = {};
  if (e && e.parameter) Object.keys(e.parameter).forEach(function (k) { p[k] = e.parameter[k]; });
  var raw = e && e.postData && e.postData.contents;
  if (raw) {
    try { var b = JSON.parse(raw); Object.keys(b).forEach(function (k) { p[k] = b[k]; }); }
    catch (err) {
      var alt = CAMPOS.join("|");
      var re = new RegExp('"(' + alt + ')"\\s*:\\s*"([\\s\\S]*?)"\\s*(?=,\\s*"(?:' + alt + ')"\\s*:|}\\s*$)', "g"), m;
      while ((m = re.exec(raw))) p[m[1]] = m[2];
    }
  }
  // Un campo vacío del contacto llega como el marcador crudo «{{cuf_123}}»: se toma como vacío.
  Object.keys(p).forEach(function (k) { if (/^\s*\{\{[^}]*\}\}\s*$/.test(String(p[k]))) p[k] = ""; });
  return p;
}

// Respuestas que significan «no lo tengo»
function dato(x) {
  var s = String(x == null ? "" : x).replace(/\s+/g, " ").trim();
  return /^(0|no|n|na|ninguno|ninguna|omitir|saltar|sin|-|\.)$/i.test(s) ? "" : s;
}
function esLiga(x) { return /^https?:\/\/\S+$/i.test(String(x || "").trim()); }
function plano(x) { return String(x || "").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, ""); }

// Categoría a partir del número o de lo que la persona escribió con sus palabras
function categoriaDe(x) {
  var s = dato(x), n = s.replace(/\D/g, ""), t = plano(s);
  if (CATEGORIAS[s]) return CATEGORIAS[s];
  if (n.length === 1 && CATEGORIAS[n] && s.length <= 3) return CATEGORIAS[n];
  if (/bache|hoyo|socavon|hundimiento/.test(t)) return CATEGORIAS["1"];
  if (/lumin|lampara|alumbrado|farol|foco|poste|sin luz|apagad/.test(t)) return CATEGORIAS["2"];
  if (/fuga|agua|drenaje|coladera|alcantarilla|inundac/.test(t)) return CATEGORIAS["3"];
  if (/basura|tiradero|escombro|desecho/.test(t)) return CATEGORIAS["4"];
  if (/semaforo|senal|tope|cruce/.test(t)) return CATEGORIAS["5"];
  return CATEGORIAS["6"];
}
function estadoDe(x) {
  var t = plano(dato(x));
  if (/resuel|atendid|listo|reparad|arreglad/.test(t)) return "Resuelto";
  if (/proceso|revisi|trabaj|program|asignad/.test(t)) return "En proceso";
  if (/no procede|improcedente|duplicad|rechaz/.test(t)) return "No procede";
  if (/recibid|nuevo|pendiente/.test(t)) return "Recibido";
  return "";
}
function ubicacionDe(p) {
  var lat = p.lat, lng = p.lng;
  if ((!lat || !lng) && p.ubicacion) {
    var m = String(p.ubicacion).match(/(-?\d{1,2}\.\d+)[^\d-]+(-?\d{1,3}\.\d+)/);
    if (m) { lat = m[1]; lng = m[2]; }
  }
  if (!lng && p.lon) lng = p.lon;
  lat = Number(lat); lng = Number(lng);
  var ok = isFinite(lat) && isFinite(lng) && !(lat === 0 && lng === 0) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180;
  return ok ? { lat: lat, lng: lng } : { lat: "", lng: "" };
}
// Todas las ligas de evidencia que vengan (foto, video, nota de voz), sin repetir
function evidenciaDe(p) {
  var out = [];
  ["foto", "video", "audio", "archivo", "evidencia"].forEach(function (k) {
    String(p[k] == null ? "" : p[k]).split(/[\s,]+/).forEach(function (u) { if (esLiga(u) && out.indexOf(u) < 0) out.push(u); });
  });
  return out;
}
// Identificador público de quien reporta: sirve para contar personas distintas, no para saber quién es
function quien(uid) {
  if (!uid) return "";
  var b = Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_256, SAL + "|" + uid), s = "";
  for (var i = 0; i < 5; i++) s += ("0" + ((b[i] + 256) % 256).toString(16)).slice(-2);
  return s;
}
function ligaReporte(folio) {
  return /^https?:\/\//.test(APP_URL) ? APP_URL.replace(/\/+$/, "") + "/?folio=" + folio : "";
}

function conteos(h, uid) {
  var n = h.getLastRow() - 1, mios = 0, miosHoy = 0, d = hoy();
  if (n < 1) return { total: 0, mios: 0, miosHoy: 0 };
  var v = h.getRange(2, 1, n, ENC.length).getValues(), cu = ENC.indexOf("UID"), cf = ENC.indexOf("FECHA_HORA");
  for (var i = 0; i < v.length; i++) {
    if (String(v[i][cu]) === String(uid)) { mios++; if (fecha(v[i][cf]).slice(0, 10) === d) miosHoy++; }
  }
  return { total: n, mios: mios, miosHoy: miosHoy };
}

function accionRegistrar(p) {
  var uid = dato(p.uid) || dato(p.wa);
  var cat = categoriaDe(p.categoria), des = dato(p.descripcion).slice(0, 500);
  if (!dato(p.categoria) && !des) return { status: "error", texto: "Falta decir qué se reporta. Escribe *" + PALABRA + "* para empezar de nuevo." };
  var ub = ubicacionDe(p), ev = evidenciaDe(p);
  var candado = LockService.getScriptLock();
  candado.waitLock(20000);
  try {
    var h = hoja(), folio = h.getLastRow();          // con encabezado, la fila nueva es el folio
    h.appendRow([folio, ahora(), cat, des, ub.lat !== "" ? ub.lat + "," + ub.lng : "", ub.lat, ub.lng, ev.join(" "),
                 "Recibido", "", "", "", "", AUTOPUBLICAR ? "sí" : "no", quien(uid), dato(p.nombre),
                 dato(p.wa).replace(/[^\d+]/g, ""), uid, new Date().getTime()]);
    var c = conteos(h, uid);
  } finally { candado.releaseLock(); }
  var liga = ub.lat !== "" ? ligaReporte(folio) : "";
  var texto = "Reporte " + folio + " recibido: " + cat + "." +
              (ub.lat === "" ? "\nOjo: sin ubicación no aparece en el mapa." : "") +
              (liga ? "\nMíralo aquí: " + liga : "") + "\nPara otro reporte escribe *" + PALABRA + "*.";
  return { status: "ok", texto: texto, folio: folio, mios: c.mios, mios_hoy: c.miosHoy, total: c.total };
}

function accionLeer() {
  var h = hoja(), n = h.getLastRow() - 1, filas = [];
  if (n > 0) {
    var v = h.getRange(2, 1, n, ENC.length).getValues(), cp = ENC.indexOf("PUBLICO"), cc = ENC.indexOf("CATEGORIA");
    for (var i = 0; i < v.length; i++) {
      if (/^\s*no\s*$/i.test(String(v[i][cp])) || !String(v[i][cc] || "").trim()) continue;
      var o = {};
      PUBLICAS.forEach(function (k) { var x = v[i][ENC.indexOf(k)]; o[k] = /^FECHA/.test(k) ? fecha(x) : String(x == null ? "" : x); });
      filas.push(o);
    }
  }
  return { ok: true, version: VERSION, total: filas.length, leido: ahora(), categorias: Object.keys(CATEGORIAS).map(function (k) { return CATEGORIAS[k]; }),
           estados: ESTADOS, palabra: PALABRA, filas: filas };
}

// Cambia el estado de un folio y sella la fecha que toque
function ponEstado(h, fila, estado) {
  h.getRange(fila, col("ESTADO")).setValue(estado);
  var proc = h.getRange(fila, col("FECHA_PROCESO")), aten = h.getRange(fila, col("FECHA_ATENCION"));
  if (estado === "En proceso") { if (!String(proc.getValue())) proc.setValue(ahora()); aten.setValue(""); }
  else if (estado === "Resuelto" || estado === "No procede") { if (!String(proc.getValue())) proc.setValue(ahora()); aten.setValue(ahora()); }
  else { proc.setValue(""); aten.setValue(""); }
}
function accionAtender(p) {
  if (!LLAVE_GOB || String(p.llave_gob || "") !== LLAVE_GOB) return { status: "error", texto: "Sin permiso." };
  var h = hoja(), folio = Number(String(p.folio || p.id || "").replace(/\D/g, "")), fila = folio + 1, est = estadoDe(p.estado);
  if (!(folio > 0) || fila > h.getLastRow()) return { status: "error", texto: "No existe ese folio." };
  if (!est && !dato(p.respuesta) && !evidenciaDe(p).length) return { status: "error", texto: "Falta el estado: Recibido, En proceso, Resuelto o No procede." };
  var candado = LockService.getScriptLock();
  candado.waitLock(20000);
  try {
    if (est) ponEstado(h, fila, est);
    if (dato(p.respuesta)) h.getRange(fila, col("RESPUESTA")).setValue(dato(p.respuesta).slice(0, 500));
    var ev = evidenciaDe(p);
    if (ev.length) h.getRange(fila, col("EVIDENCIA_ATENCION")).setValue(ev.join(" "));
  } finally { candado.releaseLock(); }
  return { status: "ok", texto: "Folio " + folio + (est ? ": " + est : " actualizado") + ".", folio: folio, estado: est };
}

// Al cambiar el ESTADO a mano en la hoja se sellan las fechas (no pide permisos: es un activador simple)
function onEdit(e) {
  try {
    var r = e && e.range;
    if (!r || r.getSheet().getName() !== HOJA || r.getRow() < 2 || r.getColumn() !== col("ESTADO") || r.getNumRows() !== 1) return;
    var est = estadoDe(r.getValue());
    if (est) ponEstado(r.getSheet(), r.getRow(), est);
  } catch (err) { /* nunca estorba a quien edita */ }
}

// ---- conversación paso a paso (el bot manda cada respuesta y recibe la siguiente pregunta) ----------------------
var PREGUNTAS = [
  { k: "categoria", t: "¿Qué quieres reportar? Responde con el número:\n1 Bache\n2 Luminaria apagada\n3 Fuga de agua\n4 Basura\n5 Semáforo o señal\n6 Otro" },
  { k: "descripcion", t: "Cuéntalo en una línea: qué pasa y alguna referencia del lugar (o escribe 0 para saltar)." }
];
function sesion(uid) { var c = CacheService.getScriptCache().get("s_" + uid); return c ? JSON.parse(c) : null; }
function guardaSesion(uid, st) { CacheService.getScriptCache().put("s_" + uid, JSON.stringify(st), 21600); }
function resp(status, estado, texto, id) { return { status: status, estado: estado, texto: texto, id: id || "", llevas: "", equipo: "" }; }

function accionStart(p) {
  var uid = dato(p.uid) || dato(p.wa);
  if (!uid) return resp("cancel", "cancel", "No pude identificar tu chat. Escribe *" + PALABRA + "* de nuevo.");
  var c = conteos(hoja(), uid);
  if (c.miosHoy >= LIMITE_DIA) {
    return resp("cancel", "cancel", "Hoy ya mandaste " + c.miosHoy + " reportes: es el máximo por día. Mañana puedes seguir. Gracias por ayudar.");
  }
  guardaSesion(uid, { i: 0, r: {}, nombre: dato(p.nombre), wa: dato(p.wa) });
  return resp("pregunta", "pregunta", "Reporte ciudadano. Tu nombre y tu número no se publican. Para salir escribe *cancelar*.\n\n" + PREGUNTAS[0].t);
}
function accionAnswer(p) {
  var uid = dato(p.uid) || dato(p.wa), st = sesion(uid), txt = String(p.texto == null ? "" : p.texto).replace(/\s+/g, " ").trim();
  if (!st) return accionStart(p);
  if (/^(cancelar|cancela|salir)$/i.test(txt)) {
    CacheService.getScriptCache().remove("s_" + uid);
    return resp("cancel", "cancel", "Reporte cancelado. Para empezar otro escribe *" + PALABRA + "*.");
  }
  var q = PREGUNTAS[st.i];
  if (q.k === "categoria" && !/^[1-6]$/.test(txt) && txt.length < 4) return resp("pregunta", "pregunta", "Responde con un número del 1 al 6.\n\n" + q.t);
  if (q.k === "categoria" && !/^[1-6]$/.test(txt)) st.r.descripcion = txt;      // lo escribió con sus palabras: se guarda como descripción
  if (q.k === "descripcion") { if (dato(txt)) st.r.descripcion = txt; }
  else st.r[q.k] = txt;
  st.i++;
  // «Otro» sin explicación no le sirve a nadie: la descripción deja de ser opcional
  if (q.k === "descripcion" && categoriaDe(st.r.categoria) === CATEGORIAS["6"] && !dato(st.r.descripcion)) {
    st.i--; guardaSesion(uid, st);
    return resp("pregunta", "pregunta", "Como elegiste «Otro», cuéntanos en una línea qué quieres reportar.");
  }
  if (st.i < PREGUNTAS.length && !(q.k === "categoria" && st.r.descripcion)) { guardaSesion(uid, st); return resp("pregunta", "pregunta", PREGUNTAS[st.i].t); }
  var reg = accionRegistrar({ uid: uid, nombre: st.nombre, wa: st.wa, categoria: st.r.categoria, descripcion: st.r.descripcion });
  CacheService.getScriptCache().remove("s_" + uid);
  if (reg.status !== "ok") return resp("cancel", "cancel", reg.texto);
  return resp("fin", "completa", "Anotado, folio " + reg.folio + ": " + categoriaDe(st.r.categoria) + ". Falta ubicarlo en el mapa.", reg.folio);
}
function accionAdjuntos(p) {
  var uid = dato(p.uid) || dato(p.wa), h = hoja(), folio = Number(String(p.id || p.folio || "").replace(/\D/g, "")), fila = folio + 1;
  var ub = ubicacionDe(p), ev = evidenciaDe(p), partes = [], mio = false;
  if (folio > 0 && fila <= h.getLastRow() && String(h.getRange(fila, col("UID")).getValue()) === String(uid)) {
    mio = true;
    if (ub.lat !== "") h.getRange(fila, col("UBICACION"), 1, 3).setValues([[ub.lat + "," + ub.lng, ub.lat, ub.lng]]);
    if (ev.length) {
      var previa = String(h.getRange(fila, col("EVIDENCIA")).getValue() || "").split(/\s+/).filter(esLiga);
      ev.forEach(function (u) { if (previa.indexOf(u) < 0) previa.push(u); });
      h.getRange(fila, col("EVIDENCIA")).setValue(previa.join(" "));
    }
  }
  if (!mio) return resp("ok", "ok", "No encontré ese reporte. Escribe *" + PALABRA + "* para empezar de nuevo.", folio);
  partes.push(ub.lat !== "" ? "con ubicación" : "sin ubicación");
  partes.push(ev.length ? (ev.length === 1 ? "con 1 archivo" : "con " + ev.length + " archivos") : "sin foto");
  var c = conteos(h, uid), liga = ub.lat !== "" ? ligaReporte(folio) : "";
  var texto = "Listo, folio " + folio + " (" + partes.join(", ") + ")." +
              (ub.lat === "" ? "\nSin ubicación no aparece en el mapa: escribe *" + PALABRA + "* y vuelve a intentarlo." : "") +
              (liga ? "\nYa está en el mapa: " + liga : "") +
              "\nLlevas " + c.mios + (c.mios === 1 ? " reporte" : " reportes") + ". Gracias por ayudar a tu ciudad.";
  return resp("ok", "ok", texto, folio);
}

function despachar(p) {
  if (String(p.llave || "") !== LLAVE) return { ok: false, status: "error", estado: "error", texto: "Sin permiso.", id: "" };
  var a = String(p.accion || p.action || "").toLowerCase();
  if (a === "start") return accionStart(p);
  if (a === "answer") return accionAnswer(p);
  if (a === "adjuntos") return accionAdjuntos(p);
  if (a === "registrar") return accionRegistrar(p);
  if (a === "atender") return accionAtender(p);
  if (a === "leer") return accionLeer();
  if (a === "ping") return { ok: true, status: "ok", version: VERSION, hora: ahora() };
  return { ok: false, status: "error", estado: "error", texto: "Acción desconocida.", id: "" };
}
function doPost(e) {
  try { return json(despachar(params(e))); }
  catch (err) { return json({ ok: false, status: "error", estado: "error", id: "", texto: "No se pudo guardar. Escribe *" + PALABRA + "* para intentar de nuevo." }); }
}
function doGet(e) { return doPost(e); }

// Para correr una vez desde el editor: deja la hoja con encabezados y listas, y pide el permiso.
function preparar() { hoja(); }
