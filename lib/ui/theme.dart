import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

// The look of the iPad app (ios/Maus/Theme.swift and ios/One/Root.swift in oc-next): warm paper and ink. Every other colour belongs
// to an oracle (Tint) or says how something stands: waiting, wrong, done.

/// The colours, by day or at night: `final t = T.of(context);`. The measures are the same in both, and static.
class T extends ThemeExtension<T> {
  const T._({
    required this.isDark,
    required this.page,
    required this.side,
    required this.raised,
    required this.card,
    required this.sheet,
    required this.chosen,
    required this.text,
    required this.text2,
    required this.accent,
    required this.accentText,
    required this.onInk,
    required this.codeBlock,
    required this.needs,
    required this.needsDot,
    required this.danger,
    required this.success,
    required this.working,
    required this.done,
  });

  static const light = T._(
    isDark: false,
    page: Color(0xFFFFFFFF),
    side: Color(0xFFF2F1EE),
    raised: Color(0xFFE1E0DB),
    card: Color(0xFFEEEDE9),
    sheet: Color(0xFFFFFFFF),
    chosen: Color(0xFFFFFFFF),
    text: Color(0xFF0B0B0C),
    text2: Color(0xFF5F5F60),
    accent: Color(0xFF126FD4),
    accentText: Color(0xFF0B63C1),
    onInk: Color(0xFFFFFFFF),
    codeBlock: Color(0xFFE3E2DD),
    needs: Color(0xFF8F5300),
    needsDot: Color(0xFFE08600),
    danger: Color(0xFFB91F2A),
    success: Color(0xFF006F3D),
    working: Color(0xFFA86400),
    done: Color(0xFF0B7682),
  );

  static const dark = T._(
    isDark: true,
    page: Color(0xFF171717),
    side: Color(0xFF0E0E0E),
    raised: Color(0xFF262626),
    card: Color(0xFF212121),
    sheet: Color(0xFF1F1F1F),
    chosen: Color(0xFF4A4A4A),
    text: Color(0xFFF5F5F5),
    text2: Color(0xFFAAAAAA),
    accent: Color(0xFF1084FE),
    accentText: Color(0xFF7FC0FF),
    onInk: Color(0xFF171717),
    codeBlock: Color(0xFF151515),
    needs: Color(0xFFFF9F0A),
    needsDot: Color(0xFFFF9F0A),
    danger: Color(0xFFFF6E7D),
    success: Color(0xFF38D591),
    working: Color(0xFFE5B454),
    done: Color(0xFF5CC3CE),
  );

  static T of(BuildContext context) => Theme.of(context).extension<T>() ?? (Theme.of(context).brightness == Brightness.dark ? dark : light);

  final bool isDark;

  /// [page]: the chat. [side]: the paper everything else lies on: the list, sheets, the details. [raised]: the open chat in the list.
  /// [card]: an answer. [sheet]: what lies on the paper: rows that belong together, a card that asks. [chosen]: the one that is on, of a few
  final Color page, side, raised, card, sheet, chosen;

  /// [text2]: the second voice. [onInk]: words on a ground of [text]
  final Color text, text2, accent, accentText, onInk, codeBlock;

  /// [needs] is for words, [needsDot] for a mark. [working] and [done]: herdr's colours for a pane
  final Color needs, needsDot, danger, success, working, done;

  /// the ink, thinned: grounds of buttons 0.07, pressed 0.12, hair lines 0.1
  Color ink(double a) => text.withValues(alpha: a);

  /// the one filled button at the foot of a form while it is off
  Color get inkOff => ink(isDark ? 0.12 : 0.06);

  /// what an oracle's own colour (SoulLook.color) becomes here
  Tint tint(int color) => Tint.of(color, isDark: isDark);

  /// What a swipe uncovers under a row: white is written on it, by day and at night.
  static const swipeRead = Color(0xFF126FD4), swipePin = Color(0xFFA86400), swipeMute = Color(0xFF6E5FA8), swipeHide = Color(0xFF6B6B6D);

  /// Round corners: inside a card; small rows, tiles and pictures; a card, a bubble, a row; the text field; in a run of bubbles.
  static const double inner = 12, small = 16, corner = 20, field = 26, tight = 7;

  /// what a finger gets, at least; and how far words stand from the edge of a card or a page
  static const double touch = 44, edge = 16;

