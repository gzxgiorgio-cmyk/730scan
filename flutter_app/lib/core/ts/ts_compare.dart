// Controllo con il 730 precompilato: elenco delle spese sanitarie del Sistema Tessera Sanitaria (CSV) o
// del precompilato (Excel), confrontato con i documenti dell'app. Traduzione delle funzioni della web app.
import '../parse/js_compat.dart';

class TsItem {
  final String type;
  final double amount;
  final String detr;
  const TsItem(this.type, this.amount, this.detr);
}

class TsRow {
  final String date, datePay, numero, tipoSogg, name, vat;
  double total;
  String detr;
  final List<TsItem> items = [];
  double detrAmount = 0;

  /// Rimborso indicato nel file (assicurazione, fondo): la parte detraibile vera è [netDetr].
  double refund = 0;
  String types = '';

  /// Detraibile al netto dei rimborsi: è il dato che si confronta con l'importo ammesso nell'app.
  double get netDetr => detrAmount - refund > 0 ? round2(detrAmount - refund) : 0;
  TsRow(this.date, this.datePay, this.numero, this.tipoSogg, this.name, this.vat, this.total, this.detr);
}

class TsList {
  String cf;

  /// Vero se la persona non è scritta nel file ed è stata scelta dall'app (quella con più spese corrispondenti).
  bool cfGuessed = false;
  final String year;
  final List<TsRow> rows;
  final String fileName;
  TsList(this.cf, this.year, this.rows, this.fileName);
}

final _cfRe = RegExp(r'[A-Z]{6}\d{2}[A-EHLMPRST]\d{2}[A-Z]\d{3}[A-Z]', caseSensitive: false);

String _mostYear(List<TsRow> rows) {
  final c = <String, int>{};
  for (final e in rows) {
    final t = e.datePay.length >= 4 ? e.datePay.substring(0, 4) : '';
    c[t] = (c[t] ?? 0) + 1;
  }
  final keys = c.keys.toList();
  stableSort<String>(keys, (a, b) => c[b]! - c[a]!);
  return keys.isEmpty ? '' : keys.first;
}

// FV farmaco veterinario, SV spese veterinarie (così nel CSV del Sistema TS): rigo E8 codice 29, non E1
bool _vet(String type) => RegExp(r'^[FS]V\b', caseSensitive: false).hasMatch(type.trim());

void _finish(TsRow e, {bool sheet = false}) {
  if (!(e.total >= 0)) e.total = round2(e.items.fold<double>(0, (s, t) => s + t.amount));
  // le spese veterinarie (FV) vanno al rigo E8 codice 29, non al rigo E1 che si confronta
  final det = e.items
      .where((t) => !_vet(t.type) && (sheet ? t.detr == 'SI' : RegExp(r'^SI$', caseSensitive: false).hasMatch(t.detr)));
  final sum = det.fold<double>(0, (s, t) => s + t.amount);
  e.detrAmount = round2(sheet ? (sum < 0 ? 0 : sum) : sum);
  if (sheet) {
    e.detr = e.detrAmount <= 0
        ? 'NO'
        : e.items.any((t) => t.detr == 'NO' || _vet(t.type))
            ? 'Parzialmente'
            : 'SI';
  }
  final ts = <String>[];
  for (final t in e.items) {
    final s = t.type.replaceFirst(RegExp(r'\s*-.*$'), '');
    if (!ts.contains(s)) ts.add(s);
  }
  e.types = ts.join(', ');
}

