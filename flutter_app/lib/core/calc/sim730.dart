// Simulazione del 730: traduzione fedele delle funzioni della web app (simulate730, irpef, detrazioni,
// addizionali, CU). La parità con la web app è controllata da test/calc_parity_test.dart.
// ignore_for_file: constant_identifier_names
import 'dart:math' as math;

import '../parse/js_compat.dart';

double _jsMathRound(double x) => jsRound(x);

const FRANCHIGIA = 129.11;

class SimRule {
  final double rate;
  final double? rateMain;
  final bool franchigia, per, tenth, ded;
  final double? cap, maxIncome;
  final String? group;
  final int? ageMin, ageMax;
  final String note;
  const SimRule({
    this.rate = 0,
    this.rateMain,
    this.franchigia = false,
    this.per = false,
    this.tenth = false,
    this.ded = false,
    this.cap,
    this.maxIncome,
    this.group,
    this.ageMin,
    this.ageMax,
    required this.note,
  });
}

/// Regole di calcolo per rigo, nello stesso ordine della web app (l'ordine conta per i tetti comuni).
const SIM_RULES = <String, SimRule>{
  'E1': SimRule(rate: 0.19, franchigia: true, note: 'detrazione 19% oltre la franchigia di 129,11 EUR'),
  'E7': SimRule(rate: 0.19, cap: 4e3, note: 'interessi fino a 4.000 EUR'),
  'E8-12': SimRule(rate: 0.19, cap: 1e3, per: true, note: 'fino a 1.000 EUR per studente'),
  'E8-13': SimRule(rate: 0.19, note: 'nessun limite considerato (per le private ci sono tetti per area geografica)'),
  'E8-14': SimRule(rate: 0.19, cap: 1550, note: 'fino a 1.550 EUR per evento'),
  'E8-15': SimRule(rate: 0.19, cap: 2100, maxIncome: 4e4, note: 'fino a 2.100 EUR, solo con reddito fino a 40.000 EUR'),
  'E8-16': SimRule(rate: 0.19, cap: 210, per: true, ageMin: 5, ageMax: 18, note: 'fino a 210 EUR per ragazzo'),
  'E8-17': SimRule(rate: 0.19, cap: 1e3, note: 'fino a 1.000 EUR'),
  'E8-18': SimRule(rate: 0.19, cap: 2633, note: 'fino a 2.633 EUR'),
  'E8-29':
      SimRule(rate: 0.19, cap: 550, franchigia: true, note: 'spesa fino a 550 EUR, oltre la franchigia di 129,11 EUR'),
  'E8-33': SimRule(rate: 0.19, cap: 632, per: true, note: 'fino a 632 EUR per figlio'),
  'E8-36': SimRule(rate: 0.19, cap: 530, group: 'ass', note: 'fino a 530 EUR (tetto unico con cod. 51)'),
  'E8-51': SimRule(rate: 0.19, cap: 530, group: 'ass', note: 'fino a 530 EUR (tetto unico con cod. 36)'),
  'E8-40': SimRule(rate: 0.19, cap: 250, note: 'fino a 250 EUR'),
  'E8-44': SimRule(rate: 0.19, note: 'nessun limite considerato'),
  'E8-45': SimRule(
      rate: 0.19,
      cap: 1e3,
      per: true,
      ageMin: 5,
      ageMax: 18,
      maxIncome: 36e3,
      note: 'fino a 1.000 EUR per ragazzo, con reddito fino a 36.000 EUR'),
  'E8-61': SimRule(rate: 0.26, note: 'detrazione 26%'),
  'E8-62': SimRule(rate: 0.26, cap: 3e4, note: 'detrazione 26% fino a 30.000 EUR'),
  'E8-71': SimRule(rate: 0.3, cap: 3e4, note: 'detrazione 30% fino a 30.000 EUR'),
  'E8-76': SimRule(rate: 0.35, cap: 3e4, note: 'detrazione 35% fino a 30.000 EUR'),
  'E57': SimRule(rate: 0.5, cap: 5e3, tenth: true, note: '50% su un massimo di 5.000 EUR, in 10 rate'),
  'E41': SimRule(
      rate: 0.36,
      rateMain: 0.5,
      cap: 96e3,
      tenth: true,
      note: '36% (50% su abitazione principale) fino a 96.000 EUR, in 10 anni'),
  'E21': SimRule(ded: true, note: 'deduzione dal reddito'),
  'E22': SimRule(ded: true, note: 'deduzione dal reddito'),
  'E23': SimRule(ded: true, cap: 1549.37, note: 'fino a 1.549,37 EUR'),
  'E24': SimRule(ded: true, cap: 1032.91, note: 'fino a 1.032,91 EUR'),
  'E25': SimRule(ded: true, note: 'deduzione dal reddito'),
  'E26-6': SimRule(ded: true, cap: 3615.2, group: 'ssn', note: 'fino a 3.615,20 EUR (tetto comune con cod. 13)'),
  'E26-7': SimRule(ded: true, note: 'deduzione dal reddito'),
  'E26-13': SimRule(ded: true, cap: 3615.2, group: 'ssn', note: 'fino a 3.615,20 EUR (tetto comune con cod. 6)'),
  'E26-21': SimRule(ded: true, note: 'deduzione dal reddito'),
  'E27': SimRule(ded: true, cap: 5164.57, group: 'prev', note: 'fino a 5.164,57 EUR (tetto unico E27-E30)'),
  'E28': SimRule(ded: true, cap: 5164.57, group: 'prev', note: 'tetto unico con E27'),
  'E30': SimRule(ded: true, cap: 5164.57, group: 'prev', note: 'tetto unico con E27'),
  'E36': SimRule(ded: true, note: 'fino al 10% del reddito (non applicato)'),
};

