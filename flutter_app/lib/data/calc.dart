// Calcolo del 730 dai dati dell'archivio: profilo dell'anno (redditi, aliquote, rate), famiglia dalla scheda
// Persone, spese dei documenti. Stessi campi e stesso salvataggio della web app (anche nei backup).
import 'dart:convert';

import '../core/calc/sim730.dart';
import '../core/parse/js_compat.dart';
import '../core/parse/rules.g.dart' show CAT_META;
import 'models.dart';

/// Campi del calcolo, con gli stessi nomi della web app (così i backup sono scambiabili).
const calcFields = [
  's-rate', 's-reg', 's-round', 's-terr', 's-altri', 's-fabm', 's-faba',
  's-areg', 's-acom', 's-rit', 's-rit-d', 's-acc', //
  's-atr', 's-atr-r', 's-atr-c', 's-income', 's-kind', 's-days', 's-det',
  's-main', 's-crows', 's-days-p',
];

/// Campi che si ripetono ogni anno: passano in automatico all'anno dopo (da controllare).
const carriedFields = [
  's-terr',
  's-fabm',
  's-faba',
  's-rate',
  's-reg',
  's-round',
  's-kind',
  's-det',
  's-areg',
  's-acom',
  's-main',
];

const calcDefaults = <String, Object?>{
  's-rate': '', 's-reg': '', 's-round': true, 's-terr': '', 's-altri': '',
  's-fabm': '', 's-faba': '', //
  's-areg': '', 's-acom': '', 's-rit': '', 's-rit-d': '', 's-acc': '', 's-atr': '',
  's-atr-r': '', 's-atr-c': '', 's-income': '',
  's-kind': 'dipendente', 's-days': '365', 's-det': false, 's-main': true,
  's-crows': '', 's-days-p': '',
};

/// Tipo di reddito di un rigo del quadro C (sezione I, colonna 1; A = assimilati, N = senza detrazione).
const cRowTypes = {
  '2': 'Lavoro dipendente',
  '1': 'Pensione',
  'A': 'Redditi assimilati',
  'N': 'Senza detrazione',
};
const _cKind = {'2': 'dipendente', '1': 'pensione', 'A': 'assimilato', 'N': 'nessuno'};
const _kindC = {'dipendente': '2', 'pensione': '1', 'assimilato': 'A', 'nessuno': 'N'};

/// Un rigo del quadro C: tipo di reddito, tempo determinato (solo lavoro), reddito.
class CRow {
  String t;
  bool d;
  String r;
  CRow(this.t, {this.d = false, this.r = ''});
  double get amount {
    final v = double.tryParse(r.replaceAll(',', '.')) ?? 0;
    return v.isFinite && v > 0 ? v : 0;
  }

  Map<String, Object?> toJson() => {'t': t, 'd': d, 'r': r};
}

/// Righi del quadro C dell'anno; i profili di prima hanno un solo reddito, che diventa il primo rigo.
List<CRow> cRows(CalcProfile p) {
  final raw = p.text('s-crows');
  if (raw.isNotEmpty) {
    try {
      final l = jsonDecode(raw);
      if (l is List && l.isNotEmpty) {
        return [
          for (final x in l)
            if (x is Map)
              CRow(cRowTypes.containsKey(x['t']) ? x['t'] as String : '2',
                  d: x['d'] == true, r: x['r'] is String ? x['r'] as String : (x['r'] is num ? '${x['r']}' : ''))
        ];
      }
    } catch (_) {}
  }
  return [CRow(_kindC[p.text('s-kind')] ?? '2', d: p.flag('s-det'), r: p.text('s-income'))];
}

/// Salva i righi e tiene allineati i campi di sempre (reddito totale, tipo del primo rigo, determinato).
void setCRows(CalcProfile p, List<CRow> rows) {
  p.f['s-crows'] = jsonEncode([for (final x in rows) x.toJson()]);
  final tot = rows.fold(0.0, (a, x) => a + x.amount);
  p.f['s-income'] = tot == 0 ? '' : '${round2(tot)}';
  p.f['s-kind'] = _cKind[rows.isEmpty ? '2' : rows.first.t];
  p.f['s-det'] = rows.any((x) => x.t == '2' && x.d);
}

