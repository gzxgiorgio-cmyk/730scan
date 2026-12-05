// Carica il calcolo del 730 direttamente dalla web app (../../index.html), per i confronti di parità.
const fs = require('fs');
const path = require('path');
const html = fs.readFileSync(path.join(__dirname, '..', '..', 'index.html'), 'utf8');
const a = html.indexOf('const DOC_TYPES');
const b = html.indexOf('!function(){"use strict"', a);
const src = html.slice(a, b);
const names = ['simulate730', 'irpef', 'detrazioniBase', 'detrazioneReddito', 'detrazioneConiuge', 'detrazioneFiglio',
  'detrazioneAscendente', 'trattamentoIntegrativo', 'addRegPiemonte', 'riordinoMax', 'yearRules', 'yearNotes',
  'familyFromPeople', 'figlioMonths', 'personBirth', 'cfBirth', 'parseCU', 'cuNum', 'SIM_RULES', 'FRANCHIGIA'];
module.exports = new Function(src + '\nreturn {' + names.join(',') + '};')();
