// Prueba la lógica de Code.gs sin tocar la hoja: la simula en memoria.     node servicio/prueba_local.js
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const src = fs.readFileSync(path.join(__dirname, 'Code.gs'), 'utf8')
  .replace('__LLAVE__', 'llave-de-prueba').replace('__LLAVE_GOB__', 'llave-gob-de-prueba').replace('__SAL__', 'sal').replace('__APP_URL__', 'https://ejemplo.app');
let filas = [];
const rng = (a, b, c, d) => ({
  setValues(v) { if (a === 1 && !filas.length) { filas[0] = v[0]; } else { for (let j = 0; j < v[0].length; j++) filas[a - 1][b - 1 + j] = v[0][j]; } return this; },
  setValue(x) { filas[a - 1][b - 1] = x; return this; }, getValue() { return filas[a - 1][b - 1]; },
  setFontWeight() { return this; }, setBackground() { return this; }, setFontColor() { return this; }, setNumberFormat() { return this; },
  setDataValidation() { return this; },
  getValues: () => filas.slice(a - 1, a - 1 + c).map(r => r.slice()),
  getSheet: () => sheet, getRow: () => a, getColumn: () => b, getNumRows: () => 1
});
const sheet = { getLastRow: () => filas.length, getMaxRows: () => 1000, getRange: (a, b, c, d) => (typeof a === 'string' ? rng(1, 1, 1, 1) : rng(a, b, c, d)),
                setFrozenRows() {}, appendRow(r) { filas.push(r.slice()); }, setName() { return sheet; }, getName: () => 'Reportes' };
global.SpreadsheetApp = {
  getActiveSpreadsheet: () => ({ getSheetByName: () => (filas.length ? sheet : null), getSheets: () => [sheet], insertSheet: () => sheet }),
  newDataValidation: () => { const o = { requireValueInList: () => o, setAllowInvalid: () => o, build: () => ({}) }; return o; }
};
global.Utilities = {
  formatDate: (d, tz, f) => { const z = new Date(d.getTime() - 6 * 3600e3).toISOString(); return f.length > 10 ? z.slice(0, 10) + ' ' + z.slice(11, 19) : z.slice(0, 10); },
  DigestAlgorithm: { SHA_256: 1 },
  computeDigest: (alg, s) => Array.from(crypto.createHash('sha256').update(s, 'utf8').digest()).map(x => (x > 127 ? x - 256 : x))
};
global.LockService = { getScriptLock: () => ({ waitLock() {}, releaseLock() {} }) };
const cache = {};
global.CacheService = { getScriptCache: () => ({ get: k => cache[k] || null, put: (k, v) => { cache[k] = v; }, remove: k => { delete cache[k]; } }) };
global.ContentService = { createTextOutput: s => ({ setMimeType: () => s }), MimeType: { JSON: 1 } };
eval(src + ';global.doPost=doPost;global.LLAVE=LLAVE;global.ENC=ENC;global.onEdit=onEdit;global.categoriaDe=categoriaDe;global.estadoDe=estadoDe;global.params=params;');

let fallas = 0, n = 0;
const ok = (cond, que) => { n++; if (!cond) { fallas++; console.log('  FALLA: ' + que); } };
const post = o => JSON.parse(doPost({ parameter: { llave: LLAVE }, postData: { contents: JSON.stringify(o) } }));
const ci = k => ENC.indexOf(k);
const show = r => console.log('[' + r.status + '/' + r.estado + '/' + r.id + ']', String(r.texto).replace(/\n/g, ' | '));

// 1. sin llave no contesta
let r = JSON.parse(doPost({ postData: { contents: JSON.stringify({ action: 'start', uid: '1' }) } })); show(r);
ok(r.status === 'error' && r.texto === 'Sin permiso.', 'sin llave debe negar');

