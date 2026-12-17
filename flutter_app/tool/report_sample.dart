// PDF del report con dati inventati, per controllare l'impaginazione.
// dart --packages=.dart_tool/package_config.json tool/report_sample.dart out.pdf [documenti] [foto.jpg]
import 'dart:io';

import 'package:scan730/core/export/simple_pdf.dart';
import 'package:scan730/data/calc.dart';
import 'package:scan730/data/export.dart';
import 'package:scan730/data/models.dart';

void main(List<String> a) async {
  const people = [
    Person('Mario Rossi', 'RSSMRA80A01H501U', rel: 'dich'),
    Person('Anna Bianchi Rossi', 'BNCNNA82B41H501X', rel: 'coniuge'),
    Person('Luca Rossi', 'RSSLCU12C03H501Y', rel: 'figlio'),
  ];
  final sup = [
    'FARMACIA CENTRALE DOTT.SSA MARIA GRAZIA DI PROVA E C. SNC',
    'Studio dentistico Sorriso Smagliante srl',
    'OSPEDALE MAGGIORE DELLA CARITÀ',
    'Ottica Vista Chiara',
    'Università degli Studi di Esempio',
    'Ambulatorio veterinario Quattro Zampe',
    'Palestra Sport Insieme ASD',
  ];
  const cats = ['E1', 'E1', 'E1', 'E1', 'E8-13', 'E8-29', 'E8-16', 'E27', 'ND'];
  final docs = <Expense>[];
  final n = a.length > 1 ? int.parse(a[1]) : 26;
  for (var i = 0; i < n; i++) {
    final c = cats[i % cats.length];
    final amt = 12.5 + (i * 37.3) % 480;
    docs.add(Expense(
      id: 'd$i',
      createdAt: DateTime(2026, 1, 1, 0, i),
      date: '2026-${(1 + i % 12).toString().padLeft(2, '0')}-${(1 + (i * 7) % 28).toString().padLeft(2, '0')}',
      fiscalYear: 2026,
      type: ['scontrino', 'fattura', 'farmacia', 'parcella'][i % 4],
      category: c,
      amount: amt,
      deductible: i % 5 == 0 ? amt - 4.2 : null,
      refund: i % 6 == 0 ? 20 : 0,
      cf: people[i % 3].cf,
      supplier: sup[i % sup.length],
      summary: i % 3 == 0 ? 'Farmaci da banco e ticket per visita specialistica ortopedica di controllo' : '',
      note: i % 4 == 0 ? 'pagato con carta di credito' : '',
      posAmount: i % 7 == 0 ? amt : null,
    ));
  }
  final prof = CalcProfile('2026', {'s-income': '32000', 's-rit': '6100'});
  final run = runCalc(docs, people, prof, 2026);
  final bytes = await buildReportPdf(
    docs: docs,
    personName: (cf) => people.where((p) => p.cf == cf).firstOrNull?.name ?? '',
    contribuente: 'Mario Rossi',
    yearLabel: '2026',
    totalBasis: false,
    filters: const [],
    calc: run,
    photo: a.length > 2
        ? (x) async {
            if (x.id != 'd0') return null;
            final b = File(a[2]).readAsBytesSync();
            final s = SimplePdf.jpegSize(b)!;
            return (jpeg: b, w: s.$1, h: s.$2, rgba: null);
          }
        : null,
  );
  File(a.isEmpty ? 'report_sample.pdf' : a[0]).writeAsBytesSync(bytes);
}
