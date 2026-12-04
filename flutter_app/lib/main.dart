import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/store.dart';
import 'ocr/ocr_service.dart';
import 'ui/archive_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await Store.open();
  // il motore di lettura si prepara in sottofondo mentre si guarda l'archivio
  OcrService.instance.warmUp().catchError((Object _) {});
  runApp(Scan730App(store: store));
}

class Scan730App extends StatelessWidget {
  final Store store;
  const Scan730App({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2BB39A), brightness: Brightness.dark).copyWith(
      surface: const Color(0xFF0A0E13),
    );
    return MaterialApp(
      title: '730 Scan',
      debugShowCheckedModeBanner: false,
      locale: const Locale('it'),
      supportedLocales: const [Locale('it')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF0A0E13),
        inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: true),
      ),
      home: ArchivePage(store: store),
    );
  }
}