// 2. reporte completo con número, descripción, ubicación, foto y video
r = post({ action: 'start', uid: '55', wa: '5215500000000', nombre: 'Persona De Prueba' }); show(r);
ok(r.status === 'pregunta' && /no se publican/.test(r.texto), 'start pregunta y avisa privacidad');
r = post({ action: 'answer', uid: '55', texto: 'x' }); show(r);
ok(r.status === 'pregunta' && /del 1 al 6/.test(r.texto), 'respuesta inválida repite la pregunta');
r = post({ action: 'answer', uid: '55', texto: '1' }); show(r);
ok(r.status === 'pregunta' && /una línea/.test(r.texto), 'pide descripción');
r = post({ action: 'answer', uid: '55', texto: 'Bache hondo frente a la escuela' }); show(r);
ok(r.status === 'fin' && r.estado === 'completa' && String(r.id) === '1', 'cierra y da folio 1');
r = post({ action: 'adjuntos', uid: '55', id: String(r.id), ubicacion: '20.6736,-103.344', foto: 'https://cdn/x.jpeg', audio: 'https://cdn/v.mp4' }); show(r);
ok(/con ubicación, con 2 archivos/.test(r.texto) && /https:\/\/ejemplo\.app\/\?folio=1/.test(r.texto), 'adjuntos completa y manda la liga');
ok(filas[1][ci('CATEGORIA')] === 'Bache' && filas[1][ci('LAT')] === 20.6736 && filas[1][ci('LNG')] === -103.344, 'renglón con categoría y coordenadas');
ok(filas[1][ci('EVIDENCIA')] === 'https://cdn/x.jpeg https://cdn/v.mp4', 'evidencia con foto y video');
ok(filas[1][ci('ESTADO')] === 'Recibido' && filas[1][ci('PUBLICO')] === 'sí', 'nace Recibido y público');
ok(/^[0-9a-f]{10}$/.test(filas[1][ci('QUIEN')]) && filas[1][ci('UID')] === '55', 'identificador público de 10 hex');

// 3. escrito con sus palabras: salta la pregunta de descripción
r = post({ action: 'start', uid: '77', wa: '5215511111111', nombre: 'Otra Persona' });
r = post({ action: 'answer', uid: '77', texto: 'la lámpara de mi calle lleva un mes apagada' }); show(r);
ok(r.status === 'fin' && String(r.id) === '2', 'texto libre registra directo');
ok(filas[2][ci('CATEGORIA')] === 'Luminaria apagada' && /lámpara/.test(filas[2][ci('DESCRIPCION')]), 'categoría por palabras y descripción guardada');
r = post({ action: 'adjuntos', uid: '77', id: '2', ubicacion: '{{cuf_1}}', foto: '0', audio: '{{cuf_2}}' }); show(r);
ok(/sin ubicación, sin foto/.test(r.texto) && /no aparece en el mapa/.test(r.texto), 'sin evidencia avisa');

// 4. «Otro» exige descripción; cancelar
r = post({ action: 'start', uid: '88', wa: '5215522222222' });
r = post({ action: 'answer', uid: '88', texto: '6' });
r = post({ action: 'answer', uid: '88', texto: '0' }); show(r);
ok(r.status === 'pregunta' && /Otro/.test(r.texto), '«Otro» sin descripción vuelve a preguntar');
r = post({ action: 'answer', uid: '88', texto: 'cancelar' }); show(r);
ok(r.status === 'cancel', 'cancelar sale');
ok(filas.length === 3, 'cancelar no deja renglón');

// 5. nadie completa el reporte de otra persona
r = post({ action: 'adjuntos', uid: '99', id: '1', ubicacion: '1.5,1.5', foto: 'https://cdn/z.jpg' }); show(r);
ok(/No encontré/.test(r.texto) && filas[1][ci('LAT')] === 20.6736, 'otro uid no puede tocar el folio 1');

