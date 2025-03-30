// Mechanical guards for the UI rules (playbook UI-13..15, UI-28, UI-33, UI-36;
// MD/rules.md R-1, R-2). The playbook's check-ai-look.sh does not scan Dart.
import 'dart:io';
import 'dart:math';

import 'package:flutter/painting.dart';
import 'package:flutter/material.dart' show Brightness;
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/app/tokens.dart';

double _lum(Color c) {
  double ch(double v) => v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

Iterable<File> _dartFiles(String dir) =>
    Directory(dir).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));

String _rel(File f) => f.path.replaceAll('\\', '/');

/// Every Dart file in lib/ (all lanes): the tokens file is the only place
/// colour literals may live.
Iterable<File> get _uiFiles => _dartFiles('lib');

void main() {
  group('token contrast, both themes (WCAG: text 4.5:1, field edges 3:1)', () {
    // Every colour theme, light and dark (Settings → Appearance).
    for (final (name, c) in [
      ('light', AppColors.light),
      ('dark', AppColors.dark),
      for (final a in AppAccent.values)
        for (final b in Brightness.values) ('${a.name} ${b.name}', AppColors.forAccent(a, b)),
    ]) {
      test(name, () {
        final text = {
          'ink': c.ink,
          'inkMuted': c.inkMuted,
          'accent': c.accent,
          'warnInk': c.warnInk,
          'errorInk': c.errorInk,
        };
        for (final bg in {'page': c.page, 'surface': c.surface}.entries) {
          for (final t in text.entries) {
            expect(contrast(t.value, bg.value), greaterThanOrEqualTo(4.5),
                reason: '$name ${t.key} on ${bg.key}');
          }
          expect(contrast(c.fieldLine, bg.value), greaterThanOrEqualTo(3),
              reason: '$name fieldLine on ${bg.key}');
        }
        // Ink on a pressed row, and the label on the accent button.
        expect(contrast(c.ink, c.surfaceRaised), greaterThanOrEqualTo(4.5), reason: '$name ink on raised');
        expect(contrast(c.onAccent, c.accent), greaterThanOrEqualTo(4.5), reason: '$name onAccent');
        // Snack bars: page colour on ink.
        expect(contrast(c.page, c.ink), greaterThanOrEqualTo(4.5), reason: '$name snack bar');
        // Tabs (UI-171): idle readable on the bar, and 3:1 away from the selected ink.
        expect(contrast(c.navIdle, c.surface), greaterThanOrEqualTo(4.5), reason: '$name idle tab');
        expect(contrast(c.ink, c.navIdle), greaterThanOrEqualTo(3), reason: '$name tab states');
      });
    }
  });

  test('each colour theme has its own accent in light and in dark (DEC-026)', () {
    for (final b in Brightness.values) {
      final accents = [for (final a in AppAccent.values) AppColors.forAccent(a, b).accent];
      expect(accents.toSet(), hasLength(AppAccent.values.length), reason: '$b');
      // Only the accent changes: the meaning colours stay put.
      for (final a in AppAccent.values) {
        final c = AppColors.forAccent(a, b), base = b == Brightness.dark ? AppColors.dark : AppColors.light;
        expect((c.page, c.ink, c.warnInk, c.errorInk), (base.page, base.ink, base.warnInk, base.errorInk));
      }
    }
    expect(AppColors.forAccent(AppAccent.ink, Brightness.light).accent, AppColors.light.accent);
  });

  test('no colour literals outside the tokens file (UI-28)', () {
    final hits = [
      for (final f in _uiFiles)
        if (!_rel(f).endsWith('lib/app/tokens.dart'))
          for (final (i, line) in f.readAsLinesSync().indexed)
            if (RegExp(r'Color\(0x|\bColors\.[a-z]|Color\.fromARGB|Color\.fromRGBO').hasMatch(line))
              '${_rel(f)}:${i + 1}: $line',
    ];
    expect(hits, isEmpty);
  });

  // Each rule: what is banned, and the pattern that finds it (file:line on a hit).
  final aiLook = <String, RegExp>{
    'gradient (UI-15)': RegExp(r'LinearGradient|RadialGradient|SweepGradient'),
    'glass / blur (UI-15)': RegExp(r'BackdropFilter|ImageFilter\.blur'),
    'shadow or glow (UI-15, UI-21)': RegExp(r'BoxShadow\(|Shadow\(|elevation: [1-9]'),
    'one-sided stripe (UI-14)':
        RegExp(r'Border\(\s*(left|right):|BorderDirectional\(\s*(start|end):|Border\.symmetric'),
    'tint made from a colour (UI-13)': RegExp(r'withOpacity\(|withAlpha\(|withValues\('),
    // One-line check: a container whose colour is a status ink, or a status ink
    // as a background / fill. (A decoration split over lines is not caught.)
    'status colour as a fill (ui-status.md, UI-22)': RegExp(
        r'(BoxDecoration|Material|ColoredBox|Container|DecoratedBox)\(.*\bcolor: [^,)]*\.(warnInk|errorInk)\b|'
        r'(backgroundColor|fillColor|indicatorColor): [^,)]*\.(warnInk|errorInk)\b'),
    'ease-in on UI motion (UI-68)': RegExp(r'Curves\.easeIn(?!Out)|Curves\.fastLinearToSlowEaseIn'),
    'perpetual animation (UI-19, UI-70)': RegExp(r'\.repeat\('),
  };

  test('no "AI look" in UI code (playbook ui-ux.md section 2, ui-status.md, ui-motion.md)', () {
    final hits = [
      for (final f in _uiFiles)
        for (final (i, line) in f.readAsLinesSync().indexed)
          for (final rule in aiLook.entries)
            if (rule.value.hasMatch(line)) '${rule.key}: ${_rel(f)}:${i + 1}: ${line.trim()}',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('the AI-look patterns catch what they are meant to catch', () {
    const samples = {
      'gradient (UI-15)': 'decoration: BoxDecoration(gradient: LinearGradient(colors: x)),',
      'glass / blur (UI-15)': 'BackdropFilter(filter: ImageFilter.blur(sigmaX: 8)),',
      'shadow or glow (UI-15, UI-21)': 'boxShadow: [BoxShadow(color: c.accent, blurRadius: 12)],',
      'one-sided stripe (UI-14)': 'border: Border(left: BorderSide(color: c.accent, width: 4)),',
      'tint made from a colour (UI-13)': 'color: c.warnInk.withValues(alpha: .12),',
      'status colour as a fill (ui-status.md, UI-22)': 'Material(color: c.warnInk, child: x)',
      'ease-in on UI motion (UI-68)': 'curve: Curves.easeIn,',
      'perpetual animation (UI-19, UI-70)': '_controller.repeat(reverse: true);',
    };
    for (final e in samples.entries) {
      expect(aiLook[e.key]!.hasMatch(e.value), isTrue, reason: e.key);
    }
    // Allowed: ink on words and icons, ease-in-out for on-screen moves.
    expect(aiLook['status colour as a fill (ui-status.md, UI-22)']!.hasMatch('Text(x, style: s.copyWith(color: c.warnInk))'),
        isFalse);
    expect(aiLook['ease-in on UI motion (UI-68)']!.hasMatch('curve: Curves.easeInOut,'), isFalse);
  });

  test('R-2: only the reminder service may touch the notification plugin', () {
    final hits = [
      for (final f in _dartFiles('lib'))
        if (!_rel(f).startsWith('lib/features/reminders/') &&
            f.readAsStringSync().contains('FlutterLocalNotificationsPlugin'))
          _rel(f),
    ];
    expect(hits, isEmpty);
  });

  test('R-1: no hard-coded class times in UI code', () {
    final time = RegExp(r'''["'](0[89]|1[0-9]):[0-5]0["']''');
    final hits = [
      for (final f in _uiFiles)
        for (final (i, line) in f.readAsLinesSync().indexed)
          if (time.hasMatch(line)) '${_rel(f)}:${i + 1}: $line',
    ];
    expect(hits, isEmpty);
  });

  test('a periodic timer in UI code only redraws (rejected design B-03)', () {
    final users = [
      for (final f in _uiFiles)
        if (f.readAsStringSync().contains('Timer.periodic')) _rel(f),
    ];
    expect(users, ['lib/features/today/today_screen.dart']);
    final today = File('lib/features/today/today_screen.dart').readAsStringSync();
    expect(today.contains('reminders.'), isFalse);
    expect(today.contains('sync('), isFalse);
  });
}
