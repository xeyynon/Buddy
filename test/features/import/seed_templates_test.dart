// The shipped seed templates must equal what the template code derives from the
// verified VTOP captures. To regenerate after a deliberate change:
//   UPDATE_SEEDS=1 flutter test test/features/import/seed_templates_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/seed_templates.dart';
import 'package:timetable/features/import/slot_template.dart';

import '../../support/grid_from_copy.dart';

const seedDir = 'assets/templates/vitap';
final update = Platform.environment['UPDATE_SEEDS'] == '1';

SlotTemplate derived(String folder) {
  final meta = jsonDecode(File('$vtopDir/$folder/meta.json').readAsStringSync()) as Map;
  return SlotTemplate.fromRawGrid(gridFromCopyFile(copyOf(folder)),
      semester: meta['semester'] as String, semesterId: folder.substring(0, 9));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  if (update) {
    test('regenerate seed templates', () {
      Directory(seedDir).createSync(recursive: true);
      final index = <Map<String, String>>[];
      for (final folder in gridSemesters.keys) {
        final t = derived(folder);
        File('$seedDir/$folder.json')
            .writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(t.toJson())}\n');
        index.add({'file': '$folder.json', 'semester': t.semester!, 'semesterId': t.semesterId!});
      }
      File('$seedDir/index.json')
          .writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(index)}\n');
    });
    return;
  }

  test('one seed per captured grid, listed in the index', () {
    final index = (jsonDecode(File('$seedDir/index.json').readAsStringSync()) as List)
        .map((e) => (e as Map)['file'])
        .toList();
    expect(index, [for (final f in gridSemesters.keys) '$f.json']);
  });

  for (final folder in gridSemesters.keys) {
    test('$folder seed equals the derivation from the VTOP capture', () {
      final shipped = SlotTemplate.fromJson(
          jsonDecode(File('$seedDir/$folder.json').readAsStringSync()));
      expect(shipped, derived(folder));
      expect(shipped.semester, isNotNull);
      expect(shipped.semesterId, folder.substring(0, 9));
    });
  }

  test('loads through the app asset bundle', () async {
    final all = await SeedTemplates.load(rootBundle);
    expect(all.length, 8);
    expect(all.map((t) => t.semester), [
      'Fall Semester 2023-24 Freshers',
      'Winter Semester 2023-24 Freshers',
      'Fall Semester 2024-25',
      'Winter Semester 2024-25',
      'Short Summer Semester I 2024-25',
      'Fall Semester 2025-26',
      'Winter Semester 2025-26',
      'Short Summer Semester I 2025-26',
    ]);
  });
}
