import 'dart:io';

import 'package:flutter/material.dart';

import '../core/parse/receipt_parser.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../ocr/ocr_service.dart';
import 'verify_page.dart';

/// Legge la foto con l'OCR e poi apre la verifica dei dati.
class ScanPage extends StatefulWidget {
  final Store store;
  final String imagePath;
  final int fiscalYear;
  const ScanPage({super.key, required this.store, required this.imagePath, required this.fiscalYear});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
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
      final parsed = parseDocument(out.text, known: known, year: widget.fiscalYear);
      final now = DateTime.now();
      final e = Expense(
        id: now.microsecondsSinceEpoch.toRadixString(36),
        createdAt: now,
        date: parsed.date ?? '',
        fiscalYear: widget.fiscalYear,
        type: parsed.type,
        category: parsed.category,
        amount: parsed.amount ?? 0,
        deductible: parsed.deductible,
        nonDeductible: parsed.nonDeductible,
        cf: parsed.cf ?? '',
        supplier: parsed.supplier,
        supplierVat: parsed.supplierVat,
        summary: parsed.summary,
        rawText: out.text,
        imageFile: widget.imagePath,
      );
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => VerifyPage(store: widget.store, expense: e, isNew: true, readMs: out.ms),
      ));
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nuovo documento')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(File(widget.imagePath), fit: BoxFit.contain, cacheWidth: 1200),
                ),
              ),
              const SizedBox(height: 16),
              if (error == null) ...[
                Text(status),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: progress),
                const SizedBox(height: 8),
                Text('Lettura sul dispositivo, nessun invio in rete.', style: Theme.of(context).textTheme.bodySmall),
              ] else ...[
                Text('Non sono riuscito a leggere la foto.',
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
                const SizedBox(height: 4),
                Text(error!, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () {
                    setState(() => error = null);
                    _run();
                  },
                  child: const Text('Riprova'),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
