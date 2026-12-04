import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/store.dart';
import 'ocr/ocr_service.dart';
import 'ui/app_shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await Store.open();
  // il motore di lettura si prepara in sottofondo mentre si guarda l'archivio
  OcrService.instance.warmUp().catchError((Object _) {});
  runApp(Scan730App(store: store));
}

class Scan730App extends StatelessWidget {
  final Store store;
  final ThemeMode themeMode;
  const Scan730App({super.key, required this.store, this.themeMode = ThemeMode.system});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) => _app(switch (store.look) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => themeMode,
        }),
      );

  Widget _app(ThemeMode mode) => MaterialApp(
        title: '730 Scan',
        debugShowCheckedModeBanner: false,
        locale: const Locale('it'),
        supportedLocales: const [Locale('it')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        themeMode: mode,
        theme: buildTheme(Palette.light, Brightness.light),
        darkTheme: buildTheme(Palette.dark, Brightness.dark),
        home: AppShell(store: store),
      );
}
