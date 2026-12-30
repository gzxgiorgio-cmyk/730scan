// Confronta la simulazione Flutter con i risultati della web app (test/fixtures/calc_cases.json).
import 'dart:convert';
import 'dart:io';
import '../lib/core/calc/sim730.dart';

bool same(Object? a, Object? b, String path, List<String> errs) {
  if (a is num && b is num) {
    if ((a - b).abs() > 1e-6) errs.add('$path: dart $a, web $b');
    return true;
  }
  if (a is Map && b is Map) {
    for (final k in {...a.keys, ...b.keys}) {
      same(a[k], b[k], '$path.$k', errs);
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) errs.add('$path: lunghezza ${a.length} vs ${b.length}');
    for (var i = 0; i < a.length && i < b.length; i++) {
      same(a[i], b[i], '$path[$i]', errs);
    }
    return true;
  }
  if (a != b) errs.add('$path: dart $a, web $b');
  return true;
}

Famiglia fam(Map m) => Famiglia(
        parts: [
          for (final x in (m['parts'] as List? ?? const []))
            LavPart(x['kind'] as String, days: x['days'] as int?, det: x['det'] == true)
        ],
        kind: m['kind'],
        days: m['days'],
        determinato: m['determinato'] == true,
        coniuge: m['coniuge'] == true,
        figliW: (m['figliW'] as num?)?.toDouble(),
        altri: (m['altri'] as num).toDouble());

List<String> run(Map j) {
  final errs = <String>[];
  var n = 0;
  for (final c in j['cases'] as List) {
    final o = c['opt'] as Map;
    final docs = [
      for (final d in c['docs'] as List) SimDoc(d['cat'], (d['amount'] as num).toDouble(), who: d['who'], age: d['age'])
    ];
    final rate = [
      for (final r in o['rate'] as List)
        SimRata(r['cat'], r['label'], (r['spesa'] as num).toDouble(), (r['pct'] as num).toDouble())
    ];
    double nn(String k) => (o[k] as num).toDouble();
    final res = simulate730(
        docs,
        (c['income'] as num?)?.toDouble(),
        SimOptions(
            year: o['year'],
            round: o['round'],
            regione: o['regione'],
            rate: rate,
            abitRedd: nn('abitRedd'),
            abitPrincipale: o['abitPrincipale'],
            famiglia: fam(o['famiglia'] as Map),
            figliTot: o['figliTot'],
            figlioDisabile: o['figlioDisabile'],
            addReg: nn('addReg'),
            addCom: nn('addCom'),
            ritenute: nn('ritenute'),
            acconti: nn('acconti'),
            addTrattenute: nn('addTrattenute'),
            addTrattReg: nn('addTrattReg'),
            addTrattCom: nn('addTrattCom')));
    final before = errs.length;
    same(jsonDecode(jsonEncode(res.toJson())), c['out'], 'caso $n', errs);
    if (errs.length > before + 8) errs.removeRange(before + 8, errs.length);
    n++;
  }
  for (final p in j['ppl'] as List) {
    final b = cfBirth(p['cf'], p['y']);
    final w = p['birth'] as Map?;
    if ((b == null) != (w == null) || (b != null && (b.y != w!['y'] || b.m != w['m'] || b.d != w['d'])))
      errs.add('nascita ${p['cf']} ${p['y']}: $b vs $w');
    final ms = [figlioMonths(b, p['y'], false), figlioMonths(b, p['y'], true)];
    if (ms[0] != (p['months'] as List)[0] || ms[1] != (p['months'] as List)[1])
      errs.add('mesi ${p['cf']} ${p['y']}: $ms vs ${p['months']}');
  }
  final ppl = [
    for (final p in j['people'] as List)
      FamPerson(p['cf'],
          name: p['name'] ?? '', rel: p['rel'] ?? '', birth: p['birth'] ?? '', dis: p['dis'] == true, quota: p['quota'])
  ];
  var k = 0;
  for (final y in [2024, 2025, 2026]) {
    final f = familyFromPeople(ppl, y)!;
    final w = (j['famOut'] as List)[k++] as Map;
    same({
      'coniuge': f.coniuge,
      'figliW': f.figliW,
      'figliTot': f.figliTot,
      'figlioDis': f.figlioDis,
      'altri': f.altri,
      'dettagli': f.dettagli,
      'cfs': f.cfs,
      'esclusi': f.esclusi
    }, {
      for (final key in ['coniuge', 'figliW', 'figliTot', 'figlioDis', 'altri', 'dettagli', 'cfs', 'esclusi'])
        key: w[key]
    }, 'famiglia $y', errs);
  }
  for (final b in j['base'] as List) {
    final inc = (b['inc'] as num).toDouble();
    final d = detrazioniBase(inc, Famiglia(kind: b['kind'], days: 365, coniuge: true, figliW: 1, altri: 1), false);
    same(d.toJson(), b['out'], 'base ${b['inc']} ${b['kind']}', errs);
    final ti = trattamentoIntegrativo(inc, irpef(inc, 2025) * 0.6,
        detrazioniBase(inc, Famiglia(kind: b['kind'], days: 365), false), Famiglia(kind: b['kind'], days: 365));
    same(ti, b['ti'], 'ti ${b['inc']} ${b['kind']}', errs);
    same([addRegPiemonte(inc, 2025), addRegPiemonte(inc, 2026)], b['pie'], 'piemonte ${b['inc']}', errs);
  }
  return errs;
}

void main(List<String> a) {
  final errs = run(jsonDecode(File(a.isEmpty ? 'test/fixtures/calc_cases.json' : a[0]).readAsStringSync()));
  stdout.writeln(errs.isEmpty ? 'tutto uguale' : '${errs.length} differenze');
  for (final e in errs.take(40)) {
    stdout.writeln(e);
  }
}