class YearRules {
  final int year;
  final double aliq2;
  final double e41Main, e41Other;
  final double arredoCap;
  final bool clawback440;

  /// Tetto unico della previdenza complementare (E27, E28, E30): 5.300 euro dal 2026 (L. 199/2025, c. 201).
  final double prevCap;
  const YearRules(this.year, this.aliq2, this.e41Main, this.e41Other, this.arredoCap, this.clawback440,
      [this.prevCap = 5164.57]);
}

String _euroCap(double v) => v == 5300 ? '5.300' : '5.164,57';

YearRules yearRules(int? y) {
  final e = (y == null || y == 0) ? 2025 : y;
  return YearRules(e, e >= 2026 ? 0.33 : 0.35, e >= 2027 ? 0.36 : 0.5, e >= 2027 ? 0.3 : 0.36, 5e3, e >= 2026,
      e >= 2026 ? 5300 : 5164.57);
}

List<String> yearNotes(int y) {
  final t = yearRules(y);
  String a(double e) => '${jsRound(100 * e).toInt()}%';
  final i = [
    'IRPEF: 23% fino a 28.000, ${a(t.aliq2)} da 28.000 a 50.000, 43% oltre.',
    "Ristrutturazioni (spese dell'anno): ${a(t.e41Main)} sull'abitazione principale, ${a(t.e41Other)} sulle altre, "
        'tetto 96.000 euro, in 10 rate.',
    'Previdenza complementare (E27, E28, E30): deducibile fino a ${_euroCap(t.prevCap)} euro in tutto.',
    "Bonus mobili (spese dell'anno): 50% su un massimo di 5.000 euro, in 10 rate, solo con lavori di "
        "ristrutturazione iniziati dall'anno prima.",
  ];
  if (t.clawback440) {
    i.add('Oltre 200.000 euro di reddito la detrazione sugli oneri al 19% (sanitarie escluse) si riduce di 440 euro.');
  }
  if (y == 2026) {
    i.add('Novità 2026 rispetto al 2025: seconda aliquota IRPEF dal 35% al 33%; abbattimento di 440 euro oltre '
        '200.000; previdenza complementare deducibile fino a 5.300 euro (prima 5.164,57); detrazioni da lavoro e ulteriore detrazione 20.000-40.000 confermate. Regole ricavate da fonti di '
        'stampa sulla legge di bilancio 2026: confrontale con le istruzioni del 730/2027 appena escono.');
  }
  if (y == 2025) i.add('Regole del 730/2026 (redditi 2025), verificate sulle istruzioni ufficiali e sul tuo 730.');
  return i;
}

double irpef(double e, int? year) {
  final a = yearRules(year).aliq2;
  e = math.max(0, e);
  var i = 0.0;
  i += 0.23 * math.min(e, 28e3);
  if (e > 28e3) i += (math.min(e, 5e4) - 28e3) * a;
  if (e > 5e4) i += 0.43 * (e - 5e4);
  return round2(i);
}

double r4(double e) => (1e4 * e).floorToDouble() / 1e4;

double detrazioneReddito(String? kind, double t, int? days, bool determinato) {
  if (kind == null || kind.isEmpty || kind == 'nessuno') return 0;
  final o = math.min(1, math.max(0, (days == null || days == 0 ? 365 : days) / 365));
  var n = 0.0;
  if (kind == 'dipendente') {
    if (t <= 15e3) {
      n = 1955;
    } else if (t <= 28e3) {
      n = 1910 + 1190 * r4((28e3 - t) / 13e3);
    } else if (t <= 5e4) {
      n = 1910 * r4((5e4 - t) / 22e3);
    }
    n *= o;
    if (t <= 15e3) n = math.max(n, determinato ? 1380 : 690);
    if (t > 25e3 && t <= 35e3) n += 65;
  } else if (kind == 'pensione') {
    if (t <= 8500) {
      n = 1955;
    } else if (t <= 28e3) {
      n = 700 + 1255 * r4((28e3 - t) / 19500);
    } else if (t <= 5e4) {
      n = 700 * r4((5e4 - t) / 22e3);
    }
    n *= o;
    if (t <= 8500) n = math.max(n, 713);
    if (t > 25e3 && t <= 29e3) n += 50;
  } else if (kind == 'assimilato') {
    if (t <= 5500) {
      n = 1265;
    } else if (t <= 28e3) {
      n = 500 + 765 * r4((28e3 - t) / 22500);
    } else if (t <= 5e4) {
      n = 500 * r4((5e4 - t) / 22e3);
    }
    n *= o;
    if (t > 11e3 && t <= 17e3) n += 50;
  }
  return round2(math.max(0, n));
}

