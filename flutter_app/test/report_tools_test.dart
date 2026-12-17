// Esportazione (CSV, PDF) e controllo con il precompilato, con file di prova inventati.
// test/fixtures/ts_ref.json contiene i risultati della web app sugli stessi file.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/core/export/simple_pdf.dart';
import 'package:scan730/core/ts/ts_compare.dart';
import 'package:scan730/core/ts/xls.dart';
import 'package:scan730/core/ts/xlsx.dart';
import 'package:scan730/data/export.dart';
import 'package:scan730/data/models.dart';

Object? canon(Object? v) {
  if (v is double && v == v.roundToDouble()) return v.toInt();
  if (v is Map) return {for (final e in v.entries) e.key: canon(e.value)};
  if (v is List) return v.map(canon).toList();
  return v;
}

Expense _e(String id, String cat, double amount, {double? ded, double refund = 0, String cf = 'RSSMRA80A01H501U'}) =>
    Expense(
        id: id,
        createdAt: DateTime(2026),
        date: '2026-03-0${id.length}',
        fiscalYear: 2026,
        type: 'farmacia',
        category: cat,
        amount: amount,
        deductible: ded,
        refund: refund,
        cf: cf,
        supplier: 'FARMACIA "CENTRALE"; àè',
        note: 'nota');

void main() {
  group('precompilato', () {
    final ref = jsonDecode(File('test/fixtures/ts_ref.json').readAsStringSync()) as Map;
    final docs = [
      for (final d in ref['docs'] as List)
        TsDoc(d['id'], d['date'], (d['amount'] as num).toDouble(), (d['deductible'] as num).toDouble(),
            (d['refund'] as num).toDouble(), d['supplier'], d['supplierVat']),
    ];
    Map sum(TsList p) => {
          'cf': p.cf,
          'year': p.year,
          'rows': [
            for (final r in p.rows)
              {
                'date': r.date,
                'datePay': r.datePay,
                'name': r.name,
                'vat': r.vat,
                'total': r.total,
                'detr': r.detr,
                'detrAmount': r.detrAmount,
                'types': r.types
              }
          ]
        };
    Map cmp(TsList p) {
      final m = compareTs(p.rows.where((r) => r.date.startsWith(p.year)).toList(), docs);
      return {
        'pairs': [
          for (final x in m.pairs) [x.r.name, x.d.id, x.kind]
        ],
        'missing': [for (final x in m.missing) x.name],
        'extra': [for (final x in m.extra) x.id],
        'notDed': [for (final x in m.notDed) x.name],
      };
    }

    test('CSV del Sistema Tessera Sanitaria come la web app', () {
      final l =
          parseTsCsv(File('test/fixtures/ts_RSSMRA80A01H501U.csv').readAsStringSync(), 'ts_RSSMRA80A01H501U.csv')!;
      expect(canon(sum(l)), canon(ref['csv']));
      expect(canon(cmp(l)), canon(ref['cmpCsv']));
    });
    test('Excel del precompilato come la web app', () {
      final rows = readXlsxRows(File('test/fixtures/precompilato_RSSMRA80A01H501U.xlsx').readAsBytesSync());
      final l = parseTsSheet(rows, 'precompilato_RSSMRA80A01H501U.xlsx')!;
      expect(canon(sum(l)), canon(ref['sheet']));
      expect(canon(cmp(l)), canon(ref['cmpSheet']));
    });
    test('Excel .xls del Sistema TS (formato 97-2003) letto come xlrd', () {
      // file inventato con la stessa struttura di «documenti_di_spesa.xls»; il JSON è la lettura di xlrd
      final b = File('test/fixtures/documenti_di_spesa_prova.xls').readAsBytesSync();
      expect(isOleFile(b), isTrue);
      final rows = readXlsRows(b);
      final ref = jsonDecode(File('test/fixtures/documenti_di_spesa_prova.json').readAsStringSync()) as List;
      List trim(List r) {
        final l = [...r];
        while (l.isNotEmpty && l.last == '') {
          l.removeLast();
        }
        return l;
      }

      expect(rows.length, ref.length);
      for (var i = 0; i < ref.length; i++) {
        expect(canon(trim(rows[i])), canon(trim(ref[i] as List)), reason: 'riga $i');
      }
      final l = parseTsSheet(rows, 'documenti_di_spesa_prova.xls')!;
      expect(l.cf, '');
      expect(l.year, '2026');
      expect(l.rows.length, 160);
      expect(l.rows.fold<double>(0, (s, e) => s + e.total), closeTo(11706.56, 0.005));
      // le voci AA (non detraibili) e FV (veterinarie, rigo E8) restano fuori dal rigo E1
      for (final e in l.rows) {
        final e1 = e.items
            .where((t) => !t.type.startsWith('AA') && !t.type.startsWith('FV'))
            .fold<double>(0, (s, t) => s + t.amount);
        expect(e.detrAmount, closeTo(e1, 0.005));
      }
    });
    test('un file qualsiasi non è un elenco di spese', () {
      expect(parseTsCsv('a;b;c\n1;2;3', 'x.csv'), isNull);
    });
  });

  group('esportazione', () {
    final docs = [_e('a', 'E1', 100, refund: 20), _e('bb', 'E8-13', 650), _e('ccc', 'ND', 12, cf: '')];
    test('CSV con punto e virgola, virgolette e lettere accentate', () {
      final b = buildCsv(docs, (cf) => cf.isEmpty ? '' : 'Mario');
      expect(b.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      final lines = utf8.decode(b.sublist(3)).split('\r\n');
      expect(lines.length, 4);
      expect(lines[1], startsWith('"01/03/2026";"RSSMRA80A01H501U";"Mario";"Farmacia";"FARMACIA ""CENTRALE""; àè"'));
      expect(lines[1], contains('"100,00";"100,00";"20,00";"80,00";"0,00";"2026"'));
    });
    test('PDF valido con il riepilogo e una pagina per persona', () async {
      final pdf = await buildReportPdf(
          docs: docs,
          personName: (cf) => cf.isEmpty ? '' : 'Mario',
          contribuente: 'Mario Rossi',
          yearLabel: '2026',
          totalBasis: false,
          filters: const []);
      final text = latin1.decode(pdf);
      expect(text, startsWith('%PDF-1.4'));
      expect(text, contains('/Count 3')); // riepilogo + Mario + senza codice fiscale
      expect(text.trimRight(), endsWith('%%EOF'));
    });
    test('dimensioni di un JPEG', () {
      final b = File('test_screens/esempio_farmacia.jpg').readAsBytesSync();
      final s = SimplePdf.jpegSize(b)!;
      expect(s.$1, greaterThan(100));
      expect(s.$2, greaterThan(100));
    });
  });
}