  /// how wide: the list beside a chat (in a narrow window, and in any other), the details, and a column one can read
  static const double listNarrow = 300, list = 340, details = 330, reading = 640;

  /// From this width on the details stand beside the chat.
  static const double roomy = 1100;

  /// For a page that lies over the dimmed chat: at night a step lighter than the list beside it, else it would have no edge.
  T get lifted => isDark ? copyWith(side: const Color(0xFF181818), sheet: const Color(0xFF272727)) : this;

  /// for somebody who asked the system for more contrast
  T get clear => copyWith(text2: isDark ? const Color(0xFFD6D6D6) : const Color(0xFF3A3A3B));

  @override
  T copyWith({Color? side, Color? sheet, Color? text2}) => T._(
    isDark: isDark,
    page: page,
    side: side ?? this.side,
    raised: raised,
    card: card,
    sheet: sheet ?? this.sheet,
    chosen: chosen,
    text: text,
    text2: text2 ?? this.text2,
    accent: accent,
    accentText: accentText,
    onInk: onInk,
    codeBlock: codeBlock,
    needs: needs,
    needsDot: needsDot,
    danger: danger,
    success: success,
    working: working,
    done: done,
  );

  /// Day and night change at once: between them lies a grey on which nothing can be read.
  @override
  T lerp(T? other, double t) => other == null || t < 0.5 ? this : other;
}

/// Everything inside lies over the chat: a sheet, a dialog.
class Lifted extends StatelessWidget {
  const Lifted({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(extensions: [T.of(context).lifted]),
    child: child,
  );
}

/// One scale for all words: 28 and 22 for titles, 17 for reading, 15 beside it, 13 for what is small. How tall a line is depends on its
/// letters: Thai has marks above and below.
@immutable
class Role {
  const Role(this.size, this.weight, {required this.line, required this.thai, this.isMono = false});
  final double size, line, thai;
  final FontWeight weight;
  final bool isMono;

  static const title = Role(28, FontWeight.w700, line: 34, thai: 40);
  static const heading = Role(22, FontWeight.w700, line: 28, thai: 33);
  static const name = Role(17, FontWeight.w600, line: 22, thai: 26);
  static const body = Role(17, FontWeight.w400, line: 22, thai: 26);

  /// messages
  static const chat = Role(17, FontWeight.w400, line: 23, thai: 28);
  static const button = Role(16, FontWeight.w600, line: 21, thai: 25);
  static const label = Role(15, FontWeight.w500, line: 20, thai: 23);
  static const preview = Role(15, FontWeight.w400, line: 20, thai: 23);
  static const small = Role(13, FontWeight.w400, line: 18, thai: 20);
  static const code = Role(14, FontWeight.w400, line: 20, thai: 23, isMono: true);

  Role weigh(FontWeight w) => Role(size, w, line: line, thai: thai, isMono: isMono);

  static final _thai = RegExp('[\u0E00-\u0E7F]');
  static bool isThai(String s) => s.contains(_thai);

  /// [of]: the words it is for, so that the line is as tall as they need. Without them it is as tall as Thai needs.
  TextStyle style(Color color, {String? of}) {
    final needsRoom = of == null || isThai(of);
    return TextStyle(
      fontSize: size,
      fontWeight: weight,
      height: (needsRoom ? thai : line) / size,
      leadingDistribution: TextLeadingDistribution.even,
      letterSpacing: isMono || needsRoom ? 0 : _tracking,
      color: color,
      fontFamily: isMono ? _mono : null,
      fontFamilyFallback: isMono ? const ['SF Mono', 'Menlo', 'Consolas', 'DejaVu Sans Mono', 'monospace'] : null,
    );
  }

  static bool get _isApple => defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS;
  static String get _mono => _isApple ? 'Menlo' : 'monospace';

  /// Apple's letters stand closer the larger they are; its own apps do that by themselves, Flutter does not.
  double get _tracking => !_isApple
      ? 0
      : switch (size) {
          >= 28 => 0.38,
          >= 22 => -0.26,
          >= 17 => -0.43,
          >= 16 => -0.31,
          >= 15 => -0.23,
          _ => -0.08,
        };
}

/// Words in a role. They grow with the text size of the system, like every Text.
class Txt extends StatelessWidget {
  const Txt(this.words, this.role, {super.key, this.color, this.lines, this.align});
  final String words;
  final Role role;