double detrazioneConiuge(double e) {
  if (e <= 15e3) return round2(800 - 110 * r4(e / 15e3));
  if (e <= 29e3) return 690;
  if (e <= 29200) return 700;
  if (e <= 34700) return 710;
  if (e <= 35e3) return 720;
  if (e <= 35100) return 710;
  if (e <= 35200) return 700;
  if (e <= 4e4) return 690;
  if (e <= 8e4) return round2(690 * r4((8e4 - e) / 4e4));
  return 0;
}

double detrazioneAscendente(double e) => e >= 8e4 ? 0 : round2(750 * r4((8e4 - e) / 8e4));
double detrazioneFiglio(double e) => e >= 8e4 ? 0 : round2(950 * r4((8e4 - e) / 8e4));

/// Una parte dei redditi del quadro C con la sua detrazione: lavoro dipendente (giorni del rigo C5 col. 1),
/// pensione (giorni del rigo C5 col. 2) o redditi assimilati. Le detrazioni si sommano, ognuna sui suoi giorni.
class LavPart {
  final String kind; // dipendente, pensione, assimilato
  final int? days;
  final bool det; // lavoro a tempo determinato (detrazione minima 1.380 invece di 690)
  const LavPart(this.kind, {this.days, this.det = false});
}

/// Situazione familiare e lavorativa per le detrazioni di base.
class Famiglia {
  final String? kind; // dipendente, pensione, assimilato, nessuno
  final int? days;
  final bool determinato;
  final bool coniuge;
  final double? figliW; // figli × mesi/12 × quota
  final double figli21, quotaFigli;
  final double altri;

  /// Più righi del quadro C (lavoro e pensione insieme): se vuoto vale [kind] con [days] e [determinato].
  final List<LavPart> parts;
  const Famiglia({
    this.parts = const [],
    this.kind,
    this.days,
    this.determinato = false,
    this.coniuge = false,
    this.figliW,
    this.figli21 = 0,
    this.quotaFigli = 100,
    this.altri = 0,
  });

  List<LavPart> get lav => parts.isNotEmpty
      ? parts
      : [if (kind != null && kind!.isNotEmpty && kind != 'nessuno') LavPart(kind!, days: days, det: determinato)];
}

class DetrazioniBase {
  final double lavoro, coniuge, figli, altri, ulteriore, totale;
  const DetrazioniBase(this.lavoro, this.coniuge, this.figli, this.altri, this.ulteriore, this.totale);
  Map<String, Object?> toJson() =>
      {'lavoro': lavoro, 'coniuge': coniuge, 'figli': figli, 'altri': altri, 'ulteriore': ulteriore, 'totale': totale};
}

DetrazioniBase detrazioniBase(double e, Famiglia? fam, bool round) {
  final t = fam ?? const Famiglia();
  double i(double x) => round ? _jsMathRound(x) : round2(x);
  final o = round2(t.lav.fold(0.0, (a, x) => a + detrazioneReddito(x.kind, e, x.days, x.det)));
  final n = t.coniuge ? detrazioneConiuge(e) : 0.0;
  final r = (t.figliW ?? t.figli21 * ((t.quotaFigli == 0 ? 100 : t.quotaFigli) / 100)) * detrazioneFiglio(e);
  final s = t.altri * detrazioneAscendente(e);
  var l = 0.0;
  if (t.lav.any((x) => x.kind == 'dipendente') && e > 2e4 && e <= 4e4) {
    l = e <= 32e3 ? 1e3 : round2(1e3 * r4((4e4 - e) / 8e3));
  }
  final c = i(o), d = i(n), u = i(r), p = i(s), m = i(l);
  return DetrazioniBase(c, d, u, p, m, round2(c + d + u + p + m));
}

const RIORDINO = [
  'E8-12', 'E8-13', 'E8-14', 'E8-16', 'E8-17', 'E8-18', 'E8-29', 'E8-40',
  'E8-44', 'E8-51', 'E8-61', 'E8-62', //
  'E8-71', 'E8-76',
];
const RIORD_120 = ['E8-12', 'E8-13', 'E8-14', 'E8-16', 'E8-17', 'E8-18', 'E8-36', 'E8-40', 'E8-44', 'E8-51'];

double? riordinoMax(double? e, int figli, bool disabile) {
  if (e == null || !(e > 75e3)) return null;
  return round2((e <= 1e5 ? 14e3 : 8e3) *
      (disabile || figli >= 3
          ? 1
          : figli == 2
              ? 0.85
              : figli == 1
                  ? 0.7
                  : 0.5));
}