/// Giorni del rigo C5: colonna 1 lavoro (anche per gli assimilati), colonna 2 pensione.
/// Senza i giorni di pensione: tutto l'anno se c'è solo pensione (i profili di prima li tenevano nella colonna 1),
/// altrimenti i giorni che restano dopo il lavoro (i periodi insieme si contano una volta sola).
(int lav, int pens) cDays(CalcProfile p, List<CRow> rows) {
  int day(String k) => (int.tryParse(p.text(k)) ?? 0).clamp(0, 365);
  final l0 = day('s-days');
  final lav = l0 == 0 ? 365 : l0;
  final hasLav = rows.any((x) => x.t == '2' || x.t == 'A');
  final pens = p.text('s-days-p').trim().isNotEmpty ? day('s-days-p') : (hasLav ? 365 - lav : lav);
  return (lav, pens);
}

/// Parti con detrazione per il calcolo: una per tipo di reddito presente, ognuna con i suoi giorni.
List<LavPart> cParts(CalcProfile p, List<CRow> rows) {
  final (lav, pens) = cDays(p, rows);
  return [
    if (rows.any((x) => x.t == '2')) LavPart('dipendente', days: lav, det: rows.any((x) => x.t == '2' && x.d)),
    if (rows.any((x) => x.t == '1') && pens > 0) LavPart('pensione', days: pens),
    if (rows.any((x) => x.t == 'A')) LavPart('assimilato', days: lav),
  ];
}

/// Dati del calcolo di un anno d'imposta.
class CalcProfile {
  final String year;
  final Map<String, Object?> f;
  String carried; // anno da cui sono stati riportati i dati ricorrenti ('' se nessuno)
  final Set<String> reviewed; // campi riportati già controllati
  Map<String, Object?>? cu; // Certificazione Unica letta
  String saved;
  CalcProfile(this.year, this.f, {this.carried = '', Set<String>? reviewed, this.cu, String? saved})
      : reviewed = reviewed ?? {},
        saved = saved ?? DateTime.now().toUtc().toIso8601String();

  Object? operator [](String k) => f.containsKey(k) ? f[k] : calcDefaults[k];

  String text(String k) {
    final v = this[k];
    return v is String ? v : (v is num ? _num(v) : '');
  }

  bool flag(String k) => this[k] == true;

  double number(String k) {
    final v = this[k];
    final d = v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.replaceAll(',', '.')) ?? 0;
    return d.isFinite && d > 0 ? d : 0;
  }

  /// Profilo mai compilato: nessun reddito, nessuna CU, nessun valore diverso da quelli di partenza o riportati.
  bool get isBlank =>
      cu == null &&
      calcFields.every((k) =>
          carriedFields.contains(k) && carried.isNotEmpty || f[k] == null || f[k] == '' || f[k] == calcDefaults[k]);

  Map<String, Object?> toJson() => {
        'year': year,
        'f': f,
        'carried': carried,
        'reviewed': reviewed.toList(),
        'cu': cu,
        'saved': saved,
      };

  static CalcProfile? fromJson(Object? j) {
    if (j is! Map || !RegExp(r'^\d{4}$').hasMatch('${j['year']}') || j['f'] is! Map) return null;
    return CalcProfile('${j['year']}', Map<String, Object?>.from(j['f'] as Map),
        carried: j['carried'] is String ? j['carried'] as String : '',
        reviewed: {for (final r in (j['reviewed'] as List? ?? const [])) '$r'},
        cu: j['cu'] is Map ? Map<String, Object?>.from(j['cu'] as Map) : null,
        saved: j['saved'] is String ? j['saved'] as String : null);
  }

  /// Nuovo profilo per [year]: valori di partenza e, se c'è un anno prima, i campi che si ripetono.
  static CalcProfile start(String year, Map<String, CalcProfile> all) {
    final prev = all.keys.where((k) => k.compareTo(year) < 0).toList()..sort();
    final f = Map<String, Object?>.from(calcDefaults);
    if (prev.isEmpty) return CalcProfile(year, f);
    final from = all[prev.last]!;
    for (final k in carriedFields) {
      if (from.f.containsKey(k)) f[k] = from.f[k];
    }
    return CalcProfile(year, f, carried: prev.last);
  }

  /// Campi riportati dall'anno prima e non ancora controllati (con un valore diverso da quello di partenza).
  List<String> get pendingCarried {
    if (carried.isEmpty) return const [];
    return [
      for (final k in carriedFields)
        if (!reviewed.contains(k) && f[k] != null && f[k] != '' && f[k] != false && f[k] != calcDefaults[k]) k,
    ];
  }
}

