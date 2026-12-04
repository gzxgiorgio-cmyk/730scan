import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/core/ocr/ocr_repair.dart';
import 'package:scan730/core/parse/receipt_parser.dart';

void main() {
  test('corregge gli errori tipici negli importi', () {
    expect(repairOcrText('Importo pagato 18,4o'), 'Importo pagato 18,40');
    expect(repairOcrText('Importo 35o,00'), 'Importo 350,00');
    expect(repairOcrText('TOTALE45000'), 'TOTALE 450,00');
    expect(repairOcrText('Totaledocumento4.880.00'), 'Totale documento 4.880,00');
    expect(repairOcrText('SUBTOTALE 30,50'), 'SUBTOTALE 30,50');
  });

  test('un intero di 3 cifre resta com\'è (ambiguo)', () {
    expect(repairOcrText('TOTALE COMPLESSIVO 300'), 'TOTALE COMPLESSIVO 300');
  });

  test('sul testo giusto non cambia il risultato', () {
    final seeds = jsonDecode(File('test/fixtures/receipts_seed.json').readAsStringSync()) as List;
    for (final s in seeds) {
      final text = s['text'] as String, known = (s['known'] as List).cast<String>();
      final a = parseDocument(text, known: known, year: 2026);
      final b = parseDocument(repairOcrText(text), known: known, year: 2026);
      for (final k in [
        'amount',
        'date',
        'cf',
        'supplier',
        'category',
        'deductible',
        'nonDeductible',
        'type',
        'supplierVat',
        'summary'
      ]) {
        expect(b.toJson()[k], a.toJson()[k], reason: '$k in:\n$text');
      }
    }
  });
}
