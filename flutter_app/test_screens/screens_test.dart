// Disegna le schermate principali con i caratteri veri, a misura di telefono e di PC, con dati di esempio
// fittizi. Si lancia con: flutter test test_screens --update-goldens  → immagini in test_screens/schermate/.
// Non è un test di regressione: serve a guardare l'aspetto (la compilazione su GitHub le pubblica come artifact).
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/core/parse/analyze.dart';
import 'package:scan730/core/parse/receipt_parser.dart';
import 'package:scan730/core/ts/ts_compare.dart';
import 'package:scan730/data/models.dart';
import 'package:scan730/data/calc.dart';
import 'package:scan730/data/store.dart';
import 'package:scan730/ui/app_shell.dart';
import 'package:scan730/ui/report_tools.dart';
import 'package:scan730/ui/theme.dart';
import 'package:scan730/ui/verify_panel.dart';

const receipts = <(String, String, String)>[
  // (data, codice fiscale, testo)
  (
    '2026-11-12',
    'RSSMRA80A01H501U',
    'FARMACIA CENTRALE\nP.IVA 01234567890\nDOCUMENTO COMMERCIALE\nTACHIPIRINA 500 10% 6,90\nANTIST. GOLA SPRAY 10% 11,50\nTOTALE COMPLESSIVO 18,40\nImporto pagato 18,40\n12-11-2026 10:42\nC.F. RSSMRA80A01H501U'
  ),
  (
    '2026-11-05',
    'RSSLCU12M15H501Y',
    'AGENZIA IMMOBILIARE CASA FACILE\nFattura n. 21 del 05/11/2026\nProvvigione agenzia immobiliare acquisto abitazione principale\nImponibile 4.000,00\nIVA 22% 880,00\nTotale documento 4.880,00'
  ),
  (
    '2026-10-02',
    'BNCNNA82C41H501X',
    'UNIVERSITA DEGLI STUDI DI TORINO\nTasse universitarie a.a. 2025/2026\nSeconda rata 650,00\nData versamento 02/10/2026'
  ),
  (
    '2026-09-14',
    'RSSMRA80A01H501U',
    'OTTICA VISION SRL\nP.IVA 05555555555\n14/09/2026\nMONTATURA 120,00\nLENTI 2 PZ 330,00\nTOTALE 450,00'
  ),
  (
    '2026-05-28',
    'BNCNNA82C41H501X',
    'CLINICA VETERINARIA AURORA\nFattura n. 77 del 28/05/2026\nVisita clinica cane 45,00\nVaccinazione cane 20,00\nImponibile 65,00\nIVA 22% 14,30\nTotale documento 79,30'
  ),
  (
    '2026-03-09',
    'BNCNNA82C41H501X',
    'Studio Dentistico Bianchi\nFATTURA N. 112/2026 del 09/03/2026\nDescrizione: Igiene orale professionale\nImponibile 320,00\nImposta di bollo 2,00\nTotale documento 322,00'
  ),
];

late Store store;

Future<void> _fonts() async {
  Future<void> fam(String name, List<String> files) async {
    final l = FontLoader(name);
    for (final f in files) {
      l.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await l.load();
  }

  await fam('Plex', ['IBMPlexSans-Regular.ttf', 'IBMPlexSans-Medium.ttf', 'IBMPlexSans-SemiBold.ttf']);
  await fam('PlexCond', ['IBMPlexSansCondensed-SemiBold.ttf']);
  await fam('PlexMono', ['IBMPlexMono-Regular.ttf', 'IBMPlexMono-Medium.ttf', 'IBMPlexMono-SemiBold.ttf']);
  await fam('Inter', ['Inter-Regular.ttf', 'Inter-Medium.ttf', 'Inter-SemiBold.ttf']);
  await fam('Manrope', ['Manrope-SemiBold.ttf', 'Manrope-Bold.ttf']);
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await l.load();
  }
}

Expense _doc(int i) {
  final (date, cf, text) = receipts[i];
  final p = parseDocument(text, known: store.people.map((x) => x.cf).toList(), year: 2026);
  return Expense(
    id: 'd$i',
    createdAt: DateTime(2026, 11, 20),
    date: date,
    fiscalYear: 2026,
    type: p.type,
    category: i == 3 ? 'ND' : p.category,
    amount: p.amount ?? 0,
    deductible: p.deductible,
    refund: i == 5 ? 100 : 0,
    cf: cf,
    supplier: p.supplier,
    supplierVat: p.supplierVat,
    summary: p.summary,
    rawText: text,
    imageFile: i == 0 ? 'test_screens/esempio_farmacia.jpg' : (i == 5 ? 'test_screens/esempio_fattura.jpg' : null),
  );
}