/// CSV scaricato dal Sistema Tessera Sanitaria. Null se non è quel tipo di file.
TsList? parseTsCsv(String text, String fileName) {
  double num(String? e) {
    final s = (e ?? '').replaceAll("'", '').trim();
    return s.isEmpty ? double.nan : (double.tryParse(s.replaceAll('.', '').replaceFirst(',', '.')) ?? double.nan);
  }

  String clean(String? e) => (e ?? '').replaceAll(RegExp(r"^'+|'+$"), '').trim();
  String date(String? e) {
    final m = RegExp(r'^(\d{2})-(\d{2})-(\d{4})$').firstMatch(clean(e));
    return m == null ? '' : '${m[3]}-${m[2]}-${m[1]}';
  }

  final lines = text.replaceFirst('﻿', '').split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).toList();
  if (lines.isEmpty ||
      !RegExp('Data emissione', caseSensitive: false).hasMatch(lines[0]) ||
      !RegExp('Tipo spesa', caseSensitive: false).hasMatch(lines[0])) {
    return null;
  }
  final rows = <TsRow>[];
  TsRow? cur;
  String at(List<String> t, int i) => i < t.length ? t[i] : '';
  for (final l in lines.skip(1)) {
    final t = l.split(';');
    if (at(t, 0).isNotEmpty && date(at(t, 0)).isNotEmpty) {
      cur = TsRow(
        date(at(t, 0)),
        date(at(t, 1)).isNotEmpty ? date(at(t, 1)) : date(at(t, 0)),
        clean(at(t, 2)),
        clean(at(t, 3)),
        clean(at(t, 4)),
        clean(at(t, 5)).replaceAll(RegExp(r'\D'), ''),
        num(at(t, 9)),
        clean(at(t, 10)),
      );
      if (RegExp(r'^SI$', caseSensitive: false).hasMatch(clean(at(t, 12)))) {
        final rb = num(at(t, 14));
        if (!rb.isNaN && rb > 0) cur.refund = rb;
      }
      rows.add(cur);
    } else if (cur != null && at(t, 6).isNotEmpty) {
      final v = num(at(t, 7));
      cur.items.add(TsItem(clean(at(t, 6)), v.isNaN || v == 0 ? 0 : v, clean(at(t, 8))));
    }
  }
  for (final e in rows) {
    _finish(e);
  }
  final cf = _cfRe.firstMatch(fileName)?[0]?.toUpperCase() ?? '';
  return TsList(cf, _mostYear(rows), rows, fileName);
}

/// Foglio Excel del 730 precompilato (righe già lette). Null se non è quel tipo di file.
TsList? parseTsSheet(List<List<Object>> sheet, String fileName) {
  final a = sheet.indexWhere((r) =>
      r.any((e) => RegExp(r'^Data emissione', caseSensitive: false).hasMatch('$e')) &&
      r.any((e) => RegExp('Partita IVA', caseSensitive: false).hasMatch('$e')));
  if (a < 0) return null;
  final head = sheet[a].map((e) => '$e'.trim()).toList();
  int col(RegExp re, [int from = 0]) {
    for (var i = from; i < head.length; i++) {
      if (re.hasMatch(head[i])) return i;
    }
    return -1;
  }

  RegExp re(String s) => RegExp(s, caseSensitive: false);
  final n = col(re(r'^Data emissione')),
      r = col(re(r'^Data pagamento')),
      s = col(re(r'^Numero')),
      l = col(re(r'^Denominazione')),
      c = col(re(r'^Partita IVA')),
      d = col(re(r'^Totale Importo'));
  final u = col(re(r'^Tipologia'), d + 1), p = col(re(r'^Importo pagato')), m = col(re(r'^Rimborsi'));
  if (n < 0 || c < 0 || u < 0 || p < 0) return null;
  Object cell(List<Object> row, int i) => i >= 0 && i < row.length ? row[i] : '';
  double f(Object e) {
    if (e is double) return e;
    final t = '$e'.trim();
    return t.isEmpty ? double.nan : (double.tryParse(t.replaceAll('.', '').replaceFirst(',', '.')) ?? double.nan);
  }

  String g(Object e) {
    final mm = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch('$e'.trim());
    return mm == null ? '' : '${mm[3]}-${mm[2]}-${mm[1]}';
  }

  final rows = <TsRow>[];
  TsRow? b;
  for (final e in sheet.skip(a + 1)) {
    if (g(cell(e, n)).isNotEmpty) {
      b = TsRow(
        g(cell(e, n)),
        g(cell(e, r)).isNotEmpty ? g(cell(e, r)) : g(cell(e, n)),
        '${cell(e, s)}'.trim(),
        '',
        '${cell(e, l)}'.replaceAll(RegExp(r'\s+'), ' ').trim(),
        '${cell(e, c)}'.replaceAll(RegExp(r'\D'), ''),
        f(cell(e, d)),
        'SI',
      );
      rows.add(b);
    }
    if (b != null && '${cell(e, u)}'.trim().isNotEmpty) {
      final rimb = m >= 0 ? f(cell(e, m)) : 0.0;
      final t = (rimb.isNaN || rimb == 0) ? 0.0 : rimb;
      final ty = '${cell(e, u)}'.trim();
      final paid = f(cell(e, p));
      b.items.add(TsItem(
          ty, round2((paid.isNaN ? 0 : paid) - t), RegExp(r'^AA\b', caseSensitive: false).hasMatch(ty) ? 'NO' : 'SI'));
    }
  }
  if (rows.isEmpty) return null;
  for (final e in rows) {
    _finish(e, sheet: true);
  }
  final cf = _cfRe.firstMatch(fileName)?[0]?.toUpperCase() ?? '';
  return TsList(cf, _mostYear(rows), rows, fileName);
}