double trattamentoIntegrativo(double e, double t, DetrazioniBase a, Famiglia? fam) {
  final w = (fam ?? const Famiglia()).lav.where((x) => x.kind == 'dipendente' || x.kind == 'assimilato');
  if (w.isEmpty) return 0;
  final i = w.first;
  if (e <= 15e3) {
    final d = math.min(1, (i.days == null || i.days == 0 ? 365 : i.days!) / 365);
    return t > a.lavoro - 75 * d ? 1200 : 0;
  }
  if (e <= 28e3) {
    final x = a.totale - t;
    return x > 0 ? round2(math.min(1200, x)) : 0;
  }
  return 0;
}

List<(double, double)> addRegPiemonteRates(int? y) => (y ?? 0) >= 2026
    ? const [(15e3, 0.0162), (28e3, 0.0268), (5e4, 0.0331), (double.infinity, 0.0333)]
    : const [(15e3, 0.0162), (28e3, 0.0213), (5e4, 0.0275), (double.infinity, 0.0333)];

double addRegPiemonte(double e, int? y) {
  e = math.max(0, e);
  var a = 0.0, i = 0.0;
  for (final t in addRegPiemonteRates(y)) {
    if (e > i) a += (math.min(e, t.$1) - i) * t.$2;
    i = t.$1;
  }
  return a;
}

// ---------------------------------------------------------------------------------------------
// Simulazione

/// Una spesa per la simulazione: rigo, importo netto, persona, età della persona nell'anno.
class SimDoc {
  final String cat;
  final double amount;
  final String who;
  final int? age;
  const SimDoc(this.cat, this.amount, {this.who = '-', this.age});
}

/// Rata di spese edilizie o di arredo degli anni passati.
class SimRata {
  final String cat, label;
  final double spesa, pct;
  final bool rate10;
  const SimRata(this.cat, this.label, this.spesa, this.pct, {this.rate10 = true});
}

class SimOptions {
  final int? year;
  final bool round;
  final String regione; // '' o 'piemonte'
  final List<SimRata> rate;
  final double abitRedd;
  final bool abitPrincipale;
  final Famiglia? famiglia;
  final int figliTot;
  final bool figlioDisabile;
  final double addReg, addCom, ritenute, acconti, addTrattenute, addTrattReg, addTrattCom;
  const SimOptions({
    this.year,
    this.round = false,
    this.regione = '',
    this.rate = const [],
    this.abitRedd = 0,
    this.abitPrincipale = true,
    this.famiglia,
    this.figliTot = 0,
    this.figlioDisabile = false,
    this.addReg = 0,
    this.addCom = 0,
    this.ritenute = 0,
    this.acconti = 0,
    this.addTrattenute = 0,
    this.addTrattReg = 0,
    this.addTrattCom = 0,
  });
}

class SimRow {
  final String cat;
  final String? label;
  final double spesa;
  double base;
  final bool ded;
  final double rate;
  final bool tenth;
  final String note;
  final List<String> flags;
  double? beneficio;
  SimRow(this.cat, this.label, this.spesa, this.base, this.ded, this.rate, this.tenth, this.note, this.flags);
  Map<String, Object?> toJson() => {
        'cat': cat,
        if (label != null) 'label': label,
        'spesa': spesa,
        'base': base,
        'ded': ded,
        'rate': rate,
        'tenth': tenth,
        'note': note,
        'flags': flags,
        'beneficio': beneficio,
      };
}

class SimExtra {
  final double imponibile, addReg, addCom, ti, dovuto, versato, saldo;
  final bool completo;
  final double trattenute, acconti, addTratt, addTrattR, addTrattC;
  final bool split;
  final double accontoCom;
  const SimExtra(
      this.imponibile,
      this.addReg,
      this.addCom,
      this.ti,
      this.dovuto,
      this.versato,
      this.saldo,
      this.completo,
      this.trattenute,
      this.acconti,
      this.addTratt,
      this.addTrattR,
      this.addTrattC,
      this.split,
      this.accontoCom);
  Map<String, Object?> toJson() => {
        'imponibile': imponibile,
        'addReg': addReg,
        'addCom': addCom,
        'ti': ti,
        'dovuto': dovuto,
        'versato': versato,
        'saldo': saldo,
        'completo': completo,
        'trattenute': trattenute,
        'acconti': acconti,
        'addTratt': addTratt,
        'addTrattR': addTrattR,
        'addTrattC': addTrattC,
        'split': split,
        'accontoCom': accontoCom,
      };
}

class SimResult {
  final List<SimRow> rows;
  final double dedTot, det19, detEdil, det29, det30;
  final double? risparmioDed, imposta, lorda0;
  final DetrazioniBase? base;
  final double detBaseUsata0;
  final double? nettaSenza, nettaCon;
  final double detUsable;
  final bool capped;
  final double? totale;
  final bool has;
  final double? reddito, complessivo;
  final double abit;
  final ({double max, double tot, bool applied})? riordino;
  final double? f120;
  final SimExtra? ex;
  final double riduzione440;
  final int year;
  const SimResult({
    required this.rows,
    required this.dedTot,
    required this.det19,
    required this.detEdil,
    required this.det29,
    required this.det30,
    required this.risparmioDed,
    required this.imposta,
    required this.lorda0,
    required this.base,
    required this.detBaseUsata0,
    required this.nettaSenza,
    required this.nettaCon,
    required this.detUsable,
    required this.capped,
    required this.totale,
    required this.has,
    required this.reddito,
    required this.complessivo,
    required this.abit,
    required this.riordino,
    required this.f120,
    required this.ex,
    required this.riduzione440,
    required this.year,
  });

