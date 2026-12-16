// Servicio de la hoja en esta máquina, para probar la app sin tocar Google ni WhatsApp.
// Corre la lógica real de Code.gs sobre una hoja simulada en memoria (se pierde al cerrar).
//
//   node servicio/servidor_local.js [puerto]          (por defecto 8791)
//
// La app lo lee con las variables de servicio/prueba.env:  Rscript arranca_local.R 8845 servicio/prueba.env
// Para mandar reportes como lo haría el bot:  node servicio/simula_reporte.js
const fs = require('fs'), path = require('path'), crypto = require('crypto'), http = require('http');
const PUERTO = Number(process.argv[2] || 8791);
const src = fs.readFileSync(path.join(__dirname, 'Code.gs'), 'utf8')
  .replace('__LLAVE__', 'llave-de-prueba').replace('__LLAVE_GOB__', 'llave-gob-de-prueba').replace('__SAL__', 'sal')
  .replace('__APP_URL__', process.env.TA_APP_URL || 'http://127.0.0.1:8845');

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
eval(src + ';global.doPost=doPost;global.ENC=ENC;global.onEdit=onEdit;');

http.createServer((req, res) => {
  const u = new URL(req.url, 'http://127.0.0.1');
  let cuerpo = '';
  req.on('data', c => { cuerpo += c; if (cuerpo.length > 2e6) req.destroy(); });
  req.on('end', () => {
    const parameter = {}; u.searchParams.forEach((v, k) => { parameter[k] = v; });
    let salida;
    try { salida = doPost({ parameter, postData: cuerpo ? { contents: cuerpo } : null }); }
    catch (err) { salida = JSON.stringify({ ok: false, status: 'error', texto: String(err) }); }
    res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
    res.end(salida);
    let a = parameter.accion || parameter.action || '';
    try { const b = JSON.parse(cuerpo || '{}'); a = b.accion || b.action || a; } catch (e) { /* cuerpo que no es JSON */ }
    if (a !== 'leer') console.log(new Date().toISOString().slice(11, 19), req.method, a || '(sin acción)', '· renglones:', Math.max(0, filas.length - 1));
  });
}).listen(PUERTO, '127.0.0.1', () => console.log('Servicio local de Tierra Abierta en http://127.0.0.1:' + PUERTO + '/exec  (llave: llave-de-prueba)'));