/// Nome breve del fornitore (senza indirizzo).
String tsShortName(String e) => e
    .replaceFirst(RegExp(r'\s{2,}.*$'), '')
    .replaceFirst(
        RegExp(r'\s+(VIA|V\.LE|VIALE|CORSO|C\.SO|PIAZZA|P\.ZZA|LARGO|STRADA|LOC\.?|FRAZ\.?)\s.*$',
            caseSensitive: false),
        '')
    .trim();

/// Un documento dell'app per il confronto.
class TsDoc {
  final String id, date, supplier, supplierVat;
  final double amount, deductible, refund;
  const TsDoc(this.id, this.date, this.amount, this.deductible, this.refund, this.supplier, this.supplierVat);
}

class TsPair {
  final TsRow r;
  final TsDoc d;
  final String kind; // ok, ins (rimborsato o ammesso parziale), diff (importo diverso)
  const TsPair(this.r, this.d, this.kind);
}

class TsResult {
  final List<TsPair> pairs;
  final List<TsRow> missing, notDed;
  final List<TsDoc> extra;
  const TsResult(this.pairs, this.missing, this.extra, this.notDed);
}

TsResult compareTs(List<TsRow> e, List<TsDoc> t) {
  double days(String x, String y) {
    final a = DateTime.tryParse('${x}T12:00:00Z'), b = DateTime.tryParse('${y}T12:00:00Z');
    if (a == null || b == null) return double.nan;
    return (a.difference(b).inMilliseconds / 864e5).abs();
  }

  final used = <String>{};
  final pairs = <TsPair>[];
  bool near(double x, double y) => (x - y).abs() < 0.015;
  const stop = {
    'SRL', 'SPA', 'SNC', 'SAS', 'DOTT', 'DOTTSSA', 'DR', 'DRSSA', 'VIA',
    'CORSO', 'STUDIO', 'CENTRO', 'MEDICO', //
    'FARMACIA', 'DELLA', 'DELLE', 'DEGLI', 'DEI', 'DEL', 'DI', 'E', 'LA', 'IL',
  };
  List<String> words(String x) => x
      .toUpperCase()
      .replaceAll(RegExp(r'[^A-Z0-9À-Ù ]'), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.length >= 4 && !stop.contains(w) && !RegExp(r'^\d+$').hasMatch(w))
      .toList();
  final l = e.where((x) => x.detrAmount > 0).toList();
  final matched = <TsRow>{};
  void pass(bool Function(TsRow, TsDoc, double) ok, String kind) {
    for (final r in l) {
      if (matched.contains(r)) continue;
      TsDoc? best;
      var score = 1e9;
      for (final d in t) {
        if (used.contains(d.id)) continue;
        final o = [days(r.datePay, d.date), days(r.date, d.date)].reduce((a, b) => a < b ? a : b);
        if (o.isNaN || !ok(r, d, o)) continue;
        final s = 100 *
                [(d.amount - r.total).abs(), (d.amount - r.detrAmount).abs(), (d.deductible - r.detrAmount).abs()]
                    .reduce((a, b) => a < b ? a : b) +
            o;
        if (s < score) {
          best = d;
          score = s;
        }
      }
      if (best != null) {
        used.add(best.id);
        matched.add(r);
        pairs.add(TsPair(r, best,
            kind == 'sup' ? (best.refund > 0.005 || best.deductible < best.amount - 0.015 ? 'ins' : 'diff') : kind));
      }
    }
  }

  pass(
      (r, d, o) =>
          o <= 10 &&
          (near(d.amount, r.total) ||
              near(d.amount, r.detrAmount) ||
              near(d.deductible, r.detrAmount) ||
              near(d.deductible, r.total) ||
              near(d.amount > d.deductible ? d.amount : d.deductible, r.detrAmount)),
      'ok');
  pass((r, d, o) {
    if (o > 3) return false;
    if (r.vat.isNotEmpty && d.supplierVat.isNotEmpty && d.supplierVat.replaceAll(RegExp(r'\D'), '') == r.vat) {
      return true;
    }
    final a = words(tsShortName(r.name)).toSet();
    return words(d.supplier).any(a.contains);
  }, 'sup');
  return TsResult(
    pairs,
    l.where((r) => !matched.contains(r)).toList(),
    t.where((d) => !used.contains(d.id)).toList(),
    e.where((r) => r.detrAmount <= 0).toList(),
  );
}

