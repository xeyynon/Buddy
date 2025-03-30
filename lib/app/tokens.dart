// Design tokens: the only file in lib/ that may hold colour literals
// (checked by test/app/ui_guard_test.dart). Components use the semantic roles
// in [AppColors] through `AppColors.of(context)`, never the raw palette.
import 'package:flutter/material.dart';

/// Raw palette. Neutral paper-and-ink greys plus one ink-blue accent, one amber
/// for "check this" and one red for failures. Never used by widgets directly.
abstract final class _Palette {
  // Light
  static const paper = Color(0xFFF4F4F1);
  static const white = Color(0xFFFFFFFF);
  static const paper2 = Color(0xFFE9E9E5);
  static const ink = Color(0xFF1B1C1E);
  static const inkMuted = Color(0xFF52545A);
  static const line = Color(0xFFD5D5D0);
  static const fieldLine = Color(0xFF7C7E84);
  static const grey500 = Color(0xFF6E7075);
  static const blue700 = Color(0xFF1C4C8C);
  static const amber800 = Color(0xFF8A4A00);
  static const red700 = Color(0xFFB3261E);

  // Dark (neutral charcoal, no navy)
  static const charcoal = Color(0xFF121314);
  static const charcoal1 = Color(0xFF1C1D1F);
  static const charcoal2 = Color(0xFF27282B);
  static const fog = Color(0xFFECECEE);
  static const fogMuted = Color(0xFFA9AAAF);
  static const lineDark = Color(0xFF3A3B3F);
  static const fieldLineDark = Color(0xFF85878D);
  static const grey400 = Color(0xFF85878C);
  static const blue200 = Color(0xFF9DBFF2);
  static const blue950 = Color(0xFF0E1E36);
  static const amber200 = Color(0xFFF2B65A);
  static const red200 = Color(0xFFF2B8B5);

  // Theme accents (user request 2026-12-09), from the Pantone chart at
  // pantone-colours.com: on-screen approximations, not official Pantone values
  // (MD/research/pantone_palette.md). Light: white text on it; dark: charcoal
  // text on it. Reds, oranges and yellows are left out: red = failure,
  // amber = check.
  static const blue286 = Color(0xFF0038A8);
  static const blue278 = Color(0xFF99BADD);
  static const teal3165 = Color(0xFF00565B);
  static const teal325 = Color(0xFF56C9C1);
  static const violet2736 = Color(0xFF4930AD);
  static const violet942 = Color(0xFFC1AEE7);
  static const green350 = Color(0xFF234F33);
  static const green346 = Color(0xFF70CE9B);
}

/// The colour themes a student can pick in Settings. Only the accent changes
/// (main button, links, focus, selected controls); paper, ink, "check" amber
/// and failure red stay, so their meaning never moves.
enum AppAccent {
  ink('Ink'),
  blue('Blue'),
  teal('Teal'),
  violet('Violet'),
  green('Green');

  const AppAccent(this.label);

  /// Name shown in Settings (never "Pantone": a trademark).
  final String label;

  static AppAccent byName(String? name) =>
      AppAccent.values.firstWhere((a) => a.name == name, orElse: () => AppAccent.ink);
}