String _num(num v) => v == v.truncate() ? '${v.toInt()}' : '$v';

/// Rate degli anni passati scritte una per riga: "anno spesa percentuale [arredo]".
List<SimRata> parseRate(String text, int year) {
  final out = <SimRata>[];
  final lines = text.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final t = lines[i];
    final o = RegExp(r'\d[\d.]*(?:,\d+)?')
        .allMatches(t)
        .map((m) => double.parse(m.group(0)!.replaceAll('.', '').replaceAll(',', '.')))
        .toList();
    int? n;
    if (o.length >= 3 && o[0] == o[0].truncateToDouble() && o[0] >= 2008 && o[0] <= 2100) {
      n = o.removeAt(0).toInt();
    }
    if (o.length < 2 || !(o[0] > 0) || !(o[1] > 0 && o[1] <= 110)) continue;
    int? r;
    if (n != null) {
      r = year - n + 1;
      if (r < 1 || r > 10) continue;
    }
    final arr = RegExp('arred|mobil', caseSensitive: false).hasMatch(t);
    out.add(SimRata(
      arr ? 'RARR' : 'RED$i',
      '${arr ? 'E57 · Rata arredo ' : 'E41-E43 · Rata recupero edilizio '}${_num(o[1])}%${r != null ? ' ($r/10)' : ''}',
      o[0],
      o[1] / 100,
    ));
  }
  return out;
}

/// Una riga del prospetto delle rate (per spiegare quanto vale ognuna quest'anno).
typedef RataInfo = ({int? year, double spesa, double pct, bool arr, String state, double? quota, int? last});

List<RataInfo> rateInfo(String text, int year) {
  final out = <RataInfo>[];
  for (final e in text.split('\n')) {
    final t = RegExp(r'\d[\d.]*(?:,\d+)?')
        .allMatches(e)
        .map((m) => double.parse(m.group(0)!.replaceAll('.', '').replaceAll(',', '.')))
        .toList();
    int? y;
    if (t.length >= 3 && t[0] == t[0].truncateToDouble() && t[0] >= 2008 && t[0] <= 2100) y = t.removeAt(0).toInt();
    if (t.length < 2 || !(t[0] > 0) || !(t[1] > 0 && t[1] <= 110)) continue;
    final n = y == null ? null : year - y + 1;
    final out10 = n != null && (n < 1 || n > 10);
    out.add((
      year: y,
      spesa: t[0],
      pct: t[1],
      arr: RegExp('arred|mobil', caseSensitive: false).hasMatch(e),
      state: n == null
          ? 'anno non indicato'
          : n < 1
              ? 'non ancora iniziata'
              : n > 10
                  ? 'conclusa'
                  : 'rata $n/10',
      quota: out10 ? null : (jsRound(t[0] / 10) * t[1] / 100),
      last: y == null ? null : y + 9,
    ));
  }
  return out;
}

/// Risultato del calcolo per un anno.
class CalcRun {
  final SimResult s;
  final bool has; // reddito indicato
  final double income;
  final ({double lav, double terr, double fabm, double faba, double altri}) parts;
  final FamilyInfo? family;
  final Famiglia famiglia;
  final int esclusi; // documenti di persone non a carico, fuori dal calcolo
  final int people;
  final int docs;

  /// Spese contate nella stima che richiedono il pagamento tracciabile: pagate in contanti, o senza modo indicato.
  final double cash;
  final int noPay;
  const CalcRun(
      this.s, this.has, this.income, this.parts, this.family, this.famiglia, this.esclusi, this.people, this.docs,
      {this.cash = 0, this.noPay = 0});
}

/// Persona per il calcolo dell'anno [year] (il reddito del familiare cambia di anno in anno).
FamPerson famPerson(Person p, int year) => FamPerson(p.cf,
    name: p.name,
    rel: p.rel,
    birth: p.birth,
    dis: p.dis,
    quota: p.quota == 50 ? 50 : null,
    income: p.incomeIn(year),
    conv: p.conv);

