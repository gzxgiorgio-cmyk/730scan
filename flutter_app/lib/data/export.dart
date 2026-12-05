// Esportazione del report come nella web app: CSV per Excel e PDF della documentazione delle spese.
import 'dart:convert';
import 'dart:typed_data';

import '../core/export/simple_pdf.dart';
import '../core/parse/js_compat.dart';
import '../core/parse/rules.g.dart' show CAT_META;
import 'calc.dart';
import 'models.dart';

String _eur(double v) {
  final t = jsRound(100 * v) / 100;
  final p = t.abs().toStringAsFixed(2).split('.');
  return '${t < 0 ? '−' : ''}${p[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')},${p[1]}';
}

String _it(String iso) => iso.length == 10 ? '${iso.substring(8)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}' : '-';

String _regime(String cat) => CAT_META[cat]?.regime ?? 'none';
String _catLabel(String cat) => CAT_META[cat]?.label ?? cat;
const _regimeLabel = {'det': 'Detraibile', 'ded': 'Deducibile', 'none': 'Da classificare'};
const _groups = [('det', 'Spese detraibili'), ('ded', 'Oneri deducibili'), ('none', 'Da classificare')];

/// Importo ammesso al netto dei rimborsi (come Q della web app).
double netOf(Expense e) => e.net;

/// Ordine dei documenti nei file: persona, rigo, anno, data, inserimento.
List<Expense> exportOrder(Iterable<Expense> docs) {
  final cats = CAT_META.keys.toList();
  final l = [...docs];
  stableSort<Expense>(l, (a, b) {
    final c = (a.cf.isEmpty ? '~' : a.cf).compareTo(b.cf.isEmpty ? '~' : b.cf);
    if (c != 0) return c;
    final k = cats.indexOf(a.category) - cats.indexOf(b.category);
    if (k != 0) return k;
    final y = a.fiscalYear.compareTo(b.fiscalYear);
    if (y != 0) return y;
    final d = a.date.compareTo(b.date);
    if (d != 0) return d;
    return a.createdAt.compareTo(b.createdAt);
  });
  return l;
}

/// CSV con il punto e virgola (Excel in italiano), con BOM per le lettere accentate.
Uint8List buildCsv(List<Expense> docs, String Function(String cf) personName) {
  String q(Object? v) => '"${'${v ?? ''}'.replaceAll('"', '""')}"';
  final rows = <String>[
    [
      'Data', 'Codice fiscale', 'Persona', 'Tipologia', 'Fornitore',
      'P.IVA fornitore', 'Sunto', 'Rigo', 'Regime', //
      'Totale', 'Importo ammesso', 'Rimborsato', 'Importo netto', 'Non ammesso',
      'Anno fiscale', 'Importo POS', 'Note',
    ].map(q).join(';'),
  ];
  for (final e in exportOrder(docs)) {
    rows.add([
      _it(e.date),
      e.cf,
      personName(e.cf),
      docTypes[e.type] ?? e.type,
      e.supplier,
      e.supplierVat,
      e.summary,
      _catLabel(e.category),
      _regimeLabel[_regime(e.category)],
      _eur(e.amount),
      _eur(e.admitted),
      _eur(e.refunded),
      _eur(e.net),
      _eur(e.notAdmitted),
      e.fiscalYear,
      e.posAmount == null ? '' : _eur(e.posAmount!),
      e.note,
    ].map(q).join(';'));
  }
  return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(rows.join('\r\n'))]);
}

/// Foto da mettere nel PDF: JPEG così com'è, altrimenti pixel RGBA.
typedef PdfPhoto = ({Uint8List? jpeg, int w, int h, Uint8List? rgba});