/// Semantic colour roles. Each has a "never for" rule (UI-161).
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.page,
    required this.surface,
    required this.surfaceRaised,
    required this.ink,
    required this.inkMuted,
    required this.line,
    required this.fieldLine,
    required this.navIdle,
    required this.accent,
    required this.onAccent,
    required this.warnInk,
    required this.errorInk,
  });

  /// Screen background. Never for cards.
  final Color page;

  /// Cards and sheets; separated from [page] by tone, no border or shadow.
  final Color surface;

  /// Pressed / selected rows only. Never a status fill.
  final Color surfaceRaised;

  /// Body text and icons.
  final Color ink;

  /// Secondary text (times of past classes, captions). Still >= 4.5:1.
  final Color inkMuted;

  /// Dividers only. Never a field edge (too faint, UI-36).
  final Color line;

  /// Text-field and outlined-button edges (>= 3:1 on page and surface).
  final Color fieldLine;

  /// Idle tab labels and icons: >= 4.5:1 on surface and >= 3:1 against the
  /// selected tab's [ink] (UI-171). Never body text.
  final Color navIdle;

  /// Primary action, focus, links. Never a card or section fill.
  final Color accent;

  /// Text and icons on [accent].
  final Color onAccent;

  /// "Check this" words and warning icons. Never a fill.
  final Color warnInk;

  /// Failures only (import failed, unreadable data). Never a fill.
  final Color errorInk;

  static const light = AppColors(
    page: _Palette.paper,
    surface: _Palette.white,
    surfaceRaised: _Palette.paper2,
    ink: _Palette.ink,
    inkMuted: _Palette.inkMuted,
    line: _Palette.line,
    fieldLine: _Palette.fieldLine,
    navIdle: _Palette.grey500,
    accent: _Palette.blue700,
    onAccent: _Palette.white,
    warnInk: _Palette.amber800,
    errorInk: _Palette.red700,
  );

  static const dark = AppColors(
    page: _Palette.charcoal,
    surface: _Palette.charcoal1,
    surfaceRaised: _Palette.charcoal2,
    ink: _Palette.fog,
    inkMuted: _Palette.fogMuted,
    line: _Palette.lineDark,
    fieldLine: _Palette.fieldLineDark,
    navIdle: _Palette.grey400,
    accent: _Palette.blue200,
    onAccent: _Palette.blue950,
    warnInk: _Palette.amber200,
    errorInk: _Palette.red200,
  );

  /// [light] or [dark] with [accent]'s colours.
  static AppColors forAccent(AppAccent accent, Brightness brightness) {
    final base = brightness == Brightness.dark ? dark : light;
    final dk = brightness == Brightness.dark;
    final (Color a, Color on) = switch (accent) {
      AppAccent.ink => (base.accent, base.onAccent),
      AppAccent.blue => dk ? (_Palette.blue278, _Palette.charcoal) : (_Palette.blue286, _Palette.white),
      AppAccent.teal => dk ? (_Palette.teal325, _Palette.charcoal) : (_Palette.teal3165, _Palette.white),
      AppAccent.violet => dk ? (_Palette.violet942, _Palette.charcoal) : (_Palette.violet2736, _Palette.white),
      AppAccent.green => dk ? (_Palette.green346, _Palette.charcoal) : (_Palette.green350, _Palette.white),
    };
    return AppColors(
      page: base.page,
      surface: base.surface,
      surfaceRaised: base.surfaceRaised,
      ink: base.ink,
      inkMuted: base.inkMuted,
      line: base.line,
      fieldLine: base.fieldLine,
      navIdle: base.navIdle,
      accent: a,
      onAccent: on,
      warnInk: base.warnInk,
      errorInk: base.errorInk,
    );
  }

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>() ?? light;

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) => t < 0.5 || other == null ? this : other;
}

/// Spacing scale (dp). Use only these.
abstract final class Space {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;

  /// Side padding of every screen.
  static const page = 16.0;
}

/// Radii: consumer phone app (UI-45): cards 16, fields and buttons 12.
abstract final class Radii {
  static const card = 16.0;
  static const control = 12.0;
}

/// Sizes that carry a rule.
abstract final class Sizes {
  /// Android minimum touch target.
  static const touch = 48.0;

  /// Primary action height on phones.
  static const primaryAction = 52.0;
}

/// Named text styles (UI-118). Platform default font (Roboto on Android).
/// Times use tabular figures so columns of times line up.
abstract final class TextStyles {
  static const _tabular = [FontFeature.tabularFigures()];

  /// Screen titles in the app bar.
  static const title1 = TextStyle(fontSize: 22, height: 1.27, fontWeight: FontWeight.w600);

  /// The one hero line on a screen (the room of the current class).
  static const hero = TextStyle(fontSize: 28, height: 1.25, fontWeight: FontWeight.w600);

  /// Section headings ("Now", "Next", day names).
  static const title2 = TextStyle(fontSize: 18, height: 1.33, fontWeight: FontWeight.w600);

  /// Course code / list item headline.
  static const title3 = TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600);

  static const body1 = TextStyle(fontSize: 16, height: 1.45, fontWeight: FontWeight.w400);
  static const body2 = TextStyle(fontSize: 14, height: 1.43, fontWeight: FontWeight.w400);

  /// Times and countdowns.
  static const figure = TextStyle(
      fontSize: 16, height: 1.4, fontWeight: FontWeight.w500, fontFeatures: _tabular);
  static const figureLarge = TextStyle(
      fontSize: 20, height: 1.3, fontWeight: FontWeight.w600, fontFeatures: _tabular);

  /// Small facts (slot names, provenance).
  static const caption = TextStyle(fontSize: 13, height: 1.38, fontWeight: FontWeight.w400);

  static const button = TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w600);
}

/// Motion tokens (UI-68). Enter and exit ease out; never ease-in for UI.
/// Reduced motion (MediaQuery.disableAnimations) turns page transitions off and
/// drops fades to zero (UI-70).
abstract final class Motion {
  static const quick = Duration(milliseconds: 120);
  static const standard = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 350);

  /// Loaders wait this long before showing (UI-64).
  static const loaderDelay = Duration(milliseconds: 180);

  /// cubic-bezier(0.2, 0, 0, 1)
  static const easeOut = Cubic(0.2, 0, 0, 1);
}
