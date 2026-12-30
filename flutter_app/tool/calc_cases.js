// Casi casuali (seme fisso) per confrontare il calcolo del 730 della versione Flutter con quello della web app.
// Uso: node tool/calc_cases.js > test/fixtures/calc_cases.json
const R = require('./ref_calc.js');
let seed = 730;
const rnd = () => ((seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648);
const pick = (a) => a[Math.floor(rnd() * a.length)];
const cats = Object.keys(R.SIM_RULES).concat(['ND', 'E8-99']);
const money = (max) => Math.round(rnd() * max * 100) / 100;
const cases = [];
for (let k = 0; k < 400; k++) {
  const docs = [];
  const nd = Math.floor(rnd() * 14);
  for (let j = 0; j < nd; j++) {
    docs.push({ cat: pick(cats), amount: money(pick([80, 400, 2500, 9000, 60000])), who: pick(['-', 'A', 'B', 'C']),
      age: rnd() < 0.3 ? null : Math.floor(rnd() * 40) });
  }
  const income = rnd() < 0.12 ? null : pick([0, money(9000), money(16000), money(30000), money(45000), money(90000),
    money(150000), money(260000)]);
  const rate = [];
  if (rnd() < 0.3) rate.push({ cat: 'RED0', label: 'E41-E43 · Rata recupero edilizio 50%', spesa: money(40000), pct: 0.5 });
  if (rnd() < 0.2) rate.push({ cat: 'RARR', label: 'E57 · Rata arredo 50%', spesa: money(5000), pct: 0.5 });
  const fam = { kind: pick(['dipendente', 'pensione', 'assimilato', 'nessuno']), days: pick([365, 180, 0, 300]),
    determinato: rnd() < 0.3, coniuge: rnd() < 0.4, figliW: pick([0, 0.5, 1, 1.5, 2.25]), figli21: 0, quotaFigli: 100,
    altri: pick([0, 0, 1, 2]) };
  // più righi del quadro C: lavoro e pensione insieme, ognuno con i suoi giorni
  if (k % 4 === 3) {
    const dl = pick([365, 200, 120, 0]);
    fam.parts = [{ kind: 'dipendente', days: dl, det: rnd() < 0.4 },
      { kind: pick(['pensione', 'assimilato']), days: pick([365 - dl, 165, 0]), det: false }];
  }
  const opt = { year: pick([2024, 2025, 2026, 2027]), round: rnd() < 0.5, regione: pick(['', 'piemonte']), rate,
    abitRedd: rnd() < 0.3 ? money(1200) : 0, abitPrincipale: rnd() < 0.7, famiglia: fam,
    figliTot: pick([0, 1, 2, 3]), figlioDisabile: rnd() < 0.1, addReg: pick([0, 1.23, 1.73, 3.33]),
    addCom: pick([0, 0.8, 0.5]), ritenute: rnd() < 0.5 ? money(9000) : 0, acconti: rnd() < 0.3 ? money(900) : 0,
    addTrattenute: rnd() < 0.3 ? money(700) : 0, addTrattReg: rnd() < 0.3 ? money(500) : 0,
    addTrattCom: rnd() < 0.3 ? money(200) : 0 };
  const out = JSON.parse(JSON.stringify(R.simulate730(docs, income, opt)));
  cases.push({ docs, income, opt, out });
}
// persone: nascita dal codice fiscale, mesi dei figli, famiglia
const ppl = [];
for (const cf of ['RSSMRA80A01H501U', 'BNCLCU85T50F205R', 'VRDGPP70C10L219Q', 'RSSLCA02E45F205X', 'BNCMRC99L1MF205Z']) {
  for (const y of [2024, 2025, 2026]) ppl.push({ cf, y, birth: R.cfBirth(cf, y),
    months: [false, true].map((d) => R.figlioMonths(R.cfBirth(cf, y), y, d)) });
}
const people = [{ cf: 'RSSMRA80A01H501U', name: 'Mario', rel: 'dich' }, { cf: 'BNCLCU85T50F205R', name: 'Lucia', rel: 'con' },
  { cf: 'RSSLCA02E45F205X', name: 'Luca', rel: 'fig', quota: 50 }, { cf: 'RSSANN99A41F205E', name: '', rel: 'fig', dis: true,
    birth: '1999-01-01' }, { cf: 'VRDGPP70C10L219Q', name: 'Nonno', rel: 'alt' }, { cf: 'XXXYYY00A01A000A', rel: 'nc' }];
const famOut = [2024, 2025, 2026].map((y) => JSON.parse(JSON.stringify(R.familyFromPeople(people, y))));
const base = [];
for (const inc of [5000, 8000, 12000, 15000, 15001, 20000, 25000, 27000, 28000, 32000, 35000, 38000, 45000, 60000, 85000])
  for (const kind of ['dipendente', 'pensione', 'assimilato'])
    base.push({ inc, kind, out: R.detrazioniBase(inc, { kind, days: 365, coniuge: true, figliW: 1, altri: 1 }, false),
      ti: R.trattamentoIntegrativo(inc, R.irpef(inc, 2025) * 0.6, R.detrazioniBase(inc, { kind, days: 365 }, false), { kind, days: 365 }),
      pie: [2025, 2026].map((y) => R.addRegPiemonte(inc, y)) });
process.stdout.write(JSON.stringify({ cases, ppl, people, famOut, base }));