/// PDF della documentazione delle spese, con la stessa impaginazione della web app.
Future<Uint8List> buildReportPdf({
  required List<Expense> docs,
  required String Function(String cf) personName,
  required String contribuente,
  required String yearLabel,
  required bool totalBasis, // true: totale speso; false: importi ammessi
  required List<String> filters,
  CalcRun? calc,
  Future<PdfPhoto?> Function(Expense e)? photo,
}) async {
  final e = exportOrder(docs);
  final a = SimplePdf();
  const o = 14.0, n = 210.0, r = n - o;
  var c = o;
  double j(Expense x) => totalBasis ? x.amount : x.net;
  String te(String cf) => cf.isEmpty ? 'Senza codice fiscale' : (personName(cf).isEmpty ? cf : personName(cf));
  void p(double h) {
    if (c + h > 285) {
      a.addPage();
      c = o;
    }
  }

  a.font(bold: true, size: 17);
  a.text('Documentazione spese 730 - $yearLabel', o, c + 4);
  c += 12;
  a.font(bold: false, size: 10);
  final spent = e.fold<double>(0, (s, x) => s + x.amount);
  final refunded = e.fold<double>(0, (s, x) => s + x.refunded);
  a.text('Contribuente: ${contribuente.isEmpty ? 'Contribuente' : contribuente}', o, c);
  c += 5;
  final h = {'det': 0.0, 'ded': 0.0, 'none': 0.0};
  for (final x in e) {
    h[_regime(x.category)] = h[_regime(x.category)]! + j(x);
  }
  a.text('Documenti: ${e.length}   Totale speso: ${_eur(spent)} EUR', o, c);
  c += 5;
  a.text(
      'Spese detraibili: ${_eur(h['det']!)} EUR   Oneri deducibili: ${_eur(h['ded']!)} EUR   Da classificare: '
      '${_eur(h['none']!)} EUR',
      o,
      c);
  c += 5;
  if (refunded > 0) {
    a.text('Rimborsato da mutue/fondi (già detratto dagli importi): ${_eur(refunded)} EUR', o, c);
    c += 5;
  }
  a.text(
      'Il riepilogo per persona e rigo del 730 riporta '
      '${totalBasis ? 'il totale speso.' : 'gli importi ammessi (detraibili o deducibili).'}',
      o,
      c);
  c += 5;
  if (filters.isNotEmpty) {
    a.text('Filtri: ${filters.join(', ')}', o, c);
    c += 5;
  }
  c += 4;
  // persona × rigo
  final cats = CAT_META.keys.where((k) => e.any((x) => x.category == k && _regime(k) != 'none')).toList();
  final rowsByCf = <String, Map<String, double>>{};
  for (final x in e.where((x) => _regime(x.category) != 'none')) {
    final m = rowsByCf.putIfAbsent(x.cf, () => {});
    m[x.category] = (m[x.category] ?? 0) + j(x);
  }
  final keys = rowsByCf.keys.toList()
    ..sort((x, y) => rowsByCf[y]!
        .values
        .fold<double>(0, (s, v) => s + v)
        .compareTo(rowsByCf[x]!.values.fold<double>(0, (s, v) => s + v)));
  a.font(bold: true, size: 11);
  a.text('Persona per rigo del 730', o, c);
  c += 6;
  if (cats.isNotEmpty) {
    const nameW = 40.0;
    final colW = (r - o - nameW - 22) / cats.length;
    a.font(size: 8);
    a.text('Persona', o, c);
    for (var i = 0; i < cats.length; i++) {
      a.text(shortCatName(cats[i]), o + nameW + colW * (i + 1) - 1, c, align: 'right');
    }
    a.text('Totale', r, c, align: 'right');
    c += 2;
    a.line(o, c, r, c);
    c += 5;
    a.font(bold: false);
    final colTot = <String, double>{};
    var total = 0.0;
    for (final k in keys) {
      p(7);
      a.text(a.fit(te(k), nameW - 2), o, c);
      var sum = 0.0;
      for (var i = 0; i < cats.length; i++) {
        final v = rowsByCf[k]![cats[i]];
        a.text(v == null ? '-' : _eur(v), o + nameW + colW * (i + 1) - 1, c, align: 'right');
        sum += v ?? 0;
        colTot[cats[i]] = (colTot[cats[i]] ?? 0) + (v ?? 0);
      }
      total += sum;
      a.text(_eur(sum), r, c, align: 'right');
      c += 6;
    }
    a.line(o, c - 3, r, c - 3);
    a.font(bold: true);
    a.text('Totale', o, c);
    for (var i = 0; i < cats.length; i++) {
      a.text(_eur(colTot[cats[i]] ?? 0), o + nameW + colW * (i + 1) - 1, c, align: 'right');
    }
    a.text(_eur(total), r, c, align: 'right');
    c += 6;
    a.font(bold: false, size: 7.5);
    a.gray(0.43);
    for (final k in cats) {
      p(4);
      a.text('${shortCatName(k)} = ${_catLabel(k).replaceFirst(RegExp(r'^.*? - '), '')}', o, c);
      c += 3.6;
    }
    a.gray(0);
    c += 5;
  } else {
    a.font(bold: false);
    a.text('Nessun documento con un rigo del 730 assegnato.', o, c);
    c += 8;
  }
  // per rigo del quadro E
  p(12);
  a.font(bold: true, size: 11);
  a.text('Per rigo del quadro E', o, c);
  c += 6;
  a.font(size: 10);
  for (final (g, title) in _groups) {
    final s = e.where((x) => _regime(x.category) == g).toList();
    if (s.isEmpty) continue;
    final ks = CAT_META.keys.where((k) => s.any((x) => x.category == k)).toList();
    p(12);
    a.font(bold: true);
    a.text(title, o, c);
    a.text(_eur(s.fold<double>(0, (t, x) => t + j(x))), r, c, align: 'right');
    c += 5.5;
    a.font(bold: false);
    for (final k in ks) {
      p(10);
      final t = s.where((x) => x.category == k).toList();
      final adm = t.fold<double>(0, (q, x) => q + x.admitted);
      final ref = t.fold<double>(0, (q, x) => q + x.refunded);
      a.text(a.fit(_catLabel(k), r - o - 32), o + 3, c);
      a.text(_eur(t.fold<double>(0, (q, x) => q + j(x))), r, c, align: 'right');
      c += 4.5;
      a.font(size: 7.5);
      a.gray(0.43);
      a.text('ammesso ${_eur(adm)} - rimborsato ${_eur(ref)} = netto ${_eur(adm - ref)}  (${t.length} doc.)', o + 3, c);
      a.gray(0);
      a.font(size: 10);
      c += 5;
    }
    c += 2;
  }
  // simulazione
  final w = calc;
  if (w != null && w.has) {
    p(40);
    a.font(bold: true, size: 11);
    a.text('Simulazione 730 (stima indicativa)', o, c);
    c += 6;
    a.font(bold: false, size: 9);
    a.text(
        'Reddito complessivo ipotizzato: ${_eur(w.income)} EUR'
        '${w.parts.fabm != 0 ? ' (di cui prima casa dedotta ${_eur(w.parts.fabm)})' : ''}',
        o,
        c);
    c += 5;
    for (final x in w.s.rows) {
      p(5);
      a.text(
          a.fit(
              '${x.label ?? shortCatName(x.cat)} - '
              '${x.ded ? 'deduzione' : '${(100 * x.rate).toStringAsFixed(0)}%${x.tenth ? ' in 10 anni' : ''}'}',
              90),
          o + 3,
          c);
      a.text('base ${_eur(x.base)}', o + 100, c, align: 'right');
      a.text(x.beneficio == null ? '-' : _eur(x.beneficio!), r, c, align: 'right');
      c += 4.6;
    }
    c += 2;
    p(16);
    a.text(
        'Detrazioni 19-30%: ${_eur(w.s.det19)}   Edilizie (1/10): ${_eur(w.s.detEdil)}   Deduzioni: minore IRPEF '
        '${_eur(w.s.risparmioDed ?? 0)}',
        o,
        c);
    c += 5;
    a.font(bold: true);
    a.text('Beneficio fiscale stimato: ${_eur(w.s.totale ?? 0)} EUR', o, c);
    c += 5;
    a.font(bold: false, size: 7.5);
    a.gray(0.43);
    final b = w.s.base!;
    a.text(
        a.fit(
            'Stima indicativa: detrazioni di base ${_eur(b.totale)} (lavoro ${_eur(b.lavoro)}, coniuge '
            '${_eur(b.coniuge)}, figli ${_eur(b.figli)}, altri ${_eur(b.altri)}); IRPEF netta '
            '${_eur(w.s.nettaSenza ?? 0)} -> ${_eur(w.s.nettaCon ?? 0)}. Verifica con un CAF.',
            r - o),
        o,
        c);
    a.gray(0);
    a.font(size: 10);
    c += 8;
  }
  // una pagina per persona con i documenti per rigo
  final people = <String>[];
  for (final x in e) {
    if (!people.contains(x.cf)) people.add(x.cf);
  }
  for (final t in people) {
    a.addPage();
    c = o;
    a.font(bold: true, size: 13);
    a.text('${te(t)}${t.isNotEmpty && personName(t).isNotEmpty ? '  $t' : ''}', o, c + 3);
    c += 10;
    for (final k in CAT_META.keys) {
      final s = e.where((x) => x.cf == t && x.category == k).toList();
      if (s.isEmpty) continue;
      p(16);
      a.font(bold: true, size: 10);
      a.text(a.fit(_catLabel(k), 110), o, c);
      a.text('Totale', r - 30, c, align: 'right');
      a.text('Ammesso', r, c, align: 'right');
      c += 5;
      a.font(bold: false, size: 9);
      for (final x in s) {
        p(5.5);
        a.text(_it(x.date), o + 2, c);
        a.text(a.fit(docTypes[x.type] ?? x.type, 50), o + 26, c);
        a.text(a.fit(x.supplier.isNotEmpty ? x.supplier : x.note, 46), o + 78, c);
        a.text(_eur(x.amount), r - 30, c, align: 'right');
        a.text(_eur(x.net), r, c, align: 'right');
        c += 5;
        final info = [
          'competenza ${x.fiscalYear}',
          if (x.summary.isNotEmpty) x.summary,
          if (x.posAmount != null) 'POS ${_eur(x.posAmount!)}',
          if (x.refunded > 0) '${x.refundAll ? 'rimborsato per intero ' : 'rimborsato '}${_eur(x.refunded)}',
        ].join(' - ');
        p(5);
        a.font(size: 7.5);
        a.gray(0.43);
        a.text(a.fit(info, r - o - 40), o + 26, c - 0.5);
        a.gray(0);
        a.font(size: 9);
        c += 4;
      }
      a.font(bold: true);
      a.text('Subtotale', o + 2, c);
      a.text(_eur(s.fold<double>(0, (q, x) => q + x.amount)), r - 30, c, align: 'right');
      a.text(_eur(s.fold<double>(0, (q, x) => q + x.net)), r, c, align: 'right');
      c += 8;
      a.font(bold: false);
    }
  }
  // foto dei documenti
  if (photo != null) {
    for (var i = 0; i < e.length; i++) {
      final x = e[i];
      final ph = await photo(x);
      if (ph == null) continue;
      a.addPage();
      c = o;
      a.font(bold: true, size: 11);
      a.text(
          a.fit(
              'Documento ${i + 1} di ${e.length} - ${_it(x.date)} - ${docTypes[x.type] ?? x.type} - '
              '${_eur(x.amount)} EUR',
              r - o),
          o,
          c + 3);
      c += 6;
      if (x.supplier.isNotEmpty) {
        a.font(bold: false, size: 9);
        a.text(a.fit('Fornitore: ${x.supplier}${x.supplierVat.isNotEmpty ? ' - P.IVA ${x.supplierVat}' : ''}', r - o),
            o, c + 3);
        c += 5;
      }
      a.font(bold: false, size: 9);
      a.text(a.fit('${te(x.cf)}${x.note.isNotEmpty ? ' - ${x.note}' : ''}', r - o), o, c + 3);
      c += 8;
      final k = [(n - 2 * o) / ph.w, (297 - c - o) / ph.h].reduce((u, v) => u < v ? u : v);
      if (ph.jpeg != null) {
        a.jpeg(ph.jpeg!, o, c, ph.w * k, ph.h * k);
      } else if (ph.rgba != null) {
        a.rgba(ph.w, ph.h, ph.rgba!, o, c, ph.w * k, ph.h * k);
      }
    }
  }
  return a.save();
}
