import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/export/simple_pdf.dart';
import '../core/ts/ts_compare.dart';
import '../core/ts/xls.dart';
import '../core/ts/xlsx.dart';
import '../data/calc.dart';
import '../data/export.dart';
import '../data/models.dart';
import '../data/report.dart';
import '../data/store.dart';
import '../ocr/ocr_service.dart';
import 'format.dart';
import 'pick.dart';
import 'theme.dart';
import 'widgets.dart';

String _today() {
  final d = DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Esportazione del report filtrato: PDF della documentazione e CSV per Excel.
class ExportCard extends StatefulWidget {
  final Store store;
  final int year;
  final String? cf, cat;
  final bool total;
  const ExportCard({super.key, required this.store, required this.year, this.cf, this.cat, this.total = false});

  @override
  State<ExportCard> createState() => _ExportCardState();
}

class _ExportCardState extends State<ExportCard> {
  final name = TextEditingController();
  bool photos = false;
  String? busy;

  @override
  void initState() {
    super.initState();
    final dich = widget.store.people.where((p) => p.rel == 'dich').firstOrNull;
    name.text = dich?.name ?? '';
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  List<Expense> get _docs => widget.store.expenses
      .where((e) =>
          e.fiscalYear == widget.year &&
          (widget.cf == null || e.cf == widget.cf) &&
          (widget.cat == null || e.category == widget.cat))
      .toList();

  void _say(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _save(Uint8List bytes, String fileName, String mime, String done) async {
    final uri = await FilePicker.saveFile(fileName: fileName, bytes: bytes, mimeType: mime);
    if (uri != null) _say(done);
  }

  Future<void> _csv() async {
    final docs = _docs;
    if (docs.isEmpty) return _say('Nessun documento nel filtro');
    await _save(buildCsv(docs, widget.store.personName), '730_documenti_${_today()}.csv', 'text/csv', 'CSV salvato');
  }

  Future<PdfPhoto?> _photo(Expense e) async {
    final f = e.imageFile;
    if (f == null || f.isEmpty) return null;
    try {
      final bytes = await File(f).readAsBytes();
      final size = SimplePdf.jpegSize(bytes);
      // le foto JPEG non troppo grandi vanno così come sono; le altre si riducono a 1600 pixel
      if (size != null && bytes.length < 1500000) return (jpeg: bytes, w: size.$1, h: size.$2, rgba: null);
      final img = await decodeImage(bytes, maxSide: 1600);
      return (jpeg: null, w: img.width, h: img.height, rgba: img.data);
    } catch (_) {
      return null;
    }
  }

  Future<void> _pdf() async {
    final docs = _docs;
    if (docs.isEmpty) return _say('Nessun documento nel filtro');
    setState(() => busy = 'Creo il PDF…');
    try {
      final store = widget.store;
      final filters = [
        if (widget.cf != null)
          'persona: ${store.personName(widget.cf!).isEmpty ? widget.cf : store.personName(widget.cf!)}',
        if (widget.cat != null) 'rigo: ${shortCat(widget.cat!)} · ${catName(widget.cat!)}',
      ];
      final run = runCalc(store.expenses, store.people, store.profileFor(widget.year), widget.year);
      final bytes = await buildReportPdf(
        docs: docs,
        personName: store.personName,
        contribuente: name.text.trim(),
        yearLabel: '${widget.year}',
        totalBasis: widget.total,
        filters: filters,
        calc: run,
        photo: photos ? _photo : null,
      );
      if (mounted) setState(() => busy = 'Scegli dove salvarlo…');
      await _save(bytes, '730_documentazione_${_today()}.pdf', 'application/pdf', 'PDF salvato');
    } catch (e) {
      _say('PDF non riuscito: $e');
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return CardBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Kicker('Esporta il report filtrato', color: p.primary),
        const SizedBox(height: 8),
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Nome contribuente (per il PDF)')),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: photos,
          title: const Text('Includi le foto dei documenti nel PDF', style: TextStyle(fontSize: 14)),
          onChanged: (v) => setState(() => photos = v),
        ),
        if (busy != null)
          Row(children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
            Text(busy!),
          ])
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
                onPressed: _pdf, icon: const Icon(Icons.picture_as_pdf_outlined, size: 18), label: const Text('PDF')),
            OutlinedButton.icon(
                onPressed: _csv,
                icon: const Icon(Icons.table_view_outlined, size: 18),
                label: const Text('CSV per Excel')),
          ]),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------------------------

/// Controllo con il 730 precompilato: file CSV del Sistema Tessera Sanitaria o Excel del precompilato.
class TsCheckCard extends StatefulWidget {
  final Store store;
  final int year;
  const TsCheckCard({super.key, required this.store, required this.year});

  @override
  State<TsCheckCard> createState() => _TsCheckCardState();
}

class _TsCheckCardState extends State<TsCheckCard> {
  final results = <({String name, TsList? list, String? err})>[];

  /// File con lo stesso contenuto di uno già aperto: nome di quello.
  final dupOf = <TsList, String>{};

  /// Spese ritrovate per ogni persona, per capire di chi è davvero l'elenco.
  final fits = <TsList, Map<String, int>>{};

  /// Documenti dell'app da confrontare: rigo E1 della persona nell'anno.
  List<Expense> _appDocs(String cf, int year) =>
      widget.store.expenses.where((e) => e.cf == cf && e.fiscalYear == year && e.category == 'E1').toList();

  List<TsDoc> _tsDocs(List<Expense> app) =>
      [for (final e in app) TsDoc(e.id, e.date, e.amount, e.admitted, e.refunded, e.supplier, e.supplierVat)];

  /// Il file del Sistema TS non dice al suo interno di chi è (il nome del file può ingannare): si contano le
  /// spese ritrovate per ogni persona e, se il nome non ha un codice fiscale, si propone quella con più spese.
  void _guessPerson(TsList s) {
    final year = int.tryParse(s.year) ?? widget.year;
    final rows = s.rows.where((e) => e.date.startsWith(s.year)).toList();
    final n = <String, int>{
      for (final x in widget.store.people) x.cf: compareTs(rows, _tsDocs(_appDocs(x.cf, year))).pairs.length
    };
    fits[s] = n;
    if (s.cf.isNotEmpty) return;
    var best = 0;
    for (final en in n.entries) {
      if (en.value > best) {
        best = en.value;
        s.cf = en.key;
        s.cfGuessed = true;
      }
    }
  }

  /// Persona che corrisponde molto meglio di quella scelta, o null.
  String? _betterFit(TsList s) {
    final n = fits[s];
    if (n == null || s.cf.isEmpty) return null;
    final mine = n[s.cf] ?? 0;
    String? best;
    var bv = 0;
    for (final en in n.entries) {
      if (en.key != s.cf && en.value > bv) {
        bv = en.value;
        best = en.key;
      }
    }
    return best != null && bv >= 3 && bv >= 2 * mine + 1 ? best : null;
  }

  Future<void> _pick() async {
    final files = await pickAny(const ['csv', 'xls', 'xlsx'], multiple: true);
    if (files.isEmpty) return;
    final out = <({String name, TsList? list, String? err})>[];
    for (final f in files) {
      try {
        final bytes = await f.readAsBytes();
        // il tipo si riconosce dal contenuto, qualunque sia il nome del file:
        // Excel .xlsx è uno zip («PK»), Excel .xls (quello del Sistema TS) è un contenitore OLE
        final isXlsx = bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B;
        final list = isXlsx
            ? parseTsSheet(readXlsxRows(bytes), f.name)
            : isOleFile(bytes)
                ? parseTsSheet(readXlsRows(bytes), f.name)
                : parseTsCsv(utf8.decode(bytes, allowMalformed: true), f.name);
        if (list != null) _guessPerson(list);
        out.add(list == null
            ? (
                name: f.name,
                list: null,
                err: 'Questo file non sembra un elenco di spese sanitarie (non trovo le colonne «Data emissione», '
                    '«Partita IVA» e «Tipologia»).'
              )
            : (name: f.name, list: list, err: null));
      } catch (e) {
        out.add((name: f.name, list: null, err: 'Non riesco a leggere questo file ($e).'));
      }
    }
    dupOf.clear();
    final seen = <String, String>{};
    for (final r in out) {
      if (r.list == null) continue;
      final sig = tsSignature(r.list!);
      if (seen.containsKey(sig)) {
        dupOf[r.list!] = seen[sig]!;
      } else {
        seen[sig] = r.name;
      }
    }
    setState(() => results
      ..clear()
      ..addAll(out));
    if (mounted) {
      final ok = out.where((r) => r.list != null).length;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(ok == 0
              ? 'Il file scelto non è un elenco di spese sanitarie'
              : 'Confronto pronto: lo trovi nel riquadro «Controllo con il 730 precompilato»')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return CardBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Kicker('Controllo con il 730 precompilato', color: p.primary),
        const SizedBox(height: 6),
        Text(
            'Scarica dal sito dell’Agenzia delle Entrate o del Sistema Tessera Sanitaria l’elenco delle spese '
            'sanitarie (Excel .xls o CSV, una persona alla volta) o il foglio Excel del precompilato e aprilo qui: l’app trova le spese che mancano, '
            'quelle in più e gli importi diversi (rigo E1). Non viene salvato nulla.',
            style: TextStyle(color: p.muted, fontSize: 13)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(
              onPressed: _pick,
              icon: const Icon(Icons.fact_check_outlined, size: 18),
              label: const Text('Apri il file')),
          if (results.isNotEmpty)
            TextButton(
                onPressed: () => setState(() {
                      results.clear();
                      dupOf.clear();
                      fits.clear();
                    }),
                child: const Text('Cancella i risultati')),
        ]),
        for (var i = 0; i < results.length; i++) ...[const SizedBox(height: 10), _result(p, i)],
      ]),
    );
  }

  Widget _result(Palette p, int i) {
    final r = results[i];
    final store = widget.store;
    if (r.err != null) {
      return Notice('${r.name}: ${r.err}', bad: true);
    }
    final s = r.list!;
    final dup = dupOf[s];
    if (dup != null) {
      return Notice(
          '${r.name}: ha esattamente lo stesso contenuto di «$dup», quindi sono le spese di una sola persona. '
          'Il file del Sistema TS non scrive al suo interno di chi sono le spese e il nome del file può ingannare: '
          'scarica di nuovo l’elenco dell’altra persona, controllando sul sito che sia selezionata lei.',
          bad: true);
    }
    final chooser = DropdownButtonFormField<String>(
      key: ValueKey('${r.name}-${s.cf}'),
      isExpanded: true,
      initialValue: store.people.any((x) => x.cf == s.cf) ? s.cf : null,
      decoration: InputDecoration(
          labelText: 'Di chi è questo elenco?',
          helperText: s.cfGuessed
              ? 'Scelta dall’app: è la persona con più spese che corrispondono'
              : (s.cf.isNotEmpty && r.name.toUpperCase().contains(s.cf)
                  ? 'Dal codice fiscale nel nome del file'
                  : null)),
      items: [for (final x in store.people) DropdownMenuItem(value: x.cf, child: Text(x.label))],
      onChanged: (v) => setState(() {
        s.cf = v ?? '';
        s.cfGuessed = false;
      }),
    );
    final head = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${s.year} · ${r.name}', style: TextStyle(fontFamily: fontMono, fontSize: 11.5, color: p.muted)),
      chooser,
    ]);
    if (s.cf.isEmpty) return head;
    final better = _betterFit(s);
    final year = int.tryParse(s.year) ?? widget.year;
    final app = _appDocs(s.cf, year);
    final d = s.rows.where((e) => e.date.startsWith(s.year)).toList();
    final other = s.rows.where((e) => !e.date.startsWith(s.year)).toList();
    final m = compareTs(d, _tsDocs(app));
    final g = d.fold<double>(0, (a, e) => a + e.netDetr);
    final net = app.fold<double>(0, (a, e) => a + e.net);
    final lines = tsTable(m, other);
    final count = <String, int>{};
    for (final l in lines) {
      count[l.status] = (count[l.status] ?? 0) + 1;
    }
    Color col(String st) => switch (st) {
          'ok' => p.primary,
          'diff' || 'extra' => p.accent,
          'missing' => p.bad,
          _ => p.muted,
        };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      head,
      if (better != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Notice(
                'Attenzione: le spese di questo file corrispondono molto di più a ${store.personName(better)} '
                '(${fits[s]![better]} ritrovate) che a ${store.personName(s.cf)} (${fits[s]![s.cf] ?? 0}). '
                'Forse hai scaricato l’elenco della persona sbagliata.',
                bad: true),
            TextButton(
                onPressed: () => setState(() {
                      s.cf = better;
                      s.cfGuessed = false;
                    }),
                child: Text('Confronta con ${store.personName(better)}')),
          ]),
        ),
      const SizedBox(height: 6),
      SumLine('Detraibile nel precompilato', g),
      SumLine('Detraibile nell’app (importo ammesso, rigo E1)', net),
      SumLine('Differenza', net - g, color: (net - g).abs() > 0.5 ? p.accent : null),
      Text('Importi detraibili al netto dei rimborsi. Colonna «Detr.»: quello che dice il precompilato.',
          style: TextStyle(fontSize: 12, color: p.muted)),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final st in tsStatusLabels.keys)
          if ((count[st] ?? 0) > 0)
            Tag('${tsStatusSymbols[st]}  ${tsStatusLabels[st]}: ${count[st]}',
                kind: switch (st) {
                  'ok' => TagKind.cat,
                  'diff' || 'extra' => TagKind.warn,
                  'missing' => TagKind.none,
                  _ => TagKind.person,
                }),
      ]),
      const SizedBox(height: 8),
      TsTable(lines: lines, color: col),
      if ((count['missing'] ?? 0) + (count['diff'] ?? 0) + (count['extra'] ?? 0) == 0)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('Tutto corrisponde: nessuna spesa mancante e nessuna in più.'),
        ),
    ]);
  }
}