/// Impronta del contenuto: due file uguali (stesse spese) hanno la stessa impronta, qualunque sia il nome.
String tsSignature(TsList s) =>
    [for (final r in s.rows) '${r.date}|${r.numero}|${r.vat}|${r.total.toStringAsFixed(2)}'].join(';');

/// Una riga della tabella finale del controllo: un documento del precompilato, dell'app o di entrambi.
class TsLine {
  final String date, supplier;
  final double? ts, app;

  /// ok (detraibile uguale), diff, missing (manca nell'app), extra (solo nell'app),
  /// out (fuori dal rigo E1: non detraibile o veterinaria), year (altro anno)
  final String status;

  /// Colonna «Detraibile» del precompilato: SI, PARZ, NO, o vuoto per i documenti solo nell'app.
  final String flag;
  final String? docId;
  const TsLine(this.date, this.supplier, this.ts, this.app, this.status, {this.flag = '', this.docId});
}

const tsStatusLabels = {
  'ok': 'Corrisponde',
  'diff': 'Importo diverso',
  'missing': 'Manca nell\u2019app',
  'extra': 'Manca nel precompilato',
  'out': 'Fuori dal rigo E1',
  'year': 'Altro anno',
};

/// Simbolo di ogni esito, per leggere la tabella a colpo d'occhio (la legenda usa [tsStatusLabels]).
const tsStatusSymbols = {
  'ok': '✓',
  'diff': '≠',
  'missing': '×',
  'extra': '+',
  'out': '–',
  'year': '→',
};

/// Simboli della colonna «Detraibile» del precompilato.
// solo simboli presenti nei caratteri dell'app (✓ × ½): altri apparirebbero come quadratini
const tsDetrSymbols = {'SI': '✓', 'PARZ': '½', 'NO': '×'};
const tsDetrLabels = {'SI': 'Detraibile', 'PARZ': 'Detraibile in parte', 'NO': 'Non detraibile'};

String tsFlag(TsRow r) {
  final d = r.detr.trim().toUpperCase();
  if (d.startsWith('PARZ')) return 'PARZ';
  if (d.startsWith('NO')) return 'NO';
  return d.startsWith('SI') ? 'SI' : (r.detrAmount > 0 ? 'SI' : 'NO');
}

/// Importo ammesso nell'app al netto dei rimborsi.
double tsDocNet(TsDoc d) => d.deductible - d.refund > 0 ? round2(d.deductible - d.refund) : 0;

/// Tutte le righe del confronto in ordine di data. Gli importi sono quelli detraibili, al netto dei rimborsi:
/// nel precompilato la parte detraibile, nell'app l'importo ammesso. Corrisponde solo se coincidono.
List<TsLine> tsTable(TsResult m, List<TsRow> otherYear) {
  final out = <TsLine>[
    for (final x in m.pairs)
      TsLine(x.d.date, x.d.supplier.isNotEmpty ? x.d.supplier : tsShortName(x.r.name), x.r.netDetr, tsDocNet(x.d),
          (x.r.netDetr - tsDocNet(x.d)).abs() < 0.015 ? 'ok' : 'diff',
          flag: tsFlag(x.r), docId: x.d.id),
    for (final r in m.missing) TsLine(r.datePay, tsShortName(r.name), r.netDetr, null, 'missing', flag: tsFlag(r)),
    for (final d in m.extra) TsLine(d.date, d.supplier, null, tsDocNet(d), 'extra', docId: d.id),
    for (final r in m.notDed) TsLine(r.datePay, tsShortName(r.name), r.netDetr, null, 'out', flag: tsFlag(r)),
    for (final r in otherYear) TsLine(r.date, tsShortName(r.name), r.netDetr, null, 'year', flag: tsFlag(r)),
  ];
  stableSort<TsLine>(out, (a, b) => a.date.compareTo(b.date));
  return out;
}