/// Calcola il 730 dell'anno [year] con il profilo [prof]. [person]: filtro quando non c'è un dichiarante
/// ('' tutte, '_none' senza codice fiscale). Null se non ci sono né documenti né reddito.
CalcRun? runCalc(List<Expense> expenses, List<Person> people, CalcProfile prof, int year, {String person = ''}) {
  final fam = familyFromPeople([for (final p in people) famPerson(p, year)], year);
  bool inYear(Expense e) => e.fiscalYear == year;
  bool counted(Expense e) => (CAT_META[e.category]?.regime ?? 'none') != 'none';
  final docs = fam != null
      ? expenses.where((e) => inYear(e) && fam.cfs.contains(e.cf) && counted(e)).toList()
      : expenses
          .where(
              (e) => inYear(e) && (person.isEmpty || (person == '_none' ? e.cf.isEmpty : e.cf == person)) && counted(e))
          .toList();
  final round = prof.flag('s-round');
  double r(double v) => round ? jsRound(v) : v;
  final crows = cRows(prof);
  final parts = (
    // ogni rigo del quadro C si arrotonda per conto suo, come nel modello
    lav: round2(crows.fold(0.0, (a, x) => a + r(x.amount))),
    terr: r(prof.number('s-terr')),
    fabm: r(prof.number('s-fabm')),
    faba: r(prof.number('s-faba')),
    altri: r(prof.number('s-altri')),
  );
  final income = round2(parts.lav + parts.terr + parts.fabm + parts.faba + parts.altri);
  final has = income > 0;
  if (docs.isEmpty && !has) return null;
  final days = (int.tryParse(prof.text('s-days')) ?? 0).clamp(0, 365);
  final cp = cParts(prof, crows);
  final famiglia = Famiglia(
    // nessuna parte (solo righi senza detrazione): si passa un tipo che non dà detrazione
    parts: cp.isEmpty ? const [LavPart('nessuno')] : cp,
    kind: prof.text('s-kind'),
    days: days == 0 ? 365 : days,
    determinato: prof.flag('s-det'),
    coniuge: fam?.coniuge ?? false,
    figliW: fam?.figliW ?? 0,
    altri: (fam?.altri ?? 0).toDouble(),
  );
  final simDocs = [
    for (final e in docs)
      () {
        Person? p;
        for (final x in people) {
          if (x.cf == e.cf) p = x;
        }
        final b = p == null ? null : personBirth(p.cf, p.birth, year);
        return SimDoc(e.category, e.net, who: e.cf.isEmpty ? '-' : e.cf, age: b == null ? null : e.fiscalYear - b.y);
      }(),
  ];
  final s = simulate730(
    simDocs,
    has ? income : null,
    SimOptions(
      year: year,
      round: round,
      regione: prof.text('s-reg'),
      rate: parseRate(prof.text('s-rate'), year),
      abitRedd: parts.fabm,
      abitPrincipale: prof.flag('s-main'),
      famiglia: famiglia,
      figliTot: fam?.figliTot ?? 0,
      figlioDisabile: fam?.figlioDis ?? false,
      addReg: prof.number('s-areg'),
      addCom: prof.number('s-acom'),
      // ritenute del quadro C (lavoro e pensione) e del quadro D (altri redditi)
      ritenute: round2(prof.number('s-rit') + prof.number('s-rit-d')),
      acconti: prof.number('s-acc'),
      addTrattenute: prof.number('s-atr'),
      addTrattReg: prof.number('s-atr-r'),
      addTrattCom: prof.number('s-atr-c'),
    ),
  );
  final esclusi = fam == null ? 0 : expenses.where((e) => inYear(e) && !fam.cfs.contains(e.cf) && counted(e)).length;
  final traced = docs.where(needsTraceable);
  return CalcRun(s, has, income, parts, fam, famiglia, esclusi,
      docs.map((e) => e.cf.isEmpty ? '-' : e.cf).toSet().length, docs.length,
      cash: round2(traced.where((e) => e.pay == 'cont').fold(0.0, (a, e) => a + e.net)),
      noPay: traced.where((e) => e.pay.isEmpty).length);
}

