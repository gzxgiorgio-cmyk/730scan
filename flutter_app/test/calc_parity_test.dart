// Il calcolo del 730 dà gli stessi risultati della web app (casi generati da tool/calc_cases.js con il codice
// della web app: 400 simulazioni casuali, famiglie, detrazioni di base, addizionali).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/core/calc/sim730.dart';
import 'package:scan730/core/pdf/pdfium.dart';
import 'package:scan730/data/calc.dart';
import 'package:scan730/data/models.dart';

import '../tool/calc_check.dart' as check;

void main() {
  test('stessi risultati della web app', () {
    final errs = check.run(jsonDecode(File('test/fixtures/calc_cases.json').readAsStringSync()) as Map);
    expect(errs, isEmpty);
  });

  test('rate degli anni passati', () {
    final r = parseRate('2021 20000 50\n2023 3.000,00 50 arredo\n2010 5000 36\nriga vuota', 2026);
    expect(r.map((x) => x.label), ['E41-E43 · Rata recupero edilizio 50% (6/10)', 'E57 · Rata arredo 50% (4/10)']);
    expect(r[1].spesa, 3000);
  });

  test('profilo: i dati che si ripetono passano all’anno dopo', () {
    final all = <String, CalcProfile>{
      '2025': CalcProfile('2025', {...calcDefaults, 's-income': '30000', 's-terr': '120', 's-acom': '0.8'}),
    };
    final p = CalcProfile.start('2026', all);
    expect(p.carried, '2025');
    expect(p.text('s-terr'), '120');
    expect(p.text('s-income'), ''); // il reddito va inserito di nuovo
    expect(p.pendingCarried, containsAll(['s-terr', 's-acom']));
    expect(CalcProfile.fromJson(jsonDecode(jsonEncode(p.toJson())))!.carried, '2025');
  });

  test('calcolo dall’archivio: famiglia, figli e spese dell’anno', () {
    final people = [
      const Person('Mario', 'RSSMRA80A01H501U', rel: 'dich'),
      const Person('Anna', 'BNCNNA82C41H501X', rel: 'con'),
      const Person('Ugo', 'RSSUGO02A01H501X', rel: 'fig', birth: '2002-01-10', quota: 50),
    ];
    Expense e(String id, String cat, double amount, String cf, {int year = 2026}) => Expense(
        id: id,
        createdAt: DateTime(2026),
        date: '$year-03-01',
        fiscalYear: year,
        category: cat,
        amount: amount,
        cf: cf);
    final run = runCalc([
      e('a', 'E1', 1000, 'RSSMRA80A01H501U'),
      e('b', 'E8-13', 650, 'BNCNNA82C41H501X'),
      e('c', 'E1', 500, 'ALTRO000000000XX'),
      e('d', 'E1', 900, 'RSSMRA80A01H501U', year: 2025),
    ], people, CalcProfile('2026', {...calcDefaults, 's-income': '32000'}), 2026)!;
    expect(run.docs, 2);
    expect(run.esclusi, 1);
    expect(run.famiglia.coniuge, isTrue);
    expect(run.famiglia.figliW, 0.5); // 12 mesi al 50%
    expect(run.s.rows.map((r) => r.cat), ['E1', 'E8-13']);
    expect(run.s.rows.first.base, 870.89); // 1000 meno la franchigia di 129,11
  });

  test('righe del testo di un PDF dalle posizioni dei caratteri', () {
    List<PdfChar> word(String s, double x, double y) =>
        [for (var i = 0; i < s.length; i++) PdfChar(s[i], x + i * 5, x + i * 5 + 4.5, y, 9)];
    final chars = [
      ...word('TOTALE', 50, 700),
      ...word('167,00', 400, 700),
      const PdfChar(' ', 0, 0, 0, 0),
      ...word('Data:', 50, 720),
      ...word('14/03/2026', 80, 720),
    ];
    expect(pdfLines(chars), 'Data: 14/03/2026\nTOTALE  167,00');
  });
}
