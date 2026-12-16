import 'package:flutter/material.dart';

/// Colori della web app (chiaro e scuro), usati in tutte le schermate.
@immutable
class Palette extends ThemeExtension<Palette> {
  final Color bg, surface, raise, ink, muted, line, primary, onPrimary, accent, ok, bad, warnBg, badBg, ded, tint;

  /// Stile "registro" (la proposta del 2026): caratteri Inter e Manrope, etichette senza maiuscolo, riepilogo a
  /// tinta piena. Con false è lo stile classico.
  final bool registro;

  /// Arrotondamento di schede e chip.
  double get rCard => registro ? 16 : 14;
  double get rChip => registro ? 6 : 20;
  const Palette({
    this.registro = false,
    required this.bg,
    required this.surface,
    required this.raise,
    required this.ink,
    required this.muted,
    required this.line,
    required this.primary,
    required this.onPrimary,
    required this.accent,
    required this.ok,
    required this.bad,
    required this.warnBg,
    required this.badBg,
    required this.ded,
    required this.tint,
  });

  static const light = Palette(
    bg: Color(0xFFF1EFE9),
    surface: Color(0xFFFFFFFF),
    raise: Color(0xFFF6F4EE),
    ink: Color(0xFF19222A),
    muted: Color(0xFF55626F),
    line: Color(0xFFD5D1C6),
    primary: Color(0xFF0A7A6C),
    onPrimary: Color(0xFFFFFFFF),
    accent: Color(0xFFA65D00),
    ok: Color(0xFF1B8A4F),
    bad: Color(0xFFC0392B),
    warnBg: Color(0xFFFFF0CC),
    badBg: Color(0xFFFBE2DE),
    ded: Color(0xFF1D5FC0),
    tint: Color(0xFFDDF1EA),
  );

  static const dark = Palette(
    bg: Color(0xFF0A0E13),
    surface: Color(0xFF131A22),
    raise: Color(0xFF1A2330),
    ink: Color(0xFFE9EEF4),
    muted: Color(0xFF8C9BB0),
    line: Color(0xFF243142),
    primary: Color(0xFF2ED3BD),
    onPrimary: Color(0xFF04201B),
    accent: Color(0xFFF4B447),
    ok: Color(0xFF52D18C),
    bad: Color(0xFFFF7D70),
    warnBg: Color(0xFF2B2412),
    badBg: Color(0xFF2F1A1A),
    ded: Color(0xFF6AB0FF),
    tint: Color(0xFF15262B),
  );

  /// Stessa tavolozza con un altro colore principale (e la tinta di sfondo che ne deriva).
  Palette withPrimary(Color primary, Color onPrimary) => Palette(
        registro: registro,
        bg: bg,
        surface: surface,
        raise: raise,
        ink: ink,
        muted: muted,
        line: line,
        primary: primary,
        onPrimary: onPrimary,
        accent: accent,
        ok: ok,
        bad: bad,
        warnBg: warnBg,
        badBg: badBg,
        ded: ded,
        tint: Color.lerp(surface, primary, 0.14)!,
      );

  /// Stile registro, chiaro e scuro.
  static const registroLight = Palette(
    registro: true,
    bg: Color(0xFFF5F6F8),
    surface: Color(0xFFFFFFFF),
    raise: Color(0xFFF0F2F5),
    ink: Color(0xFF141B2D),
    muted: Color(0xFF5B6478),
    line: Color(0xFFE3E6EC),
    primary: Color(0xFF23408E),
    onPrimary: Color(0xFFFFFFFF),
    accent: Color(0xFFB45309),
    ok: Color(0xFF1B7F4B),
    bad: Color(0xFFB42318),
    warnBg: Color(0xFFFFF4E5),
    badBg: Color(0xFFFDECEA),
    ded: Color(0xFF0F766E),
    tint: Color(0xFFE9EDF6),
  );

  static const registroDark = Palette(
    registro: true,
    bg: Color(0xFF0E131C),
    surface: Color(0xFF161D29),
    raise: Color(0xFF1C2433),
    ink: Color(0xFFE7EBF2),
    muted: Color(0xFF98A2B5),
    line: Color(0xFF263042),
    primary: Color(0xFF8FA8F0),
    onPrimary: Color(0xFF0E1A3D),
    accent: Color(0xFFF2B261),
    ok: Color(0xFF5BD08E),
    bad: Color(0xFFFF8A80),
    warnBg: Color(0xFF2E2414),
    badBg: Color(0xFF331B1B),
    ded: Color(0xFF4FD1C5),
    tint: Color(0xFF1B2540),
  );