// 6. registrar de una sola vez (otros clientes) y leer sin datos personales
r = post({ accion: 'registrar', uid: 'web-1', categoria: 'fuga', descripcion: 'Fuga en la esquina', lat: '-33.4411', lng: '-70.6507', video: 'https://cdn/a.mp4' });
ok(r.status === 'ok' && r.folio === 3, 'registrar directo');
ok(filas[3][ci('CATEGORIA')] === 'Fuga de agua' && filas[3][ci('LAT')] === -33.4411, 'registrar: categoría y sur/oeste negativos');
const l = JSON.parse(doPost({ parameter: { accion: 'leer', llave: LLAVE } }));
console.log('leer', l.ok, l.total, Object.keys(l.filas[0]).join(','));
ok(l.ok && l.total === 3, 'leer devuelve los 3');
ok(!JSON.stringify(l).includes('5215500000000') && !JSON.stringify(l).includes('Persona De Prueba') && !('UID' in l.filas[0]), 'leer no trae teléfono, nombre ni uid');
ok(l.filas[0].QUIEN.length === 10 && l.filas[0].TS.length >= 13, 'leer trae identificador público y sello de tiempo');

// 7. moderación: PUBLICO = no lo saca de la lectura
filas[2][ci('PUBLICO')] = 'no';
ok(JSON.parse(doPost({ parameter: { accion: 'leer', llave: LLAVE } })).total === 2, 'PUBLICO=no oculta el renglón');
filas[2][ci('PUBLICO')] = 'sí';

// 8. la autoridad atiende: por servicio (con su llave) y a mano en la hoja
r = post({ accion: 'atender', folio: '1', estado: 'en proceso' });
ok(r.status === 'error', 'atender sin llave de autoridad se niega');
r = post({ accion: 'atender', llave_gob: 'llave-gob-de-prueba', folio: '1', estado: 'en proceso', respuesta: 'Cuadrilla asignada' });
ok(r.status === 'ok' && filas[1][ci('ESTADO')] === 'En proceso' && filas[1][ci('FECHA_PROCESO')] && !filas[1][ci('FECHA_ATENCION')], 'En proceso sella su fecha');
r = post({ accion: 'atender', llave_gob: 'llave-gob-de-prueba', folio: '1', estado: 'resuelto', evidencia: 'https://cdn/despues.jpg' });
ok(filas[1][ci('ESTADO')] === 'Resuelto' && filas[1][ci('FECHA_ATENCION')] && filas[1][ci('EVIDENCIA_ATENCION')] === 'https://cdn/despues.jpg', 'Resuelto sella fecha y guarda la foto de después');
filas[3][ci('ESTADO')] = 'Resuelto';
onEdit({ range: rng(4, ci('ESTADO') + 1, 1, 1) });
ok(filas[3][ci('FECHA_ATENCION')] && filas[3][ci('FECHA_PROCESO')], 'editar ESTADO a mano sella las fechas');
r = post({ accion: 'atender', llave_gob: 'llave-gob-de-prueba', folio: '999', estado: 'resuelto' });
ok(r.status === 'error', 'folio inexistente');

// 9. ManyChat manda JSON roto (comillas y saltos sin escapar): se rescata
const roto = '{"action":"answer","llave":"llave-de-prueba","uid":"55","texto":"dijo "cuidado"\ny se fue"}';
const p = params({ postData: { contents: roto } });
ok(p.action === 'answer' && /cuidado/.test(p.texto) && p.uid === '55', 'rescata JSON sin escapar');

// 10. tope diario y utilidades
for (let i = 0; i < 30; i++) post({ accion: 'registrar', uid: 'tope', categoria: '4', lat: '19.4', lng: '-99.1' });
r = post({ action: 'start', uid: 'tope' }); show(r);
ok(r.status === 'cancel' && /máximo/.test(r.texto), 'tope de 30 al día');
ok(categoriaDe('5') === 'Semáforo o señal' && categoriaDe('no sirve el semaforo') === 'Semáforo o señal' && categoriaDe('algo raro') === 'Otro', 'categorías');
ok(estadoDe('RESUELTO') === 'Resuelto' && estadoDe('en revisión') === 'En proceso' && estadoDe('zzz') === '', 'estados');
r = JSON.parse(doPost({ parameter: { accion: 'ping', llave: LLAVE } }));
ok(r.ok && r.version >= 1, 'ping');

console.log('\n' + (n - fallas) + ' de ' + n + ' pruebas pasan' + (fallas ? ' · ' + fallas + ' FALLAS' : ''));
process.exit(fallas ? 1 : 0);
