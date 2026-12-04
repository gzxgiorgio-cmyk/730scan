// Le schermate si costruiscono senza errori di impaginazione, su telefono e su PC,
// il salvataggio passa dai controlli della web app e i codici fiscali nuovi vengono ricordati.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/data/models.dart';
import 'package:scan730/data/store.dart';
import 'package:scan730/ui/app_shell.dart';
import 'package:scan730/ui/theme.dart';
import 'package:scan730/ui/verify_panel.dart';

const _receipt = 'FARMACIA CENTRALE\nP.IVA 01234567890\nDOCUMENTO COMMERCIALE\nTACHIPIRINA 500 10% 6,90\n'
    'TOTALE COMPLESSIVO 18,40\nImporto pagato 18,40\n12-11-2026 10:42\nC.F. RSSMRA80A01H501U';

Widget _app(Widget home) => MaterialApp(
      locale: const Locale('it'),
      supportedLocales: const [Locale('it')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildTheme(Palette.light, Brightness.light),
      home: home,
    );

Expense _expense({String id = 't1', String cf = 'RSSMRA80A01H501U'}) => Expense(
      id: id,
      createdAt: DateTime(2026, 11, 12),
      date: '2026-11-12',
      fiscalYear: 2026,
      type: 'farmacia',
      category: 'E1',
      amount: 18.4,
      cf: cf,
      supplier: 'FARMACIA CENTRALE',
      rawText: _receipt,
    );

void _size(WidgetTester t, Size s) {
  t.view.physicalSize = s;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

/// Lascia girare l'I/O reale su disco (salvataggi) dentro i test dei widget: più giri, perché ogni
/// scrittura completata fa partire il passo successivo solo al pump seguente.
Future<void> _io(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await t.pump();
  }
  await t.pumpAndSettle();
}

void main() {
  late Store store;
  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('scan730');
    store = await Store.inDirectory(dir);
    await store.setPeople(const [Person('Mario Rossi', 'RSSMRA80A01H501U')]);
    await store.upsert(_expense(id: 'a1'));
  });

  for (final s in const [Size(360, 740), Size(1366, 850), Size(1000, 700)]) {
    testWidgets('struttura e schermate a ${s.width.toInt()}px', (t) async {
      _size(t, s);
      await t.pumpWidget(_app(AppShell(store: store)));
      await t.pumpAndSettle();
      expect(find.text('FARMACIA CENTRALE'), findsWidgets);
      await t.tap(find.text('Report').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Persone').first);
      await t.pumpAndSettle();
      expect(find.text('Mario Rossi'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  for (final s in const [Size(360, 740), Size(900, 800)]) {
    testWidgets('verifica a ${s.width.toInt()}px', (t) async {
      _size(t, s);
      await t.pumpWidget(_app(VerifyPage(store: store, expense: _expense(id: 'n1'), isNew: true)));
      await t.pumpAndSettle();
      for (final label in [
        'Importo ammesso',
        'Non detraibile',
        'Rimborsato per intero',
        'Rigo del 730',
        'Fornitore della prestazione'
      ]) {
        await t.scrollUntilVisible(find.text(label), 200, scrollable: find.byType(Scrollable).first);
        expect(find.text(label), findsOneWidget);
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('il rimborso non può superare l’importo ammesso', (t) async {
    _size(t, const Size(900, 900));
    await t.pumpWidget(_app(VerifyPage(store: store, expense: _expense(id: 'n2'))));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, '0,00'), '20,00');
    await t.tap(find.text('Salva'));
    await t.pump();
    expect(find.textContaining('non può superare'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, '20,00'), '8,40');
    await t.tap(find.text('Salva'));
    await _io(t);
    expect(store.expenses.firstWhere((e) => e.id == 'n2').net, closeTo(10.0, 0.001));
  });

  testWidgets('un codice fiscale nuovo viene ricordato', (t) async {
    _size(t, const Size(900, 1000));
    await t.pumpWidget(_app(VerifyPage(store: store, expense: _expense(id: 'n3', cf: ''), isNew: true)));
    await t.pumpAndSettle();
    await t.tap(find.text('Altro…'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Codice fiscale'), 'BNCNNA82C41H501X');
    await t.pumpAndSettle();
    expect(find.text('valido'), findsOneWidget);
    await t.tap(find.text('Salva'));
    await _io(t);
    expect(find.text('Nuova persona'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Nome'), 'Anna');
    await t.tap(find.text('Salva').last);
    await _io(t);
    expect(store.personByCf('BNCNNA82C41H501X')?.name, 'Anna');
    expect(store.expenses.firstWhere((e) => e.id == 'n3').cf, 'BNCNNA82C41H501X');
  });
}
