// Due stili dell'app: "classico" (quello di sempre) e "registro" (la proposta). Si passa dall'uno all'altro
// da Altro → Aspetto, e l'app cambia subito.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/data/models.dart';
import 'package:scan730/data/store.dart';
import 'package:scan730/main.dart';
import 'package:scan730/ui/theme.dart';

Future<Store> _store(String style) async {
  final s = Store.memory();
  await s.upsert(Expense(
      id: 'a1', createdAt: DateTime(2026, 11, 12), date: '2026-11-12', fiscalYear: 2026, category: 'E1', amount: 18.4));
  await s.setStyle(style);
  return s;
}

Future<void> _pump(WidgetTester t, Store s) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(Scan730App(store: s, themeMode: ThemeMode.light));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('stile classico: etichette in maiuscolo e colore verde acqua', (t) async {
    await _pump(t, await _store('classico'));
    expect(find.text('ANNO DI COMPETENZA 2026'), findsOneWidget);
    final ctx = t.element(find.byType(Scaffold).first);
    expect(ctx.pal.primary, Palette.light.primary);
  });

  testWidgets('stile registro: etichette normali, blu inchiostro, caratteri nuovi', (t) async {
    await _pump(t, await _store('registro'));
    expect(find.text('ANNO DI COMPETENZA 2026'), findsNothing);
    expect(find.text('Anno di competenza 2026'), findsOneWidget);
    final ctx = t.element(find.byType(Scaffold).first);
    expect(ctx.pal.primary, Palette.registroLight.primary);
    expect(Theme.of(ctx).textTheme.bodyMedium?.fontFamily, 'Inter');
  });

  testWidgets('si cambia stile da Altro → Aspetto', (t) async {
    final s = await _store('classico');
    await _pump(t, s);
    await t.tap(find.text('Altro'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Registro'), 200, scrollable: find.byType(Scrollable).last);
    await t.tap(find.text('Registro'));
    await t.pumpAndSettle();
    expect(s.style, 'registro');
  });
}
