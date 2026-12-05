// Mostra il risultato di analyze() su un'uscita di ocr_bench (testo + testo di traverso).
import 'dart:convert';
import 'dart:io';

import '../lib/core/ocr/ocr_repair.dart';
import '../lib/core/parse/analyze.dart';

void main(List<String> a) {
  for (final x in jsonDecode(File(a[0]).readAsStringSync()) as List) {
    final r = (x['res'] as Map).values.first as Map;
    final side = repairOcrText(r['side'] as String? ?? '');
    final an = analyze(repairOcrText(r['text'] as String), year: 2026, posText: side.isEmpty ? null : side);
    stdout.writeln('${x['file']}: fornitore "${an.supplier}" totale ${an.amount} ammesso ${an.deductible}'
        ' POS ${an.parsed.pos?.amount}\n   nota: ${an.note}');
  }
}