/// Formula della detrazione per lavoro o pensione, come la spiega la web app.
String detrazioneLavoroSpiegata(Famiglia e, double t) {
  final l = e.parts.isNotEmpty ? e.lav : null;
  if (l != null && l.length > 1) return l.map((x) => _detrPartSpiegata(x, t)).join(' + ');
  if (l != null && l.length == 1) return _detrPartSpiegata(l.first, t);
  return _detrPartSpiegata(LavPart(e.kind ?? '', days: e.days, det: e.determinato), t);
}

String _detrPartSpiegata(LavPart x, double t) {
  String o(double v) => _eur(jsRound(v));
  final a = x.kind;
  if (a.isEmpty || a == 'nessuno') return 'nessuna detrazione da lavoro';
  final n = const {
    'dipendente': [15e3, 1955.0, 1910.0, 1190.0, 13e3, 1910.0],
    'pensione': [8500.0, 1955.0, 700.0, 1255.0, 19500.0, 700.0],
    'assimilato': [5500.0, 1265.0, 500.0, 765.0, 22500.0, 500.0],
  }[a];
  if (n == null) return '';
  var r = t <= n[0]
      ? '${o(n[1])} (reddito fino a ${o(n[0])})'
      : t <= 28e3
          ? '${o(n[2])} + ${o(n[3])} × (28.000 − ${o(t)}) / ${o(n[4])}'
          : t <= 5e4
              ? '${o(n[5])} × (50.000 − ${o(t)}) / 22.000'
              : 'reddito oltre 50.000: 0';
  final s = x.days == null || x.days == 0 ? 365 : x.days!;
  if (s < 365) r += ' × $s/365 giorni';
  if (a == 'dipendente' && t <= 15e3) r += ' (minimo ${x.det ? '1.380' : '690'})';
  if (a == 'pensione' && t <= 8500) r += ' (minimo 713)';
  return r;
}

String _eur(double v) {
  final t = jsRound(100 * v) / 100;
  final p = t.abs().toStringAsFixed(2).split('.');
  return '${t < 0 ? '−' : ''}${p[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')},${p[1]}';
}

// ---------------------------------------------------------------------------------------------
// Prospetto 730-3 (sviluppo del calcolo), come dati da mostrare

class Line730 {
  final String? code; // numero del rigo
  final String label;
  final double? value; // in euro interi
  final bool tot;
  final List<(String, double?)> subs; // dettagli sotto il rigo
  final String? sign; // 'debito' / 'credito' per la liquidazione
  const Line730(this.code, this.label, this.value, {this.tot = false, this.subs = const [], this.sign});
}

class Section730 {
  final String title;
  final List<Line730> lines;
  final List<String> notes;
  const Section730(this.title, this.lines, [this.notes = const []]);
}

double _p(double? e) => jsRound((e ?? 0) + 1e-9);