/// Tabella del controllo: una riga per documento, con importo nel precompilato, nell'app ed esito.
class TsTable extends StatelessWidget {
  final List<TsLine> lines;
  final Color Function(String) color;
  const TsTable({super.key, required this.lines, required this.color});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final mono = TextStyle(fontFamily: fontMono, fontSize: 12.5, color: p.ink);
    final small = TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w600);
    String eur(double? v) => v == null ? '—' : euro(v);
    // un importo non deve mai uscire dallo schermo: se lo spazio non basta si rimpicciolisce
    Widget fit(Widget w, {Alignment a = Alignment.centerRight}) =>
        FittedBox(fit: BoxFit.scaleDown, alignment: a, child: w);
    Widget sym(TsLine l) => Tooltip(
          message: tsStatusLabels[l.status]!,
          child: SizedBox(
            width: 28,
            child: Text(tsStatusSymbols[l.status]!,
                semanticsLabel: tsStatusLabels[l.status],
                style: TextStyle(
                    fontFamily: 'Plex',
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: color(l.status),
                    height: 1.1)),
          ),
        );
    Widget flag(TsLine l) => l.flag.isEmpty
        ? Text('—', style: TextStyle(color: p.muted))
        : Tooltip(
            message: tsDetrLabels[l.flag]!,
            child: Text(tsDetrSymbols[l.flag]!,
                semanticsLabel: tsDetrLabels[l.flag],
                style: TextStyle(
                    fontFamily: 'Plex',
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: l.flag == 'SI' ? p.primary : (l.flag == 'NO' ? p.bad : p.accent))),
          );
    Widget amount(String label, double? v) => fit(
        Text.rich(TextSpan(children: [
          TextSpan(text: '$label ', style: small),
          TextSpan(text: eur(v), style: mono.copyWith(fontSize: 12)),
        ])),
        a: Alignment.centerLeft);
    Widget supplier(TsLine l) => Text(l.supplier.isEmpty ? 'Documento' : l.supplier,
        style: const TextStyle(fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis);
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 600;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (wide)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              const SizedBox(width: 28),
              SizedBox(width: 92, child: Text('DATA', style: small)),
              Expanded(child: Text('FORNITORE', style: small)),
              SizedBox(width: 48, child: Text('DETR.', style: small, textAlign: TextAlign.center)),
              SizedBox(width: 104, child: fit(Text('PRECOMPILATO', style: small))),
              SizedBox(width: 96, child: fit(Text('APP', style: small))),
            ]),
          ),
        for (final l in lines)
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: p.line)),
              color: l.status == 'missing' ? p.bad.withValues(alpha: 0.06) : null,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: wide
                  ? Row(children: [
                      sym(l),
                      SizedBox(width: 92, child: fit(Text(isoToIt(l.date), style: mono), a: Alignment.centerLeft)),
                      Expanded(child: supplier(l)),
                      SizedBox(width: 48, child: Center(child: flag(l))),
                      SizedBox(width: 104, child: fit(Text(eur(l.ts), style: mono))),
                      SizedBox(width: 96, child: fit(Text(eur(l.app), style: mono))),
                    ])
                  : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      sym(l),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Text(isoToIt(l.date), style: mono),
                            const SizedBox(width: 8),
                            Expanded(child: supplier(l)),
                          ]),
                          const SizedBox(height: 3),
                          Row(children: [
                            Expanded(flex: 5, child: amount('prec.', l.ts)),
                            const SizedBox(width: 6),
                            Expanded(flex: 5, child: amount('app', l.app)),
                            const SizedBox(width: 6),
                            Text('detr. ', style: small),
                            flag(l),
                          ]),
                        ]),
                      ),
                    ]),
            ),
          ),
      ]);
    });
  }
}
