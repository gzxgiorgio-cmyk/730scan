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
        theme: buildTheme(Palette.of(Brightness.light, store.accent, store.style), Brightness.light),
        darkTheme: buildTheme(Palette.of(Brightness.dark, store.accent, store.style), Brightness.dark),
        // dimensione del testo scelta nell'app, oltre a quella del sistema
        builder: (context, child) {
          final f = switch (store.textSize) {
            'l' => 18 / 16,
            'xl' => 20 / 16,
            _ => 1.0,
          };
          if (f == 1.0) return child!;
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(textScaler: TextScaler.linear(mq.textScaler.scale(16) / 16 * f)),
            child: child!,
          );
        },
        home: AppShell(store: store),
      );
}