/// Prospetto del 730-3 per [run]. [all]: anche i righi a zero.
List<Section730> schema730(CalcRun run, CalcProfile prof, int year, {bool all = false}) {
  final n = run.s, r = run.parts, s = run.famiglia, l = n.base!, c = n.ex!;
  final out = <Section730>[];
  List<Line730>? cur;
  void h(String t) {
    cur = [];
    out.add(Section730(t, cur!));
  }

  void f(Object code, String label, double? v,
      {bool tot = false, bool always = false, List<(String, double?)> sub = const []}) {
    if (!(all || always || _p(v) != 0)) return;
    cur!.add(Line730('$code', label, v == null ? null : _p(v), tot: tot, subs: sub));
  }

  final b = _p(r.terr), v = _p(r.faba), E = _p(r.lav), y = _p(r.altri), w = _p(r.fabm);
  final S = b + v + E + y + w, z = S - w;
  final cu = prof.cu;
  if (cu != null &&
      ((cu['reddito'] as num?)?.toDouble() ?? 0 - z).abs() < 0.5 &&
      r.terr == 0 &&
      r.faba == 0 &&
      r.altri == 0) {
    final red = (cu['reddito'] as num?)?.toDouble() ?? 0;
    if ((red - z).abs() < 0.5) {
      h('Riscontro con la CU (calcolato / CU)');
      void cmp(String k, double? a, Object? b) {
        final bb = (b as num?)?.toDouble() ?? 0;
        cur!.add(
            Line730(null, '$k: ${_eur(_p(a))} / ${_eur(_p(bb))} ${(_p(a) - _p(bb)).abs() <= 1 ? '✓' : '≠'}', null));
      }

      cmp('Imposta lorda', n.lorda0, cu['impostaLorda']);
      cmp('Detrazioni di base', n.base!.totale, cu['totDetrazioni']);
      cmp('Imposta netta', n.nettaSenza, cu['impostaNetta']);
    }
  }
  h('Riepilogo dei redditi');
  f(1, 'Redditi dominicali e agrari (righi 1-2, terreni)', b);
  f(3, 'Redditi dei fabbricati (altri immobili)', v);
  f(
      4,
      'Redditi di lavoro dipendente e assimilati${s.lav.length == 1 && s.lav.first.kind == 'pensione' ? ' (pensione)' : ''}',
      E,
      always: true);
  f(5, 'Altri redditi', y);
  f(7, 'Reddito abitazione principale e pertinenze (non soggette a IMU)', w);
  h('Calcolo del reddito imponibile e dell’imposta lorda');
  f(11, 'REDDITO COMPLESSIVO', S, tot: true, always: true);
  f(12, 'Deduzione abitazione principale e pertinenze', w);
  final ded = n.rows.where((e) => e.ded).toList();
  final T = ded.fold<double>(0, (a, e) => a + _p(e.base));
  f(13, 'ONERI DEDUCIBILI', T, tot: true, always: true, sub: [
    for (final e in ded)
      (
        '${e.label ?? shortCatName(e.cat)}${_p(e.spesa) != _p(e.base) ? ' (spesa ${_eur(_p(e.spesa))}, tetto)' : ''}',
        e.base
      ),
  ]);
  final M = (z - T) < 0 ? 0.0 : z - T;
  final aliq = [(0.0, 28e3, 0.23), (28e3, 5e4, yearRules(n.year).aliq2), (5e4, double.infinity, 0.43)];
  final D = <({double from, double to, double part, double rate, double tax})>[];
  for (final t in aliq) {
    if (M > t.$1) {
      final part = (M < t.$2 ? M : t.$2) - t.$1;
      D.add((from: t.$1, to: t.$2, part: part, rate: t.$3, tax: round2(part * t.$3)));
    }
  }
  final R = _p(D.fold<double>(0, (a, e) => a + e.tax));
  f(14, 'REDDITO IMPONIBILE', M, tot: true, always: true, sub: [('${_eur(_p(z))} − ${_eur(_p(T))}', null)]);
  f(16, 'IMPOSTA LORDA', R, tot: true, always: true, sub: [
    for (final e in D)
      (
        '${_eur(_p(e.part))} × ${(100 * e.rate).toStringAsFixed(0)}% (scaglione '
            '${e.to == double.infinity ? 'oltre ${_eur(_p(e.from))}' : 'fino a ${_eur(_p(e.to))}'})',
        e.tax
      ),
  ]);
  h('Calcolo detrazioni e crediti d’imposta');
  final O = s.coniuge ? _p(l.coniuge) : 0.0,
      I = (s.figliW ?? 0) != 0 ? _p(l.figli) : 0.0,
      L = s.altri != 0 ? _p(l.altri) : 0.0,
      k = _p(l.lavoro),
      P = _p(l.ulteriore);
  f(21, 'Detrazione per coniuge a carico', O,
      sub: s.coniuge ? const [('Tabella 3 delle istruzioni, in base al reddito', null)] : const []);
  f(22, 'Detrazione per figli a carico', I, sub: [
    if ((s.figliW ?? 0) != 0)
      (
        'Figli 21-29 anni o disabili: ${_num(s.figliW!).replaceAll('.', ',')} (figli × mesi/12 × quota) × 950 × '
            '(80.000 − R)/80.000',
        null
      ),
  ]);
  f(24, 'Detrazione per altri familiari a carico', L,
      sub: [if (s.altri != 0) ('${_num(s.altri)} × 750 × (80.000 − R)/80.000', null)]);
  // una riga per ogni tipo di reddito del quadro C: 25 lavoro, 26 pensione, 27 assimilati
  const rigo = {'dipendente': 25, 'pensione': 26, 'assimilato': 27};
  const titolo = {
    25: 'Detrazione per redditi di lavoro dipendente',
    26: 'Detrazione per redditi di pensione',
    27: 'Detrazione per redditi assimilati a quelli di lavoro dipendente e altri redditi',
  };
  final lp = [
    for (final x in s.lav)
      if (rigo.containsKey(x.kind)) x
  ];
  if (lp.length <= 1) {
    final N = lp.isEmpty ? 25 : rigo[lp.first.kind]!;
    f(N, titolo[N]!, k, always: true, sub: [(detrazioneLavoroSpiegata(s, z), null)]);
  } else {
    var rest = k;
    for (final (idx, x) in lp.indexed) {
      // l'ultima riga prende il resto, così la somma torna esattamente con il totale
      final v = idx == lp.length - 1 ? rest : _p(detrazioneReddito(x.kind, z, x.days, x.det));
      rest = round2(rest - v);
      final N = rigo[x.kind]!;
      f(N, titolo[N]!, v, always: true, sub: [(_detrPartSpiegata(x, z), null)]);
    }
  }
  final F = n.rows.where((e) => !e.ded && !e.tenth).toList();
  final U = n.rows.where((e) => e.tenth).toList();
  bool arr(SimRow e) => e.cat == 'RARR' || e.cat == 'E57';
  String j(SimRow e) => '${e.label ?? shortCatName(e.cat)}  ${_eur(_p(e.spesa))}'
      '${e.flags.isNotEmpty ? ' − ${e.flags.join(', ')}' : ''} → base ${_eur(_p(e.base))} × '
      '${(100 * e.rate).toStringAsFixed(0)}%';
  final V = _p(n.det19), q = _p(n.det29), G = _p(n.det30);
  f(28, 'Detrazione oneri ed erogazioni liberali (quadro E, sez. I)', V, sub: [
    for (final e in F) (j(e), e.beneficio),
    if (n.riduzione440 != 0) ('Riduzione di 440 € oltre 200.000 € di reddito', -n.riduzione440),
  ]);
  f(29, 'Detrazione spese per interventi di recupero del patrimonio edilizio e misure antisismiche (1/10)', q,
      sub: [for (final e in U.where((e) => !arr(e))) (j(e), e.beneficio)]);
  f(30, 'Detrazione spese arredo immobili ristrutturati (1/10)', G,
      sub: [for (final e in U.where(arr)) (j(e), e.beneficio)]);
  f(34, 'Ulteriore detrazione', P, sub: [if (P != 0) ('1.000 fino a 32.000, poi × (40.000 − R)/8.000', null)]);
  final B = O + I + L + k + V + q + G + P;
  f(48, 'TOTALE DETRAZIONI E CREDITI D’IMPOSTA', B, tot: true, always: true);
  h('Calcolo dell’imposta netta e del rigo differenza');
  final H = n.capped ? (_p(n.nettaCon) < R ? _p(n.nettaCon) : R) : ((R - B) > 0 ? R - B : 0.0);
  final dollar = _p(c.trattenute);
  final Z = H - dollar;
  f(50, 'IMPOSTA NETTA', H,
      tot: true,
      always: true,
      sub: [if (n.capped) ('Le detrazioni superano l’imposta lorda: ne è utilizzabile solo una parte', null)]);
  f(59, 'RITENUTE', dollar, always: cu != null || dollar > 0);
  f(60, 'DIFFERENZA', Z,
      tot: true, always: dollar > 0, sub: const [('Imposta netta − ritenute (negativo = credito)', null)]);
  h('Eccedenza, acconti e altre rettifiche');
  final Y = _p(c.acconti), W = _p(c.ti);
  f(62, 'ACCONTI VERSATI', Y);
  f(68, 'Trattamento integrativo spettante', W,
      sub: [if (W != 0) ('Somma che non concorre al reddito, in busta paga o a credito', null)]);
  h('Calcolo delle addizionali regionale e comunale all’IRPEF');
  final pie = prof.text('s-reg') == 'piemonte';
  final K = _p(c.addReg), Q = _p(c.addCom);
  final J = c.split ? _p(c.addTrattR) : 0.0, ee = c.split ? _p(c.addTrattC) : 0.0;
  final te = _p(c.accontoCom);
  f(71, 'REDDITO IMPONIBILE', M, always: true);
  final regSub = <(String, double?)>[];
  if (pie) {
    var from = 0.0;
    for (final t in addRegPiemonteRates(year)) {
      final part = ((M < t.$1 ? M : t.$1) - from);
      if (part > 0) {
        regSub.add((
          '${_eur(_p(part))} × ${(100 * t.$2).toStringAsFixed(2).replaceAll('.', ',')}% '
              '(${t.$1 == double.infinity ? 'oltre ${_eur(_p(from))}' : 'fino a ${_eur(_p(t.$1))}'})',
          part * t.$2
        ));
      }
      from = t.$1;
    }
  } else {
    regSub.add(('${_num(prof.number('s-areg'))}% su ${_eur(_p(M))}', null));
  }
  f(72, 'ADDIZIONALE REGIONALE ALL’IRPEF DOVUTA', K, always: true, sub: regSub);
  f(73, 'Addizionale regionale risultante dalla certificazione', J, always: J != 0);
  f(75, 'ADDIZIONALE COMUNALE ALL’IRPEF DOVUTA', Q,
      always: true, sub: [('${_num(prof.number('s-acom'))}% su ${_eur(_p(M))}', null)]);
  f(76, 'Addizionale comunale risultante dalla certificazione e/o versata', ee, always: ee != 0);
  final notes = <String>[];
  if (!c.split && c.addTratt != 0) {
    notes.add('Le addizionali già trattenute sono inserite come totale unico: inserisci separatamente regionale '
        '(rigo 73) e comunale (rigo 76).');
  }
  f(78, 'Acconto addizionale comunale all’IRPEF ${year + 1}', te,
      sub: [if (te != 0) ('30% dell’addizionale comunale dovuta', null)]);
  final acc26 = (cu?['addComAcc26'] as num?)?.toDouble() ?? 0;
  if (acc26 != 0) f(79, 'Acconto addizionale comunale ${year + 1} risultante dalla certificazione', acc26);
  if (notes.isNotEmpty) out.last = Section730(out.last.title, out.last.lines, notes);
  h('Liquidazione delle imposte del dichiarante');
  final ae = Z - Y - W, ie = K - J, oe = Q - ee;
  String sg(double x) => x < 0
      ? 'credito'
      : x > 0
          ? 'debito'
          : '';
  cur!.add(Line730('91', 'IRPEF', _p(ae.abs()), sign: sg(ae)));
  cur!.add(Line730('92', 'ADDIZIONALE REGIONALE IRPEF', _p(ie.abs()), sign: sg(ie)));
  cur!.add(Line730('93', 'ADDIZIONALE COMUNALE IRPEF', _p(oe.abs()), sign: sg(oe)));
  final re = ae + ie + oe;
  cur!.add(Line730(null, re > 0 ? 'Importo da versare' : 'Importo che sarà rimborsato', _p(re.abs()), tot: true));
  final liqNotes = <String>[
    if (!c.completo)
      'Inserisci ritenute e acconti dalla CU per avere il saldo reale: senza, il valore mostrato è solo il totale dovuto.',
  ];
  out.last = Section730(out.last.title, out.last.lines, liqNotes);
  h('Altri dati');
  f(137, 'Reddito di riferimento per agevolazioni fiscali', S, always: true);
  cur!.add(Line730(
      null,
      'Beneficio fiscale dei documenti (imposta netta senza e con le tue spese: '
      '${_eur(_p(n.nettaSenza))} → ${_eur(_p(n.nettaCon))})',
      _p(n.totale),
      tot: true));
  return out;
}

/// "E8 c.13", "E41-E43"… come nella web app.
String shortCatName(String e) => e
    .replaceAllMapped(RegExp(r'^E8-(\d+)$'), (m) => 'E8 c.${m[1]}')
    .replaceAllMapped(RegExp(r'^E26-(\d+)$'), (m) => 'E26 c.${m[1]}')
    .replaceAll(RegExp(r'^E41$'), 'E41-E43');
