// Il riconoscimento dei campi deve dare gli stessi risultati della web app.
// I risultati attesi in fixtures/parity_cases.json sono prodotti dal codice JavaScript della web app
// (tool/run_js.js) su testi di scontrini veri e con rumore OCR simulato.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/core/parse/receipt_parser.dart';

Object? canon(Object? v) {
  if (v is double && v == v.roundToDouble()) return v.toInt();
  if (v is Map) {
    return {
      for (final e in v.entries)
        if (e.key != 'raw') e.key: canon(e.value)
    };
  }
  if (v is List) return v.map(canon).toList();
  return v;
}

void main() {
  final cases = jsonDecode(File('test/fixtures/parity_cases.json').readAsStringSync()) as List;
  test('stessi risultati della web app su ${cases.length} documenti', () {
    var checked = 0;
    for (final c in cases) {
      final input = c['input'] as Map;
      final got = parseDocument(
        input['text'] as String,
        known: (input['known'] as List).cast<String>(),
        year: input['year'] as int,
        posText: input['pos'] as String?,
      ).toJson();
      final exp = c['expected'] as Map;
      for (final k in exp.keys) {
        expect(canon(got[k]), canon(exp[k]), reason: 'campo $k, testo:\n${input['text']}');
      }
      checked++;
    }
    expect(checked, cases.length);
  });

  test('codice fiscale: carattere di controllo', () {
    expect(cfValid('RSSMRA80A01H501U'), isTrue);
    expect(cfValid('RSSMRA80A01H501X'), isFalse);
  });
}
