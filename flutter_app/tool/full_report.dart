// Applica correzione OCR e analyze() all'uscita di ocr_bench e scrive i campi proposti per ogni documento.
// Uso: dart tool/full_report.dart <uscita ocr_bench.json> <risultato.json>
import 'dart:convert';
import 'dart:io';

import '../lib/core/ocr/ocr_repair.dart';
import '../lib/core/parse/analyze.dart';

void main(List<String> a) {
  final out = <Map<String, Object?>>[];
  final known = <String>[];
  final suppliers = <String, String>{};
  for (final x in jsonDecode(File(a[0]).readAsStringSync()) as List) {
    final r = (x['res'] as Map).values.first as Map;
    final text = repairOcrText(r['text'] as String);
    final side = repairOcrText(r['side'] as String? ?? '');
    final an = analyze(text, known: known, year: 2026, posText: side.isEmpty ? null : side, suppliers: suppliers);
    final p = an.parsed;
    if (an.cf != null && !known.contains(an.cf)) known.add(an.cf!);
    if (an.vat.length == 11 && an.supplier.isNotEmpty) suppliers.putIfAbsent(an.vat, () => an.supplier);
    out.add({
      'file': x['file'],
      'ms': r['ms'],
      'date': p.date,
      'dateWhy': p.dateWhy,
      'type': p.type,
      'category': p.category,
      'catScores': p.catScores,
      'amount': an.amount,
      'amountConf': p.amountConf,
      'alts': [
        for (final al in p.alts) {'amount': al.amount, 'label': al.label}
      ],
      'deductible': an.deductible,
      'nonDeductible': p.nonDeductible,
      'dedNote': p.dedNote,
      'cf': an.cf,
      'cfCertain': an.cfCertain,
      'supplier': an.supplier,
      'supplierVat': an.vat,
      'vatValid': p.vatValid,
      'summary': p.summary,
      'note': an.note,
      'pos': p.pos?.amount,
      'side': side.isNotEmpty,
      'text': text,
    });
  }
  File(a[1]).writeAsStringSync(const JsonEncoder.withIndent(' ').convert(out));
}