  Map<String, Object?> toJson() => {
        'rows': rows.map((r) => r.toJson()).toList(),
        'dedTot': dedTot,
        'det19': det19,
        'detEdil': detEdil,
        'det29': det29,
        'det30': det30,
        'risparmioDed': risparmioDed,
        'imposta': imposta,
        'lorda0': lorda0,
        'base': base?.toJson(),
        'detBaseUsata0': detBaseUsata0,
        'nettaSenza': nettaSenza,
        'nettaCon': nettaCon,
        'detUsable': detUsable,
        'capped': capped,
        'totale': totale,
        'has': has,
        'reddito': reddito,
        'complessivo': complessivo,
        'abit': abit,
        'riordino':
            riordino == null ? null : {'max': riordino!.max, 'tot': riordino!.tot, 'applied': riordino!.applied},
        'f120': f120,
        'ex': ex?.toJson(),
        'riduzione440': riduzione440,
        'year': year,
      };
}

/// [docs]: spese ammesse; [income]: reddito complessivo (null se non indicato).
SimResult simulate730(List<SimDoc> docs, double? income, SimOptions a) {
  double i(double x) => a.round ? _jsMathRound(x) : round2(x);
  double o(double x) => a.round ? _jsMathRound(irpef(x, a.year)) : irpef(x, a.year);
  final n = yearRules(a.year);
  final r = income;
  final s = math.max(0, a.abitRedd).toDouble();
  double? t = income;
  if (t != null && t > 0) t = math.max(0, t - s);
  final l = <String, double>{};
  final c = <String, List<String>>{};
  final dPer = <String, Map<String, double>>{};
  for (final e in docs) {
    final rule = SIM_RULES[e.cat];
    if (rule == null) continue;
    if (rule.ageMin != null && e.age != null && (e.age! < rule.ageMin! || e.age! > rule.ageMax!)) {
      (c[e.cat] ??= []).add('età fuori dai ${rule.ageMin}-${rule.ageMax} anni');
    } else {
      if (rule.per) {
        final w = e.who.isEmpty ? '-' : e.who;
        final m = dPer[e.cat] ??= {};
        m[w] = (m[w] ?? 0) + e.amount;
      }
      l[e.cat] = (l[e.cat] ?? 0) + e.amount;
    }
  }
  final dCut = <String, ({bool cut, double sum})>{};
  dPer.forEach((cat, m) {
    final cap = SIM_RULES[cat]!.cap!;
    var sum = 0.0;
    var cut = false;
    for (final v in m.values) {
      sum += math.min(v, cap);
      if (v > cap) cut = true;
    }
    dCut[cat] = (cut: cut, sum: sum);
  });
  for (final k in l.keys.toList()) {
    l[k] = i(l[k]!);
  }
  final u = <SimRow>[];
  final p = <String, double>{};
  final order = SIM_RULES.keys.toList();
  final keys = l.keys.toList()..sort((x, y) => order.indexOf(x) - order.indexOf(y));
  for (final e in keys) {
    final rule = SIM_RULES[e]!;
    var rr = l[e]!;
    final fl = <String>[];
    if (rule.franchigia) {
      // il tetto vale sulla spesa e la franchigia si toglie da lì (veterinarie: al massimo 550 - 129,11)
      if (rule.cap != null && rule.group == null && !rule.per && rr > rule.cap!) {
        rr = rule.cap!;
        fl.add('oltre il tetto');
      }
      rr = math.max(0, rr - FRANCHIGIA);
      fl.add('franchigia ${FRANCHIGIA.toStringAsFixed(2).replaceAll('.', ',')}');
    }
    fl.addAll((c[e] ?? const []).take(1));
    if (rule.maxIncome != null && t != null && t > rule.maxIncome!) {
      rr = 0;
      fl.add('reddito oltre ${_jsNum(rule.maxIncome!)}');
    }
    if (rule.per) {
      rr = math.min(rr, dCut[e]!.sum);
      if (dCut[e]!.cut) fl.add('tetto per persona');
    } else if (rule.cap != null) {
      if (rule.group != null) {
        final used = p[rule.group!] ?? 0;
        final gcap = rule.group == 'prev' ? n.prevCap : rule.cap!;
        final left = math.max(0, gcap - used);
        final take = math.min(rr, left).toDouble();
        p[rule.group!] = used + take;
        if (take < rr) fl.add('oltre il tetto');
        rr = take;
      } else if (rr > rule.cap!) {
        rr = rule.cap!;
        fl.add('limitato al tetto');
      }
    }
    final rate = e == 'E41'
        ? (a.abitPrincipale ? n.e41Main : n.e41Other)
        : (rule.rateMain != null && a.abitPrincipale ? rule.rateMain! : rule.rate);
    u.add(SimRow(e, null, round2(l[e]!), rule.ded ? i(rr) : round2(rr), rule.ded, rate, rule.tenth,
        rule.group == 'prev' ? rule.note.replaceAll('5.164,57', _euroCap(n.prevCap)) : rule.note, fl));
  }
  for (final e in a.rate) {
    final v = math.max(0, e.spesa).toDouble();
    if (v == 0) continue;
    u.add(SimRow(e.cat, e.label, round2(v), round2(v), false, e.pct, true, 'rata di spese di anni precedenti',
        [if (e.rate10) 'rata 1/10']));
  }
  final f = riordinoMax(t, a.figliTot, a.figlioDisabile);
  ({double max, double tot, bool applied})? g;
  if (f != null) {
    final rows = u.where((e) => !e.ded && RIORDINO.contains(e.cat)).toList();
    final tot = rows.fold<double>(0, (s, e) => s + e.base);
    g = (max: f, tot: round2(tot), applied: tot > f);
    if (tot > f) {
      for (final e in rows) {
        e.base = round2(e.base * f / tot);
        e.flags.add('riordino >75.000');
      }
    }
  }
  double? h;
  if (t != null && t > 12e4) {
    h = math.max(0, (24e4 - t) / 12e4).toDouble();
    for (final e in u.where((e) => !e.ded && RIORD_120.contains(e.cat))) {
      e.base = round2(e.base * h);
      e.flags.add('reddito >120.000');
    }
  }
  final b = round2(u.where((e) => e.ded).fold<double>(0, (s, e) => s + e.base));
  final v = r != null && r > 0;
  final E = v ? o(t!) : null;
  final y = v ? o(t! - b) : null;
  final w = v ? round2(E! - y!) : null;
  for (final e in u) {
    if (e.ded) {
      e.beneficio = v && b > 0 ? round2(w! * e.base / b) : null;
    } else if (e.tenth && a.round) {
      e.beneficio = _jsMathRound(e.base / 10) * e.rate;
    } else {
      e.beneficio = i(e.base * e.rate * (e.tenth ? 0.1 : 1));
    }
  }
  var S = 0.0;
  if (n.clawback440 && t != null && t > 2e5) {
    final x = u
        .where((e) => !(e.ded || e.tenth || e.cat == 'E1' || (e.rate != 0.19 && e.cat != 'E8-62')))
        .fold<double>(0, (s, e) => s + e.beneficio!);
    S = round2(math.min(440, x));
  }
  final z = round2(u.where((e) => !e.ded && !e.tenth).fold<double>(0, (s, e) => s + e.beneficio!) - S);
  var edil = 0.0, arr = 0.0;
  for (final e in u.where((e) => e.tenth)) {
    if (e.cat == 'RARR' || e.cat == 'E57') {
      arr += e.beneficio!;
    } else {
      edil += e.beneficio!;
    }
  }
  final aEdil = i(edil), aArr = i(arr);
  final C = round2(aEdil + aArr);
  final x = round2(z + C);
  final T = v ? detrazioniBase(t!, a.famiglia, a.round) : null;
  var M = x;
  var D = false;
  double? R, O, I;
  var L = 0.0;
  if (v) {
    L = math.min(T!.totale, E!);
    R = round2(E - L);
    final k = math.min(T.totale, y!);
    final left = math.max(0, y - k).toDouble();
    if (x > left) {
      M = round2(left);
      D = true;
    }
    O = round2(y - k - M);
    I = round2(R - O);
  }
  SimExtra? P;
  if (v) {
    final imp = math.max(0, t! - b).toDouble();
    double pos(double q) => math.max(0, q).toDouble();
    final addReg = a.regione == 'piemonte' ? i(addRegPiemonte(imp, a.year)) : i(imp * pos(a.addReg) / 100);
    final addCom = i(imp * pos(a.addCom) / 100);
    final ti = trattamentoIntegrativo(t, y!, T!, a.famiglia);
    final rit = pos(a.ritenute), acc = pos(a.acconti), dR = pos(a.addTrattReg), dC = pos(a.addTrattCom);
    final tr = (dR + dC) != 0 ? dR + dC : pos(a.addTrattenute);
    final dov = round2(O! + addReg + addCom);
    final vers = round2(rit + acc + tr);
    P = SimExtra(imp, addReg, addCom, ti, dov, vers, round2(dov - vers - ti), rit + acc + tr > 0, rit, acc, tr, dR, dC,
        dR + dC > 0, i(0.3 * addCom));
  }
  return SimResult(
    rows: u,
    dedTot: b,
    det19: z,
    detEdil: C,
    det29: aEdil,
    det30: aArr,
    risparmioDed: w,
    imposta: y,
    lorda0: E,
    base: T,
    detBaseUsata0: L,
    nettaSenza: R,
    nettaCon: O,
    detUsable: round2(M),
    capped: D,
    totale: I,
    has: v,
    reddito: t,
    complessivo: r,
    abit: s,
    riordino: g,
    f120: h,
    ex: P,
    riduzione440: S,
    year: n.year,
  );
}

