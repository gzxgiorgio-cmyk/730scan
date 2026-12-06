import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/export/simple_pdf.dart';
import '../core/ts/ts_compare.dart';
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

  Future<void> _pick() async {
    final files = await pickAny(const ['csv', 'xlsx'], multiple: true);
    if (files.isEmpty) return;
    final out = <({String name, TsList? list, String? err})>[];
    for (final f in files) {
      try {
        final bytes = await f.readAsBytes();
        // Excel (.xlsx) è uno zip: comincia con "PK", qualunque sia il nome del file
        final isXlsx = bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B;
        final list = isXlsx
            ? parseTsSheet(readXlsxRows(bytes), f.name)
            : parseTsCsv(utf8.decode(bytes, allowMalformed: true), f.name);
        out.add(list == null
            ? (
                name: f.name,
                list: null,
                err: 'Questo file non sembra un elenco di spese sanitarie (non trovo le colonne «Data emissione», '
                    '«Partita IVA» e «Tipologia»).'
              )
            : (name: f.name, list: list, err: null));
      } catch (_) {
        out.add((name: f.name, list: null, err: 'Non riesco a leggere questo file.'));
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
            'sanitarie (CSV) o il foglio Excel del precompilato e aprilo qui: l’app trova le spese che mancano, '
            'quelle in più e gli importi diversi (rigo E1). Non viene salvato nulla.',
            style: TextStyle(color: p.muted, fontSize: 13)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(
              onPressed: _pick,
              icon: const Icon(Icons.fact_check_outlined, size: 18),
              label: const Text('Apri il file')),
          if (results.isNotEmpty)
            TextButton(onPressed: () => setState(results.clear), child: const Text('Cancella i risultati')),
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
    final head = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(s.cf.isEmpty ? 'Persona non riconosciuta' : (store.personName(s.cf).isEmpty ? s.cf : store.personName(s.cf)),
          style: const TextStyle(fontWeight: FontWeight.w600)),
      Text('${s.cf} · ${s.year} · ${r.name}', style: TextStyle(fontFamily: fontMono, fontSize: 11.5, color: p.muted)),
    ]);
    if (s.cf.isEmpty) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        head,
        DropdownButtonFormField<String>(
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Di chi è questo elenco?'),
          items: [for (final x in store.people) DropdownMenuItem(value: x.cf, child: Text(x.label))],
          onChanged: (v) => setState(() => s.cf = v ?? ''),
        ),
      ]);
    }
    final year = int.tryParse(s.year) ?? widget.year;
    final app = store.expenses.where((e) => e.cf == s.cf && e.fiscalYear == year && e.category == 'E1').toList();
    final d = s.rows.where((e) => e.date.startsWith(s.year)).toList();
    final other = s.rows.where((e) => !e.date.startsWith(s.year)).toList();
    final m = compareTs(d, [
      for (final e in app) TsDoc(e.id, e.date, e.amount, e.admitted, e.refunded, e.supplier, e.supplierVat),
    ]);
    final g = d.fold<double>(0, (a, e) => a + e.detrAmount);
    final h = app.fold<double>(0, (a, e) => a + e.admitted);
    final ref = app.fold<double>(0, (a, e) => a + e.refunded);
    final net = app.fold<double>(0, (a, e) => a + e.net);
    final ok = m.pairs.where((x) => x.kind == 'ok' || x.kind == 'ins').toList();
    final diff = m.pairs.where((x) => x.kind == 'diff').toList();
    Expense? doc(String id) => app.where((e) => e.id == id).firstOrNull;
    Widget line(String date, String text, double v, {String? sub}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
                width: 86, child: Text(isoToIt(date), style: const TextStyle(fontFamily: fontMono, fontSize: 12.5))),
            Expanded(
              child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: text),
                    if (sub != null) TextSpan(text: ' · $sub', style: TextStyle(color: p.muted)),
                  ]),
                  style: const TextStyle(fontSize: 13)),
            ),
            Text(euro(v), style: const TextStyle(fontFamily: fontMono, fontSize: 12.5)),
          ]),
        );
    Widget group(String title, int n, List<Widget> children, {bool warn = false, bool open = false}) => n == 0
        ? const SizedBox.shrink()
        : Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              initiallyExpanded: open,
              title: Text('$title ($n)',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: warn ? p.accent : p.ink)),
              children: children,
            ),
          );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      head,
      const SizedBox(height: 6),
      SumLine('Spese detraibili nel precompilato', g),
      SumLine('Nell’app, prima dei rimborsi (rigo E1)', h),
      SumLine('Differenza', h - g, color: (h - g).abs() > 0.5 ? p.accent : null),
      if (ref > 0) ...[
        SumLine('Rimborsi già sottratti nell’app', ref),
        SumLine('Importo ammesso nell’app', net),
      ],
      Text('${m.pairs.length} di ${d.length - m.notDed.length} spese del precompilato ritrovate',
          style: const TextStyle(fontWeight: FontWeight.w600)),
      group('Nel precompilato, mancano nell’app', m.missing.length,
          [for (final e in m.missing) line(e.datePay, tsShortName(e.name), e.detrAmount, sub: e.types)],
          warn: true, open: true),
      group(
          'Importo diverso',
          diff.length,
          [
            for (final e in diff)
              line(e.d.date, tsShortName(e.r.name), e.d.amount, sub: 'nel precompilato ${euro(e.r.detrAmount)}')
          ],
          warn: true,
          open: true),
      group(
          'Nell’app ma non nel precompilato',
          m.extra.length,
          [
            for (final e in m.extra)
              line(e.date, doc(e.id)?.supplier.isNotEmpty == true ? doc(e.id)!.supplier : 'Documento', e.amount,
                  sub: doc(e.id)?.summary.isNotEmpty == true ? doc(e.id)!.summary : null),
          ],
          open: true),
      group('Corrispondono', ok.length, [
        for (final e in ok) line(e.d.date, e.d.supplier.isEmpty ? 'Documento' : e.d.supplier, e.d.amount),
      ]),
      group('Emessi in un altro anno (non controllati)', other.length, [
        for (final e in other) line(e.date, tsShortName(e.name), e.detrAmount, sub: 'pagato il ${isoToIt(e.datePay)}'),
      ]),
      group('Nel precompilato ma non detraibili', m.notDed.length,
          [for (final e in m.notDed) line(e.datePay, tsShortName(e.name), e.total)]),
      if (m.missing.isEmpty && diff.isEmpty && m.extra.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('Tutto corrisponde: nessuna spesa mancante e nessuna in più.'),
        ),
    ]);
  }
}
