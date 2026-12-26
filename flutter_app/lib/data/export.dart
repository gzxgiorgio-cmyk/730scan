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
      'Anno fiscale', 'Importo POS', 'Note', 'Pagato con', 'Da controllare',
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
      e.pay.isEmpty ? '' : payLabels[e.pay],
      docIssues(e).join(', '),
    ].map(q).join(';'));
  }
  return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(rows.join('\r\n'))]);
}

/// Foto da mettere nel PDF: JPEG così com'è, altrimenti pixel RGBA.
typedef PdfPhoto = ({Uint8List? jpeg, int w, int h, Uint8List? rgba});

/// Colori del PDF (componenti da 0 a 1): verde acqua dell'app, tinte chiare, grigi.
const _ink = (0.10, 0.13, 0.16);
const _muted = (0.42, 0.46, 0.50);
const _teal = (0.04, 0.48, 0.42);
const _tealLight = (0.90, 0.96, 0.95);
const _zebra = (0.965, 0.972, 0.976);
const _rule = (0.80, 0.84, 0.86);
const _white = (1.0, 1.0, 1.0);

/// Colonna di una tabella del PDF.
class _Col {
  final String title;
  final double w;
  final bool right;
  const _Col(this.title, this.w, {this.right = false});
}

/// PDF della documentazione delle spese: riepilogo in tabelle, poi una sezione per persona.
Future<Uint8List> buildReportPdf({
  required List<Expense> docs,
  required String Function(String cf) personName,
  required String contribuente,
  required String yearLabel,
  required bool totalBasis, // true: totale speso; false: importi ammessi
  required List<String> filters,
  CalcRun? calc,
  Future<PdfPhoto?> Function(Expense e)? photo,
  DateTime? now,
}) async {
  final e = exportOrder(docs);
  final a = SimplePdf();
  const o = 14.0, pw = 210.0, r = pw - o, width = r - o, bottom = 280.0;
  var c = o;
  var section = ''; // persona della pagina, per l'intestazione delle pagine successive
  final day = now ?? DateTime.now();
  final today = '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}/${day.year}';
  double j(Expense x) => totalBasis ? x.amount : x.net;
  String te(String cf) => cf.isEmpty ? 'Senza codice fiscale' : (personName(cf).isEmpty ? cf : personName(cf));
  String code(String k) => k == 'ND' ? '—' : shortCatName(k);
  String desc(String k) => _catLabel(k).replaceFirst(RegExp(r'^.*? - '), '');
  void ink((double, double, double) x) => a.color(x.$1, x.$2, x.$3);

  // intestazione delle pagine dopo la prima
  void pageHead() {
    a.font(bold: false, size: 8);
    ink(_muted);
    a.text('Documentazione spese 730 · $yearLabel', o, o + 1);
    if (section.isNotEmpty) a.text(a.fit(section, width / 2), r, o + 1, align: 'right');
    a.line(o, o + 3, r, o + 3, rgb: _rule);
    ink(_ink);
    c = o + 9;
  }

  void newPage() {
    a.addPage();
    pageHead();
  }

  // --- tabelle ------------------------------------------------------------------------------
  // [wide]: il primo testo occupa anche la seconda colonna (righe di gruppo e totali)
  void cells(List<_Col> cols, List<String> v, double y, {bool bold = false, double size = 8.5, bool wide = false}) {
    var x = o;
    a.font(bold: bold, size: size);
    for (var i = 0; i < cols.length; i++) {
      final col = cols[i];
      if (wide && i == 1) {
        x += col.w;
        continue;
      }
      final t = a.fit(v[i], (wide && i == 0 ? col.w + cols[1].w : col.w) - 3);
      if (col.right) {
        a.text(t, x + col.w - 1.5, y, align: 'right');
      } else {
        a.text(t, x + 1.5, y);
      }
      x += col.w;
    }
  }

  void tableHead(List<_Col> cols) {
    a.rect(o, c, width, 6.5, _teal, radius: 1.2);
    ink(_white);
    cells(cols, [for (final x in cols) x.title], c + 4.4, bold: true, size: 7.8);
    ink(_ink);
    c += 6.5;
  }

  // spazio per [h] mm; altrimenti pagina nuova, con l'intestazione della tabella se c'è
  void room(double h, [List<_Col>? cols]) {
    if (c + h <= bottom) return;
    newPage();
    if (cols != null) tableHead(cols);
  }

  var stripe = 0;
  void row(List<_Col> cols, List<String> v,
      {bool bold = false, (double, double, double)? fill, String? sub, bool wide = false}) {
    final h = sub == null ? 6.2 : 9.6;
    room(h, cols);
    final odd = stripe.isOdd;
    stripe++;
    final bg = fill ?? (odd ? _zebra : null);
    if (bg != null) a.rect(o, c, width, h, bg);
    ink(_ink);
    cells(cols, v, c + 4.2, bold: bold, wide: wide);
    if (sub != null) {
      // seconda riga in grigio sotto le colonne di testo, prima di quelle con gli importi
      var x = o, w = 0.0;
      for (final col in cols) {
        if (col.right) break;
        w += col.w;
      }
      x = o + cols.first.w;
      a.font(bold: false, size: 7);
      ink(_muted);
      a.text(a.fit(sub, w - cols.first.w - 3), x + 1.5, c + 7.9);
      ink(_ink);
    }
    c += h;
  }

  void totalRow(List<_Col> cols, List<String> v) {
    room(7, cols);
    a.line(o, c, r, c, rgb: _teal, w: 0.35);
    a.rect(o, c, width, 6.8, _tealLight);
    ink(_ink);
    cells(cols, v, c + 4.6, bold: true, wide: true);
    c += 6.8;
  }

  void heading(String t, {String? right}) {
    room(16);
    c += 3;
    a.font(bold: true, size: 11.5);
    ink(_teal);
    a.text(t, o, c + 4);
    if (right != null) {
      a.font(bold: false, size: 8.5);
      ink(_muted);
      a.text(right, r, c + 4, align: 'right');
    }
    ink(_ink);
    c += 7.5;
    stripe = 0;
  }

  // --- prima pagina: fascia del titolo ----------------------------------------------------------
  a.rect(0, 0, pw, 34, _teal);
  ink(_white);
  a.font(bold: true, size: 19);
  a.text('Documentazione spese 730', o, 15);
  a.font(bold: false, size: 10.5);
  a.text(a.fit('Anno d’imposta $yearLabel  ·  ${contribuente.isEmpty ? 'Contribuente' : contribuente}', width - 40), o,
      24);
  a.font(size: 8);
  a.text('Creato il $today', r, 15, align: 'right');
  a.text('con 730scan', r, 24, align: 'right');
  ink(_ink);
  c = 42;

  // riquadri con i numeri principali
  final spent = e.fold<double>(0, (s, x) => s + x.amount);
  final refunded = e.fold<double>(0, (s, x) => s + x.refunded);
  final byRegime = {'det': 0.0, 'ded': 0.0, 'none': 0.0};
  for (final x in e) {
    byRegime[_regime(x.category)] = byRegime[_regime(x.category)]! + j(x);
  }
  final tiles = [
    ('Documenti', '${e.length}'),
    ('Totale speso', '${_eur(spent)} €'),
    (totalBasis ? 'Detraibili (speso)' : 'Detraibili ammessi', '${_eur(byRegime['det']!)} €'),
    (totalBasis ? 'Deducibili (speso)' : 'Deducibili ammessi', '${_eur(byRegime['ded']!)} €'),
  ];
  const gap = 3.0;
  final tw = (width - gap * (tiles.length - 1)) / tiles.length;
  for (var i = 0; i < tiles.length; i++) {
    final x = o + i * (tw + gap);
    a.rect(x, c, tw, 17, _tealLight, radius: 2);
    a.font(bold: false, size: 7.5);
    ink(_muted);
    a.text(tiles[i].$1.toUpperCase(), x + 3.5, c + 6);
    a.font(bold: true, size: 13);
    ink(_ink);
    a.text(a.fit(tiles[i].$2, tw - 7), x + 3.5, c + 13.2);
  }
  c += 21;
  final notes = [
    if (refunded > 0) 'Rimborsi di mutue e fondi già tolti dagli importi ammessi: ${_eur(refunded)} €.',
    if (byRegime['none']! > 0) 'Da classificare (fuori dai totali del 730): ${_eur(byRegime['none']!)} €.',
    if (filters.isNotEmpty) 'Filtri: ${filters.join(', ')}.',
  ];
  a.font(bold: false, size: 8);
  ink(_muted);
  for (final t in notes) {
    a.text(a.fit(t, width), o, c + 2);
    c += 4.2;
  }
  ink(_ink);

  // --- riepilogo per rigo del quadro E --------------------------------------------------------------
  final cats = CAT_META.keys.where((k) => e.any((x) => x.category == k)).toList();
  heading('Riepilogo per rigo del quadro E');
  final rc = [
    const _Col('Rigo', 20),
    _Col('Descrizione', width - 20 - 12 - 3 * 26),
    const _Col('Doc.', 12, right: true),
    const _Col('Speso', 26, right: true),
    const _Col('Rimborsi', 26, right: true),
    const _Col('Ammesso', 26, right: true),
  ];
  tableHead(rc);
  for (final (g, title) in _groups) {
    final ks = cats.where((k) => _regime(k) == g).toList();
    if (ks.isEmpty) continue;
    final s = e.where((x) => _regime(x.category) == g).toList();
    final gr = s.fold<double>(0, (q, x) => q + x.refunded);
    row(
        rc,
        [
          title,
          '',
          '${s.length}',
          _eur(s.fold(0, (q, x) => q + x.amount)),
          gr > 0 ? _eur(gr) : '–',
          _eur(s.fold(0, (q, x) => q + j(x))),
        ],
        bold: true,
        fill: _tealLight,
        wide: true);
    stripe = 0;
    for (final k in ks) {
      final t = e.where((x) => x.category == k).toList();
      final ref = t.fold<double>(0, (q, x) => q + x.refunded);
      row(rc, [
        code(k),
        desc(k),
        '${t.length}',
        _eur(t.fold(0, (q, x) => q + x.amount)),
        ref > 0 ? _eur(ref) : '–',
        _eur(t.fold(0, (q, x) => q + j(x))),
      ]);
    }
  }
  totalRow(rc, [
    'Totale',
    '',
    '${e.length}',
    _eur(spent),
    refunded > 0 ? _eur(refunded) : '–',
    _eur(e.fold(0, (q, x) => q + j(x))),
  ]);
  if (totalBasis) {
    room(6);
    a.font(bold: false, size: 7.5);
    ink(_muted);
    a.text('La colonna «Ammesso» riporta il totale speso, come scelto nel report.', o, c + 4);
    ink(_ink);
    c += 6;
  }

  // --- riepilogo per persona -------------------------------------------------------------------------
  final people = <String>[];
  for (final x in e) {
    if (!people.contains(x.cf)) people.add(x.cf);
  }
  if (people.length > 1 || people.first.isNotEmpty) {
    heading('Riepilogo per persona');
    final pc = [
      _Col('Persona', width - 46 - 12 - 3 * 26),
      const _Col('Codice fiscale', 46),
      const _Col('Doc.', 12, right: true),
      const _Col('Detraibili', 26, right: true),
      const _Col('Deducibili', 26, right: true),
      const _Col('Totale 730', 26, right: true),
    ];
    tableHead(pc);
    var det = 0.0, ded = 0.0;
    for (final cf in people) {
      final s = e.where((x) => x.cf == cf).toList();
      double sum(String g) => s.where((x) => _regime(x.category) == g).fold(0, (q, x) => q + j(x));
      det += sum('det');
      ded += sum('ded');
      row(pc, [
        te(cf),
        cf.isEmpty ? '–' : cf,
        '${s.length}',
        sum('det') == 0 ? '–' : _eur(sum('det')),
        sum('ded') == 0 ? '–' : _eur(sum('ded')),
        _eur(sum('det') + sum('ded'))
      ]);
    }
    totalRow(pc, ['Totale', '', '${e.length}', _eur(det), _eur(ded), _eur(det + ded)]);
  }

  // --- stima del 730: solo i totali ----------------------------------------------------------------------
  final w = calc;
  if (w != null && w.has) {
    heading('Stima del 730', right: 'indicativa, da verificare con un CAF');
    room(22);
    final boxes = [
      ('IRPEF senza le spese', '${_eur(w.s.nettaSenza ?? 0)} €'),
      ('IRPEF con le spese', '${_eur(w.s.nettaCon ?? 0)} €'),
      ('Beneficio fiscale stimato', '${_eur(w.s.totale ?? 0)} €'),
    ];
    final bw = (width - gap * 2) / 3;
    for (var i = 0; i < boxes.length; i++) {
      final x = o + i * (bw + gap);
      a.rect(x, c, bw, 15, i == 2 ? _teal : _tealLight, radius: 2);
      a.font(bold: false, size: 7.5);
      ink(i == 2 ? _white : _muted);
      a.text(boxes[i].$1.toUpperCase(), x + 3.5, c + 5.5);
      a.font(bold: true, size: 12);
      ink(i == 2 ? _white : _ink);
      a.text(boxes[i].$2, x + 3.5, c + 11.8);
    }
    ink(_ink);
    c += 18;
    a.font(bold: false, size: 7.5);
    ink(_muted);
    a.text(a.fit('Reddito complessivo considerato: ${_eur(w.income)} €.', width), o, c + 2);
    ink(_ink);
    c += 5;
  }

  // --- una sezione per persona con i documenti, rigo per rigo -----------------------------------------------
  final dc = [
    const _Col('Data', 20),
    const _Col('Tipo', 32),
    _Col('Fornitore', width - 20 - 32 - 2 * 25),
    const _Col('Totale', 25, right: true),
    const _Col('Ammesso', 25, right: true),
  ];
  for (final t in people) {
    final mine = e.where((x) => x.cf == t).toList();
    section = '${te(t)}${t.isNotEmpty && personName(t).isNotEmpty ? ' · $t' : ''}';
    a.addPage();
    c = o;
    // fascia della persona
    a.rect(o, c, width, 15, _tealLight, radius: 2);
    a.rect(o, c, 1.6, 15, _teal);
    a.font(bold: true, size: 13);
    ink(_ink);
    a.text(a.fit(te(t), width - 70), o + 6, c + 6.5);
    a.font(bold: false, size: 8.5);
    ink(_muted);
    a.text(t.isNotEmpty && personName(t).isNotEmpty ? t : ' ', o + 6, c + 11.8);
    a.font(bold: true, size: 11);
    ink(_ink);
    a.text('${_eur(mine.fold(0, (q, x) => q + x.net))} €', r - 4, c + 6.5, align: 'right');
    a.font(bold: false, size: 7.5);
    ink(_muted);
    a.text('${mine.length} documenti · ammesso', r - 4, c + 11.8, align: 'right');
    ink(_ink);
    c += 19;
    for (final k in CAT_META.keys) {
      final s = mine.where((x) => x.category == k).toList();
      if (s.isEmpty) continue;
      room(30);
      heading('${code(k)}  ${desc(k)}', right: '${s.length} doc.');
      tableHead(dc);
      for (final x in s) {
        final info = [
          if (x.summary.isNotEmpty) x.summary,
          if (x.note.isNotEmpty && x.supplier.isNotEmpty) x.note,
          if (x.fiscalYear.toString() != x.date.substring(0, x.date.length < 4 ? 0 : 4)) 'competenza ${x.fiscalYear}',
          if (x.posAmount != null) 'POS ${_eur(x.posAmount!)}',
          if (x.refunded > 0) '${x.refundAll ? 'rimborsato per intero' : 'rimborsato'} ${_eur(x.refunded)}',
          if (x.notAdmitted > 0.005) 'non ammesso ${_eur(x.notAdmitted)}',
          if (x.pay == 'cont') 'pagata in contanti' else if (x.pay == 'tracc') 'pagamento tracciabile',
          if (cfWarning(x.category, x.cf) != null) 'senza codice fiscale',
        ].join(' · ');
        row(
            dc,
            [
              _it(x.date),
              docTypes[x.type] ?? x.type,
              x.supplier.isNotEmpty ? x.supplier : (x.note.isNotEmpty ? x.note : '–'),
              _eur(x.amount),
              _eur(x.net),
            ],
            sub: info.isEmpty ? null : info);
      }
      totalRow(
          dc, ['Subtotale', '', '', _eur(s.fold(0, (q, x) => q + x.amount)), _eur(s.fold(0, (q, x) => q + x.net))]);
      c += 2;
    }
  }

  // --- foto dei documenti ---------------------------------------------------------------------------------
  if (photo != null) {
    section = 'Foto dei documenti';
    for (var i = 0; i < e.length; i++) {
      final x = e[i];
      final ph = await photo(x);
      if (ph == null) continue;
      newPage();
      a.rect(o, c, width, 13, _tealLight, radius: 2);
      a.font(bold: true, size: 10);
      ink(_ink);
      a.text(
          a.fit(
              '${i + 1}/${e.length} · ${_it(x.date)} · ${x.supplier.isNotEmpty ? x.supplier : (docTypes[x.type] ?? x.type)}',
              width - 40),
          o + 3.5,
          c + 5.5);
      a.text('${_eur(x.amount)} €', r - 3.5, c + 5.5, align: 'right');
      a.font(bold: false, size: 8);
      ink(_muted);
      a.text(
          a.fit(
              [
                te(x.cf),
                code(x.category),
                if (x.supplierVat.isNotEmpty) 'P.IVA ${x.supplierVat}',
                if (x.note.isNotEmpty) x.note
              ].join(' · '),
              width - 7),
          o + 3.5,
          c + 10.3);
      ink(_ink);
      c += 16;
      final k = [width / ph.w, (bottom - c) / ph.h].reduce((u, v) => u < v ? u : v);
      final x0 = o + (width - ph.w * k) / 2;
      if (ph.jpeg != null) {
        a.jpeg(ph.jpeg!, x0, c, ph.w * k, ph.h * k);
      } else if (ph.rgba != null) {
        a.rgba(ph.w, ph.h, ph.rgba!, x0, c, ph.w * k, ph.h * k);
      }
    }
  }

  // --- piè di pagina con il numero di pagina --------------------------------------------------------------
  final n = a.pageCount;
  for (var i = 0; i < n; i++) {
    a.usePage(i);
    a.line(o, 287, r, 287, rgb: _rule);
    a.font(bold: false, size: 7.5);
    ink(_muted);
    a.text('730scan · documentazione delle spese per il modello 730', o, 291);
    a.text('Pagina ${i + 1} di $n', r, 291, align: 'right');
  }
  return a.save();
}