/// Numero come lo scrive JavaScript con String(n): 40000 → "40000", 1549.37 → "1549.37".
String _jsNum(double v) => v == v.truncateToDouble() ? v.toInt().toString() : v.toString();

// ---------------------------------------------------------------------------------------------
// Persone e famiglia

typedef Birth = ({int y, int m, int d});

/// parseInt di JavaScript: le cifre iniziali ("8L" → 8), null se non ce ne sono.
int? _parseIntJs(String s) {
  final m = RegExp(r'^\s*([+-]?\d+)').firstMatch(s);
  return m == null ? null : int.parse(m.group(1)!);
}

Birth? cfBirth(String? cf, int? year) {
  final e = (cf ?? '').toUpperCase();
  if (e.length != 16) return null;
  final a = 'ABCDEHLMPRST'.indexOf(e[8]);
  if (a < 0) return null;
  var i = _parseIntJs(e.substring(9, 11));
  final o = _parseIntJs(e.substring(6, 8));
  if (i == null || o == null) return null;
  if (i > 40) i -= 40;
  final r = year ?? DateTime.now().year;
  var s = 100 * (r ~/ 100) + o;
  if (s > r) s -= 100;
  return (y: s, m: a + 1, d: i);
}

/// Data di nascita: quella indicata (aaaa-mm-gg) o ricavata dal codice fiscale.
Birth? personBirth(String cf, String? birth, int? year) {
  final b = birth ?? '';
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(b)) {
    final x = b.split('-').map(int.parse).toList();
    return (y: x[0], m: x[1], d: x[2]);
  }
  return cfBirth(cf, year);
}

