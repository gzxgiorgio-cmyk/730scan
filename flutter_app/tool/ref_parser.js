// Carica il riconoscimento dei campi direttamente dalla web app (../../index.html), per i confronti.
const fs = require('fs');
const path = require('path');
const html = fs.readFileSync(path.join(__dirname, '..', '..', 'index.html'), 'utf8');
const src = html.slice(html.indexOf('const DOC_TYPES'), html.indexOf('function fieldScore'));
const names = ['parseDocument', 'parsePos', 'cfValid', 'CF_RE', 'DATE_RE', 'DATE_TXT_RE', 'DATE_POS_STRONG', 'DATE_NEG', 'AMT_RE',
  'AMT_EXCLUDE', 'BOLLO_CTX', 'INV_NEG', 'MED_WORDS', 'VET_STRONG', 'VET_SPECIES', 'VET_TERMS', 'SUP_SKIP', 'SUP_HINT',
  'CUSTOMER_START', 'ADDR_LINE', 'NAME_SHORT_OK', 'SUM_KEY', 'SUM_NOISE', 'SUM_START', 'SUM_END', 'LBL_I', 'LBL_C',
  'POS_SIGNAL', 'AMT_RULES', 'INV_KEYS', 'CAT_RULES', 'TYPE_RULES', 'MESI', 'CAT_META', 'CF_ODD'];
module.exports = new Function(src + '\nreturn {' + names.join(',') + '};')();