  /// T.text when nothing is said
  final Color? color;

  /// the most lines, with … at the end; null for as many as it takes
  final int? lines;
  final TextAlign? align;
  @override
  Widget build(BuildContext context) => Text(
    words,
    style: role.style(color ?? T.of(context).text, of: words),
    maxLines: lines,
    overflow: lines == null ? null : TextOverflow.ellipsis,
    textAlign: align,
  );
}

/// What an oracle's own colour becomes: the person's bubble in its chat, the one filled button, its name and the ring of its face.
class Tint {
  const Tint._({required this.bubble, required this.fill, required this.onFill, required this.name});
  final Color bubble, fill, onFill, name;
  static final Map<(int, bool), Tint> _made = {};

  static Tint of(int color, {required bool isDark}) => _made[(color, isDark)] ??= _make(Color(color | 0xFF000000), isDark);

  static Tint _make(Color c, bool isDark) {
    const white = Color(0xFFFFFFFF), night = Color(0xFF171717);
    final hue = HSVColor.fromColor(c).hue;
    // a yellow darkened until white reads on it turns to mud: it stays yellow and gets dark letters
    final isYellow = hue >= 42 && hue <= 72 && c.computeLuminance() > 0.25;
    return Tint._(
      bubble: isDark ? _mix(night, c, 0.30) : _mix(white, c, 0.20),
      fill: isYellow ? c : _until(c, white, const Color(0xFF000000), 4.6, 0.04),
      onFill: isYellow ? const Color(0xFF101410) : white,
      name: isDark ? _until(c, night, white, 4.5, 0.06) : _until(c, const Color(0xFFF2F1EE), const Color(0xFF000000), 4.5, 0.06),
    );
  }

  static Color _mix(Color a, Color b, double part) => Color.lerp(a, b, part)!;

  /// [c] moved towards [to] in small steps until it can be read on [ground], or the other way round
  static Color _until(Color c, Color ground, Color to, double ratio, double step) {
    for (var i = 0; i < 60 && contrast(c, ground) < ratio; i++) {
      c = _mix(c, to, step);
    }
    return c;
  }
}

/// WCAG, 1 to 21: 4.5 for words, 3 for signs
double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

/// [isClear]: more contrast, for MaterialApp.highContrastTheme and highContrastDarkTheme
ThemeData appTheme(Brightness brightness, {bool isClear = false}) {
  final base = brightness == Brightness.dark ? T.dark : T.light, t = isClear ? base.clear : base;
  final edge = BorderSide(color: t.text, width: 2);
  final ring = ButtonStyle(side: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? edge : null));
  return ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: t.accent,
      onPrimary: Colors.white,
      secondary: t.accentText,
      onSecondary: t.onInk,
      error: t.danger,
      onError: t.onInk,
      surface: t.page,
      onSurface: t.text,
      onSurfaceVariant: t.text2,
      surfaceContainerLow: t.side,
      surfaceContainer: t.sheet,
      surfaceContainerHigh: t.sheet,
      surfaceContainerHighest: t.raised,
      outline: t.ink(0.3),
      outlineVariant: t.ink(0.1),
      surfaceTint: Colors.transparent,
    ),
    scaffoldBackgroundColor: t.page,
    canvasColor: t.side,
    // (an iPad shows that something is pressed, and makes no waves)
    splashFactory: NoSplash.splashFactory,
    highlightColor: t.ink(0.08),
    hoverColor: t.ink(0.05),
    focusColor: t.ink(0.1),
    dividerTheme: DividerThemeData(color: t.ink(0.1), thickness: 0.5, space: 0.5),
    iconTheme: IconThemeData(color: t.text, size: 22),
    appBarTheme: AppBarTheme(
      backgroundColor: t.page,
      foregroundColor: t.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: Role.name.style(t.text),
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: t.accent, selectionColor: t.accent.withValues(alpha: 0.3), selectionHandleColor: t.accent),
    // where the keys are: a shade alone is not seen from a sofa
    filledButtonTheme: FilledButtonThemeData(style: ring),
    outlinedButtonTheme: OutlinedButtonThemeData(style: ring),
    textButtonTheme: TextButtonThemeData(style: ring),
    iconButtonTheme: IconButtonThemeData(style: ring),
    extensions: [t],
  );
}
