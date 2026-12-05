import 'dart:io';

import 'package:flutter/material.dart';

import '../core/parse/analyze.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../ocr/ocr_service.dart';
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
  const ScanPanel({
    super.key,
    required this.store,
    required this.imagePath,
    required this.fiscalYear,
    required this.onRead,
    required this.onCancel,
  });

  @override
  State<ScanPanel> createState() => _ScanPanelState();
}

class _ScanPanelState extends State<ScanPanel> {
  String status = 'Preparo la foto…';
  double progress = 0.02;
  String? error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      final bytes = await File(widget.imagePath).readAsBytes();
      final out = await OcrService.instance.read(bytes, onStatus: (s, p) {
        if (mounted) {
          setState(() {
            status = s;
            progress = p;
          });
        }
      });
      if (!mounted) return;
      final known = widget.store.people.map((p) => p.cf).where((cf) => cf.isNotEmpty).toList();
      final an = analyze(out.text,
          known: known,
          year: widget.fiscalYear,
          posText: out.sideText.isEmpty ? null : out.sideText,
          suppliers: widget.store.suppliersByVat);
      final parsed = an.parsed;
      final now = DateTime.now();
      widget.onRead(
        Expense(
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
          imageFile: widget.imagePath,
          posText: an.posText,
          posAmount: parsed.pos?.amount,
        ),
        out.ms,
      );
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
                child: Image.file(File(widget.imagePath), fit: BoxFit.contain, cacheWidth: 1200),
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
  const ScanPage({super.key, required this.store, required this.imagePath, required this.fiscalYear});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Nuovo documento')),
        body: ScanPanel(
          store: store,
          imagePath: imagePath,
          fiscalYear: fiscalYear,
          onCancel: () => Navigator.of(context).pop(),
          onRead: (e, ms) => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
            builder: (_) => VerifyPage(store: store, expense: e, isNew: true, readMs: ms),
          )),
        ),
      );
}