Widget _app(Widget home, {Brightness b = Brightness.light, String style = 'classico'}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('it'),
      supportedLocales: const [Locale('it')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildTheme(Palette.of(b, 'teal', style), b),
      home: home,
    );

Future<void> _shot(WidgetTester t, String name, Widget w, Size size, double dpr, {Future<void> Function()? act}) async {
  t.view.physicalSize = size * dpr;
  t.view.devicePixelRatio = dpr;
  addTearDown(t.view.reset);
  // Le foto vanno caricate dal disco prima di disegnare (nei test il tempo è simulato e l'I/O vero
  // non avanza da solo): si mettono in cache con le stesse chiavi che useranno i widget.
  await t.runAsync(() async {
    for (final f in ['test_screens/esempio_farmacia.jpg', 'test_screens/esempio_fattura.jpg']) {
      final file = File(f);
      for (final ImageProvider prov in [
        FileImage(file),
        ResizeImage(FileImage(file), width: 160),
        ResizeImage(FileImage(file), width: 900),
      ]) {
        final done = Completer<void>();
        final stream = prov.resolve(ImageConfiguration.empty);
        final l = ImageStreamListener((_, __) => done.complete(), onError: (e, _) => done.complete());
        stream.addListener(l);
        await done.future.timeout(const Duration(seconds: 5), onTimeout: () {});
        stream.removeListener(l);
      }
    }
  });
  await t.pumpWidget(w);
  await t.pumpAndSettle();
  if (act != null) {
    await act();
    await t.pumpAndSettle();
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('schermate/$name.png'));
}

const phone = Size(390, 844), pc = Size(1366, 850);

void main() {
  setUpAll(() async {
    await _fonts();
    store = Store.memory();
    await store.setPeople(const [
      Person('Mario', 'RSSMRA80A01H501U', rel: 'dich'),
      Person('Anna', 'BNCNNA82C41H501X', rel: 'con'),
      Person('Luca', 'RSSLCU12M15H501Y', rel: 'fig'),
    ]);
    for (var i = 0; i < receipts.length; i++) {
      await store.upsert(_doc(i));
    }
    await store.saveProfile(CalcProfile('2026', {
      ...calcDefaults,
      's-income': '32000',
      // due righi del quadro C: lavoro a tempo determinato e pensione, ognuno con i suoi giorni
      's-crows': '[{"t":"2","d":true,"r":"24000"},{"t":"1","d":false,"r":"8000"}]',
      's-days': '200',
      's-days-p': '165',
      's-rit': '5400',
      's-altri': '2500',
      's-rit-d': '500',
      's-faba': '850',
      's-acc': '320',
      's-areg': '1.73',
      's-acom': '0.8',
      's-rate': '2022 20000 50',
    }));
    await store.markBackup();
  });

  // Tabella del controllo con il precompilato, con importi grandi: nulla deve uscire dallo schermo,
  // anche con il carattere ingrandito dal telefono.
  Widget tsTable(double scale) => Scaffold(
        body: MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: TsTable(
                  color: (s) => s == 'missing' ? Colors.red : (s == 'ok' ? Colors.teal : Colors.orange),
                  lines: const [
                    TsLine('2025-01-11', 'Farmacia Esempio', 12, 12, 'ok', flag: 'SI'),
                    TsLine('2025-01-18', 'Studio Medico Esempio con un nome molto lungo', 1234.56, 1200, 'diff',
                        flag: 'PARZ'),
                    TsLine('2025-03-12', 'Centro Diagnostico Esempio', 12345.67, null, 'missing', flag: 'SI'),
                    TsLine('2025-06-01', 'Ottica Esempio', null, 450, 'extra'),
                    TsLine('2025-07-02', 'Veterinario Esempio', 0, null, 'out', flag: 'NO'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
  testWidgets('telefono: tabella del controllo precompilato',
      (t) => _shot(t, 'telefono_9f_controllo_ts', _app(tsTable(1)), const Size(360, 640), 2));
  testWidgets('telefono: tabella del controllo, carattere grande',
      (t) => _shot(t, 'telefono_9g_controllo_ts_grande', _app(tsTable(1.3)), const Size(360, 640), 2));
  testWidgets('telefono: primo avvio', (t) async {
    final fresh = Store.memory();
    await _shot(t, 'telefono_0_primo_avvio', _app(AppShell(store: fresh)), phone, 2);
  });
  testWidgets(
      'telefono: persona con reddito',
      (t) => _shot(t, 'telefono_4b_persona', _app(AppShell(store: store)), phone, 2, act: () async {
            await t.tap(find.text('Persone'));
            await t.pumpAndSettle();
            await t.tap(find.text('Anna').last);
          }));
  testWidgets('telefono: documenti', (t) => _shot(t, 'telefono_1_documenti', _app(AppShell(store: store)), phone, 2));
  testWidgets(
      'telefono: documenti, dettaglio aperto',
      (t) => _shot(t, 'telefono_2_documenti_dettaglio', _app(AppShell(store: store)), phone, 2,
          act: () => t.tap(find.text('Dettaglio per rigo'))));
  testWidgets(
      'telefono: report',
      (t) =>
          _shot(t, 'telefono_3_report', _app(AppShell(store: store)), phone, 2, act: () => t.tap(find.text('Report'))));
  testWidgets(
      'telefono: persone',
      (t) => _shot(t, 'telefono_4_persone', _app(AppShell(store: store)), phone, 2,
          act: () => t.tap(find.text('Persone'))));
  testWidgets('telefono: verifica nuovo documento', (t) {
    final e = _doc(0)..id = 'nuovo';
    return _shot(t, 'telefono_5_verifica', _app(VerifyPage(store: store, expense: e, isNew: true)), phone, 2);
  });
  testWidgets('telefono: verifica, parte bassa', (t) {
    final e = _doc(3)..id = 'nuovo2';
    return _shot(t, 'telefono_6_verifica_basso', _app(VerifyPage(store: store, expense: e)), phone, 2,
        act: () => t.drag(find.byType(ListView).first, const Offset(0, -700)));
  });
  testWidgets('telefono: fattura con quota a carico del paziente e POS di traverso', (t) {
    const text = 'CENTRO DIAGNOSTICO SRL\nVia Roma 1 Torino\nP.IVA 01234567890\nFATTURA 1742 del 02/02/2026\n'
        'Esame ecografico 75,00\nTotale documento 75,00\nBancomat 40,00  Bonifico bancario ASSICURAZIONE 35,00';
    const pos = 'nexi\nMASTERCARD\nACQUISTO\nTML 06889671 STAN 014175\nIMPORTO EUR 48,88\nTRANSAZIONE APPROVATA';
    final an = analyze(text, known: store.people.map((x) => x.cf).toList(), year: 2026, posText: pos);
    final e = Expense(
      id: 'quota',
      createdAt: DateTime(2026, 2, 2),
      date: an.parsed.date ?? '',
      fiscalYear: 2026,
      type: an.parsed.type,
      category: an.parsed.category,
      amount: an.amount ?? 0,
      deductible: an.deductible,
      cf: 'RSSMRA80A01H501U',
      supplier: an.supplier,
      supplierVat: an.parsed.supplierVat,
      rawText: text,
      posText: an.posText,
      posAmount: an.parsed.pos?.amount,
    );
    return _shot(t, 'telefono_5b_quota_paziente', _app(VerifyPage(store: store, expense: e, isNew: true)), phone, 2,
        act: () => t.drag(find.byType(ListView).first, const Offset(0, -330)));
  });
  testWidgets('telefono: documento confermato', (t) {
    return _shot(t, 'telefono_6b_scheda', _app(VerifyPage(store: store, expense: _doc(0))), phone, 2);
  });
  testWidgets('telefono: modifica di un documento confermato', (t) {
    return _shot(t, 'telefono_6c_modifica', _app(VerifyPage(store: store, expense: _doc(0))), phone, 2, act: () async {
      await t.tap(find.text('Modifica'));
      await t.pumpAndSettle();
      await t.drag(find.byType(ListView).first, const Offset(0, -620));
    });
  });
  testWidgets('telefono: documenti, tema scuro',
      (t) => _shot(t, 'telefono_7_scuro', _app(AppShell(store: store), b: Brightness.dark), phone, 2));
  testWidgets(
      'PC: documenti con verifica',
      (t) => _shot(t, 'pc_1_documenti', _app(AppShell(store: store)), pc, 1,
          act: () => t.tap(find.text('FARMACIA CENTRALE').first)));
  testWidgets(
      'telefono: altro',
      (t) =>
          _shot(t, 'telefono_8_altro', _app(AppShell(store: store)), phone, 2, act: () => t.tap(find.text('Altro'))));
  testWidgets('PC: report',
      (t) => _shot(t, 'pc_2_report', _app(AppShell(store: store)), pc, 1, act: () => t.tap(find.text('Report'))));
  testWidgets('PC: persone',
      (t) => _shot(t, 'pc_3_persone', _app(AppShell(store: store)), pc, 1, act: () => t.tap(find.text('Persone'))));
  testWidgets(
      'telefono: calcolo 730',
      (t) => _shot(t, 'telefono_9_calcolo', _app(AppShell(store: store)), phone, 2,
          act: () => t.tap(find.text('Calcolo'))));
  testWidgets(
      'telefono: calcolo 730, grafico',
      (t) => _shot(t, 'telefono_9b_calcolo_anno', _app(AppShell(store: store)), phone, 2, act: () async {
            await t.tap(find.text('Calcolo'));
            await t.pumpAndSettle();
            await t.drag(find.byType(ListView).first, const Offset(0, -620));
          }));
  testWidgets(
      'telefono: calcolo 730, dati',
      (t) => _shot(t, 'telefono_9c_calcolo_simulazione', _app(AppShell(store: store)), phone, 2, act: () async {
            await t.tap(find.text('Calcolo'));
            await t.pumpAndSettle();
            await t.drag(find.byType(ListView).first, const Offset(0, -1500));
          }));
  testWidgets(
      'telefono: calcolo 730, redditi per quadro',
      (t) => _shot(t, 'telefono_9e_calcolo_redditi', _app(AppShell(store: store)), phone, 2, act: () async {
            await t.tap(find.text('Calcolo'));
            await t.pumpAndSettle();
            await t.drag(find.byType(ListView).first, const Offset(0, -330));
          }));
  testWidgets('PC: calcolo 730',
      (t) => _shot(t, 'pc_4_calcolo', _app(AppShell(store: store)), pc, 1, act: () => t.tap(find.text('Calcolo 730'))));
  testWidgets(
      'telefono: report, esportazione e precompilato',
      (t) => _shot(t, 'telefono_3b_report_strumenti', _app(AppShell(store: store)), phone, 2, act: () async {
            await t.tap(find.text('Report'));
            await t.pumpAndSettle();
            await t.drag(find.byType(ListView).first, const Offset(0, -4000));
          }));
  testWidgets(
      'telefono: report, documenti di ogni rigo',
      (t) => _shot(t, 'telefono_3c_report_dettaglio', _app(AppShell(store: store)), phone, 2, act: () async {
            await t.tap(find.text('Report'));
            await t.pumpAndSettle();
            await t.scrollUntilVisible(find.text('Mostra tutti i documenti'), 200);
            await t.tap(find.text('Mostra tutti i documenti'));
            await t.pumpAndSettle();
          }));
  testWidgets(
      'telefono: calcolo 730, grafico',
      (t) => _shot(t, 'telefono_9d_calcolo_grafico', _app(AppShell(store: store)), phone, 2, act: () async {
            await t.tap(find.text('Calcolo'));
            await t.pumpAndSettle();
            await t.drag(find.byType(ListView).first, const Offset(0, -2200));
          }));

  // stile "registro" (la proposta): le stesse schermate principali, per confrontarle
  const reg = 'registro';
  testWidgets('registro, telefono: documenti',
      (t) => _shot(t, 'registro_telefono_1_documenti', _app(AppShell(store: store), style: reg), phone, 2));
  testWidgets('registro, telefono: verifica nuovo documento', (t) {
    final e = _doc(0)..id = 'nuovo';
    return _shot(t, 'registro_telefono_5_verifica', _app(VerifyPage(store: store, expense: e, isNew: true), style: reg),
        phone, 2);
  });
  testWidgets(
      'registro, telefono: report',
      (t) => _shot(t, 'registro_telefono_3_report', _app(AppShell(store: store), style: reg), phone, 2,
          act: () => t.tap(find.text('Report'))));
  testWidgets(
      'registro, telefono: altro',
      (t) => _shot(t, 'registro_telefono_8_altro', _app(AppShell(store: store), style: reg), phone, 2,
          act: () => t.tap(find.text('Altro'))));
  testWidgets(
      'registro, telefono: documenti, tema scuro',
      (t) => _shot(
          t, 'registro_telefono_7_scuro', _app(AppShell(store: store), b: Brightness.dark, style: reg), phone, 2));
  testWidgets(
      'registro, PC: documenti con verifica',
      (t) => _shot(t, 'registro_pc_1_documenti', _app(AppShell(store: store), style: reg), pc, 1,
          act: () => t.tap(find.text('FARMACIA CENTRALE').first)));
}
