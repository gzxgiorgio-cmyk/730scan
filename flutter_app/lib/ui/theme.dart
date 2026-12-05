import 'package:flutter/material.dart';

/// Colori della web app (chiaro e scuro), usati in tutte le schermate.
@immutable
class Palette extends ThemeExtension<Palette> {
  final Color bg, surface, raise, ink, muted, line, primary, onPrimary, accent, ok, bad, warnBg, badBg, ded, tint;
  const Palette({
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

  /// Colori principali della web app: chiave → (chiaro, scuro), con il colore del testo sopra.
  static const accents = <String, ((Color, Color), (Color, Color), String)>{
    'teal': ((Color(0xFF0A7A6C), Color(0xFFFFFFFF)), (Color(0xFF2ED3BD), Color(0xFF04201B)), 'Verde acqua'),
    'blue': ((Color(0xFF1F67B8), Color(0xFFFFFFFF)), (Color(0xFF6AAEEA), Color(0xFF06223B)), 'Azzurro'),
    'green': ((Color(0xFF2F7A4A), Color(0xFFFFFFFF)), (Color(0xFF8CC59A), Color(0xFF0C2314)), 'Salvia'),
    'violet': ((Color(0xFF6B50B8), Color(0xFFFFFFFF)), (Color(0xFFB4A3E8), Color(0xFF1C1238)), 'Lavanda'),
    'rose': ((Color(0xFFB84A36), Color(0xFFFFFFFF)), (Color(0xFFF09A8A), Color(0xFF3A1209)), 'Corallo'),
  };

  /// Tavolozza chiara o scura con il colore principale scelto.
  static Palette of(Brightness b, String accent) {
    final base = b == Brightness.dark ? dark : light;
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

const fontBody = 'Plex';
const fontHead = 'PlexCond';
const fontMono = 'PlexMono';

ThemeData buildTheme(Palette p, Brightness b) {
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
      titleTextStyle: TextStyle(fontFamily: fontHead, fontWeight: FontWeight.w600, fontSize: 22, color: p.primary),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.raise,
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
        textStyle: const TextStyle(fontFamily: fontBody, fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.primary,
        side: BorderSide(color: p.primary),
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontFamily: fontBody, fontWeight: FontWeight.w600, fontSize: 15),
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