/// Mesi dell'anno [year] con diritto alla detrazione per figli (dai 21 anni, fino ai 30 se non disabile).
int? figlioMonths(Birth? e, int year, bool dis) {
  if (e == null) return null;
  final from = 12 * (e.y + 21) + (e.m - 1), to = 12 * (e.y + 30) + (e.m - 1);
  var n = 0;
  for (var k = 0; k < 12; k++) {
    final r = 12 * year + k;
    if (r >= from && (dis || r < to)) n++;
  }
  return n;
}

/// Persona come serve al calcolo (ruolo nella dichiarazione, disabilità, quota, data di nascita).
class FamPerson {
  final String cf, name, rel, birth;
  final bool dis;
  final int? quota;

  /// Reddito complessivo dell'anno (null se non indicato) e, per gli ascendenti, se convive con il dichiarante.
  final double? income;
  final bool conv;
  const FamPerson(this.cf,
      {this.name = '', this.rel = '', this.birth = '', this.dis = false, this.quota, this.income, this.conv = true});
}

/// Limite di reddito per essere a carico: 4.000 euro per i figli fino a 24 anni, 2.840,51 per gli altri.
double caricoLimit(FamPerson e, int year) {
  if (e.rel == 'fig') {
    final b = personBirth(e.cf, e.birth, year);
    if (b != null && year - b.y <= 24) return 4000;
  }
  return 2840.51;
}

/// Motivo per cui un familiare con un ruolo a carico non lo è (null se è a carico).
String? notCaricoReason(FamPerson e, int year) {
  final lim = caricoLimit(e, year);
  if (e.income != null && e.income! > lim) {
    return 'reddito ${_euroIt(e.income!)} oltre il limite di ${_euroIt(lim)}';
  }
  if (e.rel == 'alt' && !e.conv) return 'non convivente';
  return null;
}

String _euroIt(double v) {
  final c = (v * 100).round();
  final i = (c ~/ 100).toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '$i,${(c % 100).toString().padLeft(2, '0')} €';
}

class FamilyInfo {
  final FamPerson dich;
  bool coniuge = false;
  double figliW = 0;
  int figliTot = 0;
  bool figlioDis = false;
  int altri = 0;
  final List<String> dettagli = [];
  final List<String> cfs = [];
  final List<String> esclusi = [];
  FamilyInfo(this.dich);
}

FamilyInfo? familyFromPeople(List<FamPerson> people, int year) {
  final i = people.where((e) => e.rel == 'dich').firstOrNull;
  if (i == null) return null;
  final a = FamilyInfo(i)..cfs.add(i.cf);
  for (final e in people) {
    if (identical(e, i)) continue;
    final why = (e.rel == 'con' || e.rel == 'fig' || e.rel == 'alt') ? notCaricoReason(e, year) : null;
    if (why != null) {
      // non a carico: niente detrazione per familiari e le sue spese restano fuori dalla dichiarazione
      a.esclusi.add(e.cf);
      a.dettagli.add('${who(e)}: non a carico ($why)');
      continue;
    }
    if (e.rel == 'con') {
      a.coniuge = true;
      a.cfs.add(e.cf);
      a.dettagli.add('coniuge a carico');
    } else if (e.rel == 'fig') {
      a.cfs.add(e.cf);
      a.figliTot++;
      if (e.dis) a.figlioDis = true;
      final months = figlioMonths(personBirth(e.cf, e.birth, year), year, e.dis);
      final q = e.quota == 50 ? 0.5 : 1.0;
      if (months == null) {
        a.dettagli.add('${who(e)}: figlio, data di nascita non ricavabile');
      } else {
        a.figliW += months / 12 * q;
        a.dettagli
            .add('${who(e)}: figlio${e.dis ? ' disabile' : ''}, $months mesi di detrazione${q < 1 ? ' al 50%' : ''}');
      }
    } else if (e.rel == 'alt') {
      a.cfs.add(e.cf);
      a.altri++;
      a.dettagli.add('${who(e)}: ascendente convivente');
    } else if (e.rel == 'nc') {
      a.esclusi.add(e.cf);
    }
  }
  a.figliW = jsRound(1e4 * a.figliW) / 1e4;
  return a;
}

