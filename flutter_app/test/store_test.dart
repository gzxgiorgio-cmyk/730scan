// Archivio su disco: un documento rovinato non fa sparire gli altri, i salvataggi ravvicinati non si
// pestano i piedi, il ripristino di un backup grande resta veloce.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/data/backup.dart';
import 'package:scan730/data/models.dart';
import 'package:scan730/data/store.dart';

Expense _e(String id) =>
    Expense(id: id, createdAt: DateTime.utc(2026, 2, 1), date: '2026-02-01', fiscalYear: 2026, amount: 10);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('scan730_store_'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('un documento rovinato non fa sparire gli altri', () async {
    File('${dir.path}/archivio.json').writeAsStringSync(jsonEncode({
      'version': 1,
      'expenses': [
        _e('a').toJson(),
        {'id': 42, 'amount': 'non è un numero'}, // rovinato
        _e('b').toJson(),
      ],
      'people': [const Person('Mario', 'RSSMRA80A01H501U').toJson()],
    }));
    final s = await Store.inDirectory(dir);
    expect(s.expenses.map((e) => e.id), ['a', 'b']);
    expect(s.people.single.name, 'Mario');
    // il file originale resta da parte, intero, per non perdere niente
    final copie = dir.listSync().where((f) => f.path.contains('archivio.json.danneggiato-'));
    expect(copie, hasLength(1));
    expect(File(copie.single.path).readAsStringSync(), contains('non è un numero'));
  });

  test('lo stile scelto resta dopo la riapertura', () async {
    final s = await Store.inDirectory(dir);
    expect(s.style, 'classico');
    await s.setStyle('registro');
    expect((await Store.inDirectory(dir)).style, 'registro');
  });

  test('i salvataggi ravvicinati vanno tutti a buon fine', () async {
    final s = await Store.inDirectory(dir);
    await Future.wait([for (var i = 0; i < 20; i++) s.upsert(_e('d$i'))]);
    final riaperto = await Store.inDirectory(dir);
    expect(riaperto.expenses, hasLength(20));
  });

  test('il ripristino di 20.000 documenti su un archivio pieno resta veloce', () async {
    final s = Store.memory();
    s.expenses.addAll([for (var i = 0; i < 5000; i++) _e('vecchio$i')]);
    final c = BackupContent([for (var i = 0; i < 20000; i++) _e('x$i'), _e('vecchio7')], const [], const {});
    final sw = Stopwatch()..start();
    final (docs, _) = await s.importBackup(c);
    expect(docs, 20000); // il documento già presente non si aggiunge di nuovo
    expect(sw.elapsedMilliseconds, lessThan(300));
  });
}
