// Le schermate si costruiscono senza errori di impaginazione, su telefono e su PC,
// e il salvataggio passa dai controlli della web app.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/data/models.dart';
import 'package:scan730/data/store.dart';
import 'package:scan730/ui/archive_page.dart';
import 'package:scan730/ui/verify_page.dart';

const _receipt = 'FARMACIA CENTRALE\nP.IVA 01234567890\nDOCUMENTO COMMERCIALE\nTACHIPIRINA 500 10% 6,90\n'
    'TOTALE COMPLESSIVO 18,40\nImporto pagato 18,40\n12-11-2026 10:42\nC.F. RSSMRA80A01H501U';

Widget _app(Widget home) => MaterialApp(
      locale: const Locale('it'),
      supportedLocales: const [Locale('it')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: home,
    );

Expense _expense() => Expense(
      id: 't1',
      createdAt: DateTime(2026, 11, 12),
      date: '2026-11-12',
      fiscalYear: 2026,
      type: 'farmacia',
      category: 'E1',
      amount: 18.4,
      cf: 'RSSMRA80A01H501U',
      supplier: 'FARMACIA CENTRALE',
      rawText: _receipt,
    );

void main() {
  late Store store;
  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('scan730');
    store = await Store.inDirectory(dir);
    await store.setPeople(const [Person('Mario Rossi', 'RSSMRA80A01H501U')]);
  });

  for (final size in const [Size(400, 900), Size(1400, 900)]) {
    testWidgets('verifica dei dati ${size.width.toInt()}px', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(VerifyPage(store: store, expense: _expense(), isNew: true)));
      await tester.pumpAndSettle();
      for (final label in ['Non detraibile (€)', 'Rimborsato per intero', 'Rileggi importi', 'Note']) {
        await tester.scrollUntilVisible(find.text(label), 200, scrollable: find.byType(Scrollable).first);
        expect(find.text(label), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('il rimborso non può superare l’importo ammesso', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(VerifyPage(store: store, expense: _expense())));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Rimborso mutua o fondo (€)'), '20,00');
    await tester.tap(find.text('Salva'));
    await tester.pump();
    expect(find.textContaining('non può superare'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Rimborso mutua o fondo (€)'), '8,40');
    await tester.tap(find.text('Salva'));
    // il salvataggio scrive davvero su disco: si lascia girare l'I/O reale
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(store.expenses.single.net, closeTo(10.0, 0.001));
  });

  testWidgets('archivio con un documento', (tester) async {
    await tester.runAsync(() => store.upsert(_expense()));
    await tester.pumpWidget(_app(ArchivePage(store: store)));
    await tester.pumpAndSettle();
    expect(find.text('FARMACIA CENTRALE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
