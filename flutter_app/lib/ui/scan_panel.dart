import 'dart:io';

import 'package:flutter/material.dart';

import '../core/parse/analyze.dart';
import '../data/learn.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../ocr/ocr_service.dart';
import '../ocr/pdf_reader.dart';
import 'theme.dart';
import 'verify_panel.dart';
import 'widgets.dart';

/// Lettura della foto: mostra la foto e l'avanzamento, poi passa il documento letto a [onRead].
class ScanPanel extends StatefulWidget {
  final Store store;
  final String imagePath;
  final int fiscalYear;
  final void Function(Expense e, int ms) onRead;
  final VoidCallback onCancel;

  /// Documento scritto a mano: si legge con il modello adatto alla calligrafia.
  final bool hand;
  const ScanPanel({
    super.key,
    required this.store,
    required this.imagePath,
    required this.fiscalYear,
    required this.onRead,
    required this.onCancel,
    this.hand = false,
  });

  @override
  State<ScanPanel> createState() => _ScanPanelState();
}

class _ScanPanelState extends State<ScanPanel> {
  String status = 'Preparo la foto…';
  double progress = 0.02;
  String? error;

  /// Immagine mostrata: la foto, oppure la pagina del PDF appena disegnata.
  late String shown = isPdfFile(widget.imagePath) ? '' : widget.imagePath;

  @override
  void initState() {
    super.initState();
    _run();
  }

  /// Pagina da leggere di un PDF con più pagine: la sceglie chi usa l'app (null = annulla).
  Future<int?> _askPage(int pages) => showDialog<int>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Il PDF ha $pages pagine'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Quale pagina vuoi leggere?'),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 1; i <= pages && i <= 60; i++)
                  ActionChip(label: Text('$i'), onPressed: () => Navigator.pop(ctx, i)),
              ]),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annulla'))],
        ),
      );

  void _status(String s, double p) {
    if (mounted) {
      setState(() {
        status = s;
        progress = p;
      });
    }
  }

  Future<void> _run() async {
    try {
      final bytes = await File(widget.imagePath).readAsBytes();
      var out = const OcrOutput('', '', 0, 0, 0);
      var imagePath = widget.imagePath;
      if (isPdfFile(widget.imagePath)) {
        _status('Apro il PDF…', 0.05);
        final pages = await pdfPageCount(bytes);
        var page = 1;
        if (pages > 1) {
          if (!mounted) return;
          final pick = await _askPage(pages);
          if (pick == null) return widget.onCancel();
          page = pick;
        }
        _status('Leggo la pagina $page…', 0.1);
        final sw = Stopwatch()..start();
        final pg = await pdfReadPage(bytes, page);
        imagePath = '${Directory.systemTemp.path}${Platform.pathSeparator}'
            'pdf_${DateTime.now().microsecondsSinceEpoch}.png';
        await savePng(pg.image, imagePath);
        if (mounted) setState(() => shown = imagePath);
        if (pg.hasText) {
          // PDF con il testo (fattura elettronica, ricevuta scaricata): niente OCR, il testo è esatto
          out = OcrOutput(pg.text, pg.text, pg.text.split('\n').length, sw.elapsedMilliseconds, 0);
        } else {
          _status('Il PDF è una scansione: lettura OCR…', 0.2);
          out = await OcrService.instance.readImage(pg.image, onStatus: _status, hand: widget.hand);
        }
      } else {
        out = await OcrService.instance.read(bytes, onStatus: _status, hand: widget.hand);
      }
      if (!mounted) return;
      final known = widget.store.people.map((p) => p.cf).where((cf) => cf.isNotEmpty).toList();
      final an = analyze(out.text,
          known: known,
          year: widget.fiscalYear,
          posText: out.sideText.isEmpty ? null : out.sideText,
          suppliers: widget.store.suppliersByVat);
      final parsed = an.parsed;
      final now = DateTime.now();
      final draft = Expense(
        id: now.microsecondsSinceEpoch.toRadixString(36),
        createdAt: now,
        date: parsed.date ?? '',
        fiscalYear: widget.fiscalYear,
        type: parsed.type,
        category: parsed.category,
        amount: an.amount ?? 0,
        deductible: an.deductible,
        nonDeductible: parsed.nonDeductible,
        cf: an.cf ?? '',
        supplier: an.supplier,
        supplierVat: an.vat,
        summary: parsed.summary,
        rawText: out.text,
        imageFile: imagePath,
        posText: an.posText,
        posAmount: parsed.pos?.amount,
        pay: guessPayment('${out.text}\n${an.posText ?? ''}', pos: parsed.pos != null),
      );
      applyLearning(draft, widget.store.expenses);
      widget.onRead(draft, out.ms);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: shown.isEmpty
                    ? Center(child: Icon(Icons.picture_as_pdf_outlined, size: 64, color: p.muted))
                    : Image.file(File(shown), fit: BoxFit.contain, cacheWidth: 1200),
              ),
            ),
            const SizedBox(height: 16),
            if (error == null) ...[
              Text(status, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child:
                    LinearProgressIndicator(value: progress, minHeight: 6, color: p.primary, backgroundColor: p.line),
              ),
              const SizedBox(height: 8),
              Text('La lettura avviene sul dispositivo, nessun invio in rete.',
                  style: TextStyle(fontSize: 12.5, color: p.muted)),
            ] else ...[
              const Notice('Non sono riuscito a leggere la foto.', bad: true),
              const SizedBox(height: 6),
              Text(error!, style: TextStyle(fontSize: 12, color: p.muted)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: widget.onCancel, child: const Text('Annulla'))),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      setState(() => error = null);
                      _run();
                    },
                    child: const Text('Riprova'),
                  ),
                ),
              ]),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Telefono: lettura a tutto schermo, poi la verifica prende il suo posto.
class ScanPage extends StatelessWidget {
  final Store store;
  final String imagePath;
  final int fiscalYear;
  final bool hand;
  const ScanPage(
      {super.key, required this.store, required this.imagePath, required this.fiscalYear, this.hand = false});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(hand ? 'Documento scritto a mano' : 'Nuovo documento')),
        body: ScanPanel(
          store: store,
          imagePath: imagePath,
          fiscalYear: fiscalYear,
          hand: hand,
          onCancel: () => Navigator.of(context).pop(),
          onRead: (e, ms) => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
            builder: (_) => VerifyPage(store: store, expense: e, isNew: true, readMs: ms),
          )),
        ),
      );
}
