import 'package:flutter/material.dart';

import 'tokens.dart';

/// Material theme built only from [AppColors] and the other tokens.
///
/// Material 3 tints are switched off (surface tint, tinted nav indicator,
/// tonal fills): the selected tab is ink + weight 600 + a filled icon; idle
/// tabs use [AppColors.navIdle].
ThemeData buildTheme(AppColors c, Brightness brightness) {
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.accent,
    onSecondary: c.onAccent,
    error: c.errorInk,
    onError: c.surface,
    surface: c.surface,
    onSurface: c.ink,
    onSurfaceVariant: c.inkMuted,
    outline: c.fieldLine,
    outlineVariant: c.line,
    surfaceTint: c.surface,
    surfaceContainerLowest: c.surface,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surface,
    surfaceContainerHighest: c.surfaceRaised,
    primaryContainer: c.surfaceRaised,
    onPrimaryContainer: c.ink,
    secondaryContainer: c.surfaceRaised,
    onSecondaryContainer: c.ink,
  );

  final ownStyles = TextTheme(
    headlineSmall: TextStyles.hero,
    titleLarge: TextStyles.title1,
    titleMedium: TextStyles.title2,
    titleSmall: TextStyles.title3,
    bodyLarge: TextStyles.body1,
    bodyMedium: TextStyles.body2,
    bodySmall: TextStyles.caption,
    labelLarge: TextStyles.button,
  ).apply(bodyColor: c.ink, displayColor: c.ink);
  // Merge onto the platform typography so explicit styles (app bar title,
  // button labels) keep the platform default font family.
  final textTheme = Typography.material2021(platform: TargetPlatform.android)
      .englishLike
      .merge(Typography.material2021(platform: TargetPlatform.android).black)
      .merge(ownStyles);
  TextStyle typed(TextStyle s) => textTheme.bodyMedium!.merge(s);

  final controlShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.control));
  const minSize = Size(Sizes.touch, Sizes.touch);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.page,
    canvasColor: c.page,
    textTheme: textTheme,
    extensions: [c],
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: c.page,
      foregroundColor: c.ink,
      surfaceTintColor: c.page,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: typed(TextStyles.title1).copyWith(color: c.ink),
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      surfaceTintColor: c.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: c.surface,
      elevation: 0,
      indicatorColor: c.surface,
      height: 72,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected)
          ? typed(TextStyles.caption).copyWith(color: c.ink, fontWeight: FontWeight.w600)
          : typed(TextStyles.caption).copyWith(color: c.navIdle)),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? c.ink : c.navIdle, size: 24)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        minimumSize: const Size(Sizes.touch, Sizes.primaryAction),
        shape: controlShape,
        textStyle: typed(TextStyles.button),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.accent,
        minimumSize: minSize,
        side: BorderSide(color: c.fieldLine),
        shape: controlShape,
        textStyle: typed(TextStyles.button),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.accent,
        minimumSize: minSize,
        shape: controlShape,
        textStyle: typed(TextStyles.button),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: c.ink, minimumSize: minSize),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.page,
      labelStyle: typed(TextStyles.body2).copyWith(color: c.inkMuted),
      hintStyle: typed(TextStyles.body1).copyWith(color: c.inkMuted),
      helperStyle: typed(TextStyles.caption).copyWith(color: c.inkMuted),
      helperMaxLines: 6,
      errorStyle: typed(TextStyles.caption).copyWith(color: c.errorInk),
      errorMaxLines: 4,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.control), borderSide: BorderSide(color: c.fieldLine)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.control), borderSide: BorderSide(color: c.fieldLine)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.control),
          borderSide: BorderSide(color: c.accent, width: 2)),
      errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.control),
          borderSide: BorderSide(color: c.errorInk, width: 2)),
      focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.control),
          borderSide: BorderSide(color: c.errorInk, width: 2)),
    ),
    switchTheme: SwitchThemeData(
      thumbIcon: WidgetStateProperty.resolveWith((s) => Icon(
          s.contains(WidgetState.selected) ? Icons.check : Icons.close,
          size: 16)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: c.surface,
      elevation: 0,
      showDragHandle: true,
      dragHandleColor: c.fieldLine,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: c.surface,
      elevation: 0,
      titleTextStyle: typed(TextStyles.title2).copyWith(color: c.ink),
      contentTextStyle: typed(TextStyles.body1).copyWith(color: c.ink),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.ink,
      contentTextStyle: typed(TextStyles.body2).copyWith(color: c.page),
      actionTextColor: c.page,
      behavior: SnackBarBehavior.floating,
    ),
    // Pickers (breaks, class times): the headers would take the hero size from
    // headlineSmall and overflow a 390 dp phone; use the title sizes instead.
    datePickerTheme: DatePickerThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: c.surface,
      elevation: 0,
      headerHeadlineStyle: typed(TextStyles.title1),
      rangePickerHeaderHeadlineStyle: typed(TextStyles.title2),
      rangePickerBackgroundColor: c.surface,
      rangePickerSurfaceTintColor: c.surface,
      rangePickerElevation: 0,
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: c.surface,
      elevation: 0,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.accent),
    listTileTheme: ListTileThemeData(
      iconColor: c.ink,
      textColor: c.ink,
      minTileHeight: Sizes.touch,
    ),
  );
}

final lightTheme = buildTheme(AppColors.light, Brightness.light);
final darkTheme = buildTheme(AppColors.dark, Brightness.dark);

final _themes = <(AppAccent, Brightness), ThemeData>{};

/// The theme for a colour choice and brightness (built once each).
ThemeData themeFor(AppAccent accent, Brightness brightness) => _themes.putIfAbsent(
    (accent, brightness), () => buildTheme(AppColors.forAccent(accent, brightness), brightness));

/// Pages appear at once: used when the phone asks for reduced motion (UI-70).
ThemeData withoutMotion(ThemeData theme) => theme.copyWith(
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: _NoTransition(),
        TargetPlatform.iOS: _NoTransition(),
        TargetPlatform.linux: _NoTransition(),
        TargetPlatform.macOS: _NoTransition(),
        TargetPlatform.windows: _NoTransition(),
        TargetPlatform.fuchsia: _NoTransition(),
      }),
    );

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation, Widget child) =>
      child;
}
