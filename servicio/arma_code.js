// Arma el Code.gs que se pega en el editor de Apps Script: toma Code.gs (sin llaves) y le pone las de la instalación.
//   node servicio/arma_code.js [liga pública de la app]
// Lee interno/hoja/llaves.env (se arma copiando servicio/llaves.ejemplo.env) y escribe interno/hoja/Code.listo.gs.
// Ese archivo lleva las llaves: no se publica, no se sube a un repositorio y no se pega en un chat.
const fs = require('fs'), path = require('path');
const dir = __dirname, priv = path.join(__dirname, '..', 'interno', 'hoja');
if (!fs.existsSync(path.join(priv, 'llaves.env'))) { console.error('Falta interno/hoja/llaves.env: copia servicio/llaves.ejemplo.env y cambia los tres valores.'); process.exit(1); }
const env = {};
fs.readFileSync(path.join(priv, 'llaves.env'), 'utf8').split(/\r?\n/).forEach(l => { const m = l.match(/^([A-Z_]+)=(.*)$/); if (m) env[m[1]] = m[2].trim(); });
['TA_LLAVE', 'TA_LLAVE_GOB', 'TA_SAL'].forEach(k => {
  if (!env[k]) { console.error('Falta ' + k + ' en llaves.env'); process.exit(1); }
  if (env[k].length < 16 || /cambia/i.test(env[k])) { console.error(k + ' es muy corta o sigue con el valor del ejemplo: pon una cadena larga y al azar.'); process.exit(1); }
});
const app = process.argv[2] || env.TA_APP_URL || '';
let src = fs.readFileSync(path.join(dir, 'Code.gs'), 'utf8');
src = src.replace('__LLAVE__', env.TA_LLAVE).replace('__LLAVE_GOB__', env.TA_LLAVE_GOB).replace('__SAL__', env.TA_SAL).replace('__APP_URL__', app);
if (/__[A-Z_]+__/.test(src)) { console.error('Quedaron marcadores sin llenar'); process.exit(1); }
if (/[\x00-\x08\x0b\x0c\x0e-\x1f]/.test(src)) { console.error('El archivo trae caracteres de control'); process.exit(1); }
fs.writeFileSync(path.join(priv, 'Code.listo.gs'), src);
console.log('interno/hoja/Code.listo.gs listo · ' + src.split('\n').length + ' líneas · liga de la app: ' + (app || '(todavía sin liga)'));
