import 'dart:convert';

import 'package:flutter/services.dart';

import 'slot_template.dart';

/// Reference slot templates shipped with the app, one per VTOP semester grid
/// that was captured and verified (assets/templates/vitap/, MD/decisions.md DEC-014).
///
/// They are a cross-check and a fallback (e.g. for screenshots that lack header
/// rows); times for an import still come from the student's own grid first.
class SeedTemplates {
  static const indexAsset = 'assets/templates/vitap/index.json';

  /// Loads every shipped template. Throws [TemplateException] if a shipped file
  /// is broken (a build error, caught by tests).
  static Future<List<SlotTemplate>> load(AssetBundle bundle) async {
    final index = jsonDecode(await bundle.loadString(indexAsset));
    if (index is! List) throw TemplateException('Seed index is not a list.');
    return [
      for (final entry in index)
        SlotTemplate.fromJson(
            jsonDecode(await bundle.loadString('assets/templates/vitap/${entry['file']}'))),
    ];
  }
}