  /// Colori per ciò che sta sopra il riepilogo a tinta piena dello stile registro (testo chiaro su blu).
  Palette onSolid() {
    final darkText = ThemeData.estimateBrightnessForColor(onPrimary) == Brightness.dark;
    return Palette(
      registro: registro,
      bg: primary,
      surface: primary,
      raise: primary,
      ink: onPrimary,
      muted: onPrimary.withValues(alpha: 0.82),
      line: onPrimary.withValues(alpha: 0.25),
      primary: onPrimary,
      onPrimary: primary,
      accent: darkText ? const Color(0xFF7A3E00) : const Color(0xFFFFD28A),
      ok: onPrimary,
      bad: darkText ? const Color(0xFF8A1C12) : const Color(0xFFFFC2BA),
      warnBg: warnBg,
      badBg: badBg,
      ded: darkText ? const Color(0xFF0B4F4A) : const Color(0xFFBFEDE8),
      tint: onPrimary.withValues(alpha: 0.14),
    );
  }

  /// Colori principali della web app: chiave → (chiaro, scuro), con il colore del testo sopra.
  static const accents = <String, ((Color, Color), (Color, Color), String)>{
    'teal': ((Color(0xFF0A7A6C), Color(0xFFFFFFFF)), (Color(0xFF2ED3BD), Color(0xFF04201B)), 'Verde acqua'),
    'blue': ((Color(0xFF1F67B8), Color(0xFFFFFFFF)), (Color(0xFF6AAEEA), Color(0xFF06223B)), 'Azzurro'),
    'green': ((Color(0xFF2F7A4A), Color(0xFFFFFFFF)), (Color(0xFF8CC59A), Color(0xFF0C2314)), 'Salvia'),
    'violet': ((Color(0xFF6B50B8), Color(0xFFFFFFFF)), (Color(0xFFB4A3E8), Color(0xFF1C1238)), 'Lavanda'),
    'rose': ((Color(0xFFB84A36), Color(0xFFFFFFFF)), (Color(0xFFF09A8A), Color(0xFF3A1209)), 'Corallo'),
  };

  /// Colori principali tra cui scegliere nello stile [style]: nel registro il primo è il blu inchiostro.
  static Map<String, ((Color, Color), (Color, Color), String)> accentsFor(String style) => style == 'registro'
      ? {
          'teal': (
            (registroLight.primary, registroLight.onPrimary),
            (registroDark.primary, registroDark.onPrimary),
            'Blu inchiostro'
          ),
          for (final e in accents.entries)
            if (e.key != 'teal') e.key: e.value,
        }
      : accents;

  /// Tavolozza chiara o scura con il colore principale scelto, nello stile [style].
  static Palette of(Brightness b, String accent, [String style = 'classico']) {
    final reg = style == 'registro';
    final base = b == Brightness.dark ? (reg ? registroDark : dark) : (reg ? registroLight : light);
    final a = accents[accent];
    if (a == null || accent == 'teal') return base;
    final c = b == Brightness.dark ? a.$2 : a.$1;
    return base.withPrimary(c.$1, c.$2);
  }

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) => t < 0.5 ? this : (other as Palette? ?? this);
}

extension PaletteOf on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>()!;
}

/// Stile dell'ultimo tema costruito: i caratteri qui sotto lo seguono, così ogni schermata usa quelli
/// dello stile scelto senza doverlo sapere.
bool _registro = false;

String get fontBody => _registro ? 'Inter' : 'Plex';
String get fontHead => _registro ? 'Manrope' : 'PlexCond';
String get fontMono => _registro ? 'Inter' : 'PlexMono';

ThemeData buildTheme(Palette p, Brightness b) {
  _registro = p.registro;
  final scheme = ColorScheme(
    brightness: b,
    primary: p.primary,
    onPrimary: p.onPrimary,
    secondary: p.accent,
    onSecondary: p.onPrimary,
    error: p.bad,
    onError: Colors.white,
    surface: p.surface,
    onSurface: p.ink,
    surfaceContainerHighest: p.raise,
    outline: p.line,
    outlineVariant: p.line,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: fontBody, brightness: b);
  final field = OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.line));
  return base.copyWith(
    extensions: [p],
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.surface,
    dividerColor: p.line,
    textTheme: base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink),
    appBarTheme: AppBarTheme(
      backgroundColor: p.surface,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: p.line)),
      titleTextStyle: p.registro
          ? TextStyle(fontFamily: fontHead, fontWeight: FontWeight.w700, fontSize: 20, color: p.ink)
          : TextStyle(fontFamily: fontHead, fontWeight: FontWeight.w600, fontSize: 22, color: p.primary),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.registro ? p.surface : p.raise,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(borderSide: BorderSide(color: p.primary, width: 1.6)),
      labelStyle: TextStyle(color: p.muted),
      hintStyle: TextStyle(color: p.muted.withValues(alpha: 0.7)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.primary,
        foregroundColor: p.onPrimary,
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: TextStyle(fontFamily: fontBody, fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.primary,
        side: BorderSide(color: p.primary),
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: TextStyle(fontFamily: fontBody, fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.primary)),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.primary : null),
    ),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: p.ink),
    dialogTheme: DialogThemeData(backgroundColor: p.surface),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.surface),
  );
}
