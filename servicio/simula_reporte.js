// Manda reportes al servicio igual que lo hace el bot de WhatsApp (start → answer → adjuntos), o cambia un estado.
// Sirve para ensayar el tiempo real de la app sin un teléfono.
//
//   node servicio/simula_reporte.js                      un reporte al azar al servicio local
//   node servicio/simula_reporte.js --n 8 --cada 4       ocho reportes, uno cada 4 segundos
//   node servicio/simula_reporte.js --ciudad santiago    (cdmx, guadalajara, santiago, bogota, madrid)
//   node servicio/simula_reporte.js --atender 3 --estado "Resuelto" --respuesta "Se tapó el bache."
//   node servicio/simula_reporte.js --real ...           contra tu servicio de Google (lee interno/hoja/URL_WEBAPP.txt y llaves.env)
//   otras: --cat 1..6  --desc "texto"  --lat  --lng  --foto <liga>  --uid <quien>  --todo (imprime la respuesta completa)
//
// Nunca imprime las llaves.
const fs = require('fs'), path = require('path');
const arg = k => { const i = process.argv.indexOf('--' + k); return i < 0 ? null : (process.argv[i + 1] && !process.argv[i + 1].startsWith('--') ? process.argv[i + 1] : '1'); };
const real = arg('real');
let URL_ = 'http://127.0.0.1:' + (arg('puerto') || 8791) + '/exec', LLAVE = 'llave-de-prueba', LLAVE_GOB = 'llave-gob-de-prueba';
if (real) {
  const env = {}, priv = path.join(__dirname, '..', 'interno', 'hoja');
  fs.readFileSync(path.join(priv, 'llaves.env'), 'utf8').split(/\r?\n/).forEach(l => { const m = l.match(/^([A-Z_]+)=(.*)$/); if (m) env[m[1]] = m[2].trim(); });
  URL_ = fs.readFileSync(path.join(priv, 'URL_WEBAPP.txt'), 'utf8').trim(); LLAVE = env.TA_LLAVE; LLAVE_GOB = env.TA_LLAVE_GOB;
}
const CIUDADES = { cdmx: [19.4326, -99.1332], guadalajara: [20.6736, -103.344], santiago: [-33.4489, -70.6693], bogota: [4.711, -74.0721], madrid: [40.4168, -3.7038] };
const TEXTOS = {
  1: ['Bache hondo frente a la escuela', 'Hoyo en el carril derecho, ya ponchó dos llantas', 'Bache en la esquina, se llena de agua'],
  2: ['La lámpara de la esquina lleva un mes apagada', 'Toda la cuadra está sin alumbrado', 'Poste con el foco fundido frente al parque'],
  3: ['Fuga de agua limpia en la banqueta', 'Sale agua de la coladera desde ayer', 'Tubería rota, se está tirando el agua'],
  4: ['Montón de basura en el camellón', 'Tiradero de escombro en el lote baldío', 'No ha pasado el camión en una semana'],
  5: ['Semáforo descompuesto en el cruce', 'Señal de alto tirada', 'El semáforo peatonal no enciende'],
  6: ['Árbol a punto de caer sobre los cables', 'Banqueta rota junto a la parada', 'Juegos del parque en mal estado']
};
const al = (a, b) => a + Math.random() * (b - a), elige = v => v[Math.floor(Math.random() * v.length)];
const post = async o => {
  const r = await fetch(URL_, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(Object.assign({ llave: LLAVE }, o)), redirect: 'follow' });
  const t = await r.text();
  try { return JSON.parse(t); } catch (e) { return { status: 'error', texto: 'Respuesta que no es JSON (' + r.status + '): ' + t.slice(0, 120) }; }
};
const espera = s => new Promise(ok => setTimeout(ok, s * 1000));

(async () => {
  if (arg('atender')) {
    const r = await post({ accion: 'atender', llave_gob: LLAVE_GOB, folio: arg('atender'), estado: arg('estado') || 'Resuelto', respuesta: arg('respuesta') || '', evidencia: arg('evidencia') || '' });
    console.log('[' + r.status + ']', r.texto); return;
  }
  const n = Number(arg('n') || 1), cada = Number(arg('cada') || 3);
  for (let i = 0; i < n; i++) {
    const ciudad = CIUDADES[arg('ciudad')] ? arg('ciudad') : elige(Object.keys(CIUDADES)), c = CIUDADES[ciudad];
    const cat = arg('cat') || String(1 + Math.floor(Math.random() * 6)), uid = arg('uid') || 'sim' + Math.floor(al(1000, 99999));
    const lat = arg('lat') || (c[0] + al(-0.03, 0.03)).toFixed(6), lng = arg('lng') || (c[1] + al(-0.03, 0.03)).toFixed(6);
    let r = await post({ action: 'start', uid, wa: '520000' + uid.replace(/\D/g, ''), nombre: 'Simulación' });
    if (r.status !== 'pregunta') { console.log('[' + r.status + ']', r.texto); continue; }
    r = await post({ action: 'answer', uid, texto: cat });
    if (r.status === 'pregunta') r = await post({ action: 'answer', uid, texto: arg('desc') || elige(TEXTOS[cat] || TEXTOS[6]) });
    if (r.status !== 'fin') { console.log('[' + r.status + ']', r.texto); continue; }
    const fin = await post({ action: 'adjuntos', uid, id: String(r.id), ubicacion: lat + ',' + lng, foto: arg('foto') || '', audio: arg('video') || '' });
    console.log('[' + fin.status + '] ' + ciudad + ' · ' + (arg('todo') ? String(fin.texto).replace(/\n+/g, ' / ') : String(fin.texto).split('\n')[0]));
    if (i < n - 1) await espera(cada);
  }
})().catch(e => { console.error('No se pudo: ' + e.message); process.exit(1); });