String who(FamPerson e) => e.name.isNotEmpty ? e.name : e.cf;

// ---------------------------------------------------------------------------------------------
// Certificazione Unica (testo del PDF)

/// Un pezzo di testo del PDF: pagina (da 1), testo, x, y dall'alto, altezza del carattere.
class CuItem {
  final int p;
  final String s;
  final double x, y, h;
  const CuItem(this.p, this.s, this.x, this.y, this.h);
}

double? cuNum(String? e) {
  final s = (e ?? '').trim();
  if (!RegExp(r'^-?[\d.]+(,\d+)?$').hasMatch(s)) return null;
  return double.tryParse(s.replaceAll('.', '').replaceAll(',', '.'));
}

/// Dati della CU letti dal PDF (null se non è una CU).
Map<String, Object?>? parseCU(List<CuItem> items) {
  final cfRe = RegExp(r'^[A-Z]{6}\d{2}[A-EHLMPRST]\d{2}[A-Z]\d{3}[A-Z]$');
  final byPage = <int, List<CuItem>>{};
  for (final e in items) {
    (byPage[e.p] ??= []).add(e);
  }
  final fields = <int, String>{};
  final pages = byPage.keys.toList()..sort();
  String? cf;
  final fam = <String>[];
  for (final pg in pages) {
    final its = byPage[pg]!;
    final labels = its.where((e) => e.h <= 5.6 && RegExp(r'^\d{1,3}$').hasMatch(e.s)).toList();
    final values = its.where((e) => e.h >= 7.4).toList();
    if (pg >= 2 && pg <= 3) {
      for (final e in values) {
        ({CuItem l, double dy})? best;
        for (final lab in labels) {
          final dy = e.y - lab.y;
          if (dy < -0.5 || dy > 32 || lab.x > e.x + 2) continue;
          if (best == null || dy < best.dy - 1 || ((dy - best.dy).abs() <= 1 && lab.x > best.l.x)) {
            best = (l: lab, dy: dy);
          }
        }
        if (best == null) continue;
        final k = int.parse(best.l.s);
        fields.putIfAbsent(k, () => e.s);
      }
    }
    for (final it in its) {
      if (!cfRe.hasMatch(it.s)) continue;
      if (pg == 2 && cf == null) {
        cf = it.s;
      } else if (pg >= 4 && it.s != cf && !fam.contains(it.s)) {
        fam.add(it.s);
      }
    }
  }
  int? anno;
  // l'anno è nella dicitura "CERTIFICAZIONE UNICA 2026", che PDFium può dividere in più parole
  final m = RegExp(r'UNICA\s*(20\d{2})', caseSensitive: false).firstMatch(items.map((e) => e.s).join(' '));
  if (m != null) anno = int.parse(m.group(1)!) - 1;
  double l(int k) {
    final v = cuNum(fields[k]);
    return v == null || v == 0 ? 0 : v;
  }

  final indet = l(1), det = l(2), pens = l(3), assim = l(4);
  final d = round2(indet + det + pens + assim);
  if (d == 0 && l(21) == 0 && l(361) == 0) return null;
  return {
    'anno': anno,
    'cf': cf,
    'famCf': fam,
    'red': {'indet': indet, 'det': det, 'pens': pens, 'assim': assim},
    'reddito': d,
    'kind': pens > 0 && indet == 0 && det == 0
        ? 'pensione'
        : (indet != 0 || det != 0)
            ? 'dipendente'
            : assim != 0
                ? 'assimilato'
                : 'nessuno',
    'determinato': det > 0 && indet == 0,
    'giorni': l(6) != 0 ? l(6) : (l(7) != 0 ? l(7) : 365),
    'ritenute': l(21),
    'addReg': l(22),
    'addComAcc': l(26),
    'addComSaldo': l(27),
    'addComAcc26': l(29),
    'accIrpef': round2(l(121) + l(122)),
    'impostaLorda': l(361),
    'carichi': l(362),
    'detLavoro': l(367),
    'ulteriore': l(368),
    'detOneri': l(369),
    'totDetrazioni': l(374),
    'impostaNetta': l(375),
    'trattamento': l(391),
    'prevCompl': l(412),
    'prevComplNo': l(413),
    'oneriDedotti': l(431),
    'assistenziali': l(441),
  };
}
