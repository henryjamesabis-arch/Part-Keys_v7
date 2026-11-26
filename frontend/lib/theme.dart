import 'package:flutter/material.dart';

/// Park Keys liquid-glass look: frosted translucent panels with a thin light rim and soft shadows,
/// laid over the terminal photo. Muted neutral palette with one calm green for actions.
class PK {
  final Color page, card, nav, ink, mut, ln, g, d, on, okbg, amb, ambbg, red, fill, glow1, glow2, shadow;

  /// [edge] is the thin frosted rim of glass panels; [sun] is the main action colour (muted green) with its text colour.
  final Color edge, sun, sunInk;
  const PK({
    required this.page,
    required this.card,
    required this.nav,
    required this.ink,
    required this.mut,
    required this.ln,
    required this.g,
    required this.d,
    required this.on,
    required this.okbg,
    required this.amb,
    required this.ambbg,
    required this.red,
    required this.fill,
    required this.glow1,
    required this.glow2,
    required this.edge,
    required this.sun,
    required this.sunInk,
    required this.shadow,
  });

  static const dark = PK(
    page: Color(0xFF0F1517),
    card: Color(0x26FFFFFF),
    nav: Color(0x33FFFFFF),
    ink: Color(0xFFF1F5F4),
    mut: Color(0xFFADBBBE),
    ln: Color(0x26FFFFFF),
    g: Color(0xFF7FD6B0),
    d: Color(0xFFF8FBFA),
    on: Color(0xFF0F1517),
    okbg: Color(0x337FD6B0),
    amb: Color(0xFFE3A07C),
    ambbg: Color(0x26E3A07C),
    red: Color(0xFFFF9188),
    fill: Color(0x14FFFFFF),
    glow1: Color(0x00000000),
    glow2: Color(0x00000000),
    edge: Color(0x40FFFFFF),
    sun: Color(0xFF3E8A70),
    sunInk: Color(0xFFFFFFFF),
    shadow: Color(0x66000000),
  );

  static const light = PK(
    page: Color(0xFFE9EEED),
    card: Color(0xB8FFFFFF),
    nav: Color(0x99FFFFFF),
    ink: Color(0xFF1F2B2D),
    mut: Color(0xFF53646A),
    ln: Color(0x331F2B2D),
    g: Color(0xFF2B6650),
    d: Color(0xFF1F2B2D),
    on: Color(0xFFFFFFFF),
    okbg: Color(0x262B6650),
    amb: Color(0xFF9A5A2E),
    ambbg: Color(0x26B5703C),
    red: Color(0xFFB3362F),
    fill: Color(0x141F2B2D),
    glow1: Color(0x00000000),
    glow2: Color(0x00000000),
    edge: Color(0xCCFFFFFF),
    sun: Color(0xFF2F6B57),
    sunInk: Color(0xFFFFFFFF),
    shadow: Color(0x2E1F3A3D),
  );

  static PK of(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? dark : light;
}

/// Colours taken from the six tricycles of the artwork (used for route tiles and decorations).
const trikeColors = <Color>[
  Color(0xFFD32F2F), // red
  Color(0xFF2F5BBA), // blue
  Color(0xFF4FA84A), // green
  Color(0xFFE07B39), // orange
  Color(0xFF1F6B3A), // forest green
  Color(0xFF9C27B0), // purple
];

/// The six tricycle pictures, in the same order as [trikeColors].
const trikeAssets = <String>[
  'assets/trikes/trike_red.png',
  'assets/trikes/trike_blue.png',
  'assets/trikes/trike_green.png',
  'assets/trikes/trike_orange.png',
  'assets/trikes/trike_forest.png',
  'assets/trikes/trike_purple.png',
];

/// Kept for the screens that still use a gradient (muted green).
const heroGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF2F6B57), Color(0xFF3E8A70)],
);

ThemeData buildTheme(Brightness b) {
  final p = b == Brightness.dark ? PK.dark : PK.light;
  final base = ThemeData(brightness: b, useMaterial3: true);
  OutlineInputBorder border(Color c, double w) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
  return base.copyWith(
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: p.page,
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2F6B57), brightness: b).copyWith(
      primary: p.g,
      onPrimary: p.on,
      surface: p.page,
      onSurface: p.ink,
    ),
    textTheme: base.textTheme.apply(bodyColor: p.ink, displayColor: p.d),
    dividerColor: p.ln,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      hintStyle: TextStyle(color: p.mut),
      border: border(p.edge, 1),
      enabledBorder: border(p.edge, 1),
      focusedBorder: border(p.g, 1.6),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.ink,
      contentTextStyle: TextStyle(color: p.page, fontWeight: FontWeight.w700),
    ),
  );
}

/// Readable text colour on top of one of the tricycle colours.
Color onTrike(Color c) => c.computeLuminance() > .38 ? const Color(0xFF1B1B3A) : Colors.white;

/// Which tricycle (picture + colour) belongs to a route / person.
int trikeIndexFor(int id) => (id.abs()) % trikeColors.length;
