import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/grid_cell.dart';
import 'package:timetable/features/import/grid_text_parser.dart';
import 'package:timetable/features/import/slot_template.dart';

import '../../support/grid_from_copy.dart';

/// Shipped seed, verified cell-for-cell against VTOP HTML by an independent parser.
SlotTemplate seed(String folder) => SlotTemplate.fromJson(
    jsonDecode(File('assets/templates/vitap/$folder.json').readAsStringSync()));

String read(String folder, String file) => File('$vtopDir/$folder/$file').readAsStringSync();

GridParsed parsed(String text) {
  final r = parseGridText(text);
  if (r is GridParseFailure) fail('${r.error}: ${r.message}');
  return r as GridParsed;
}

SlotTemplate templateFrom(String text, String folder) =>
    SlotTemplate.fromRawGrid(parsed(text).grid, semester: seed(folder).semester, semesterId: seed(folder).semesterId);

GridParseFailure failure(String text) {
  final r = parseGridText(text);
  if (r is GridParsed) fail('expected a failure, got ${r.grid.days.length} days');
  return r as GridParseFailure;
}

/// Hand-counted registered cells per semester (test/fixtures/vtop/README.md).
const registered = {
  'AP2023243_fall_2023-24': 27,
  'AP2023247_winter_2023-24': 26,
  'AP2024252_fall_2024-25': 23,
  'AP2024254_winter_2024-25': 22,
  'AP2024257_summer_2024-25': 40,
  'AP2025262_fall_2025-26': 26,
  'AP2025264_winter_2025-26': 22,
  'AP2025266_summer_2025-26': 40,
};

void main() {
  group('every captured semester, every text variant, gives the verified grid', () {
    for (final folder in gridSemesters.keys) {
      final variants = ['ctrlA_selection.txt', 'page_text.txt', 'selectall.android_chrome_s23ultra.txt']
          .where((f) => File('$vtopDir/$folder/$f').existsSync());
      for (final file in variants) {
        test('$folder / $file', () {
          final r = parsed(read(folder, file));
          expect(r.warnings, isEmpty);
          expect(SlotTemplate.fromRawGrid(r.grid, semester: seed(folder).semester, semesterId: seed(folder).semesterId), seed(folder));
          final cells = [
            for (final d in r.grid.days) ...[...d.theory, ...d.lab],
          ];
          expect(cells.map(classifyCell).whereType<RegisteredCell>().length, registered[folder]);
        });
      }
    }
  });

  group('survives how text gets mangled on the way (Winter 2025-26 copy)', () {
    const folder = 'AP2025264_winter_2025-26';
    final original = read(folder, 'ctrlA_selection.txt');
    final mangled = <String, String Function()>{
      'tabs turned into spaces': () => original.replaceAll('\t', '    '),
      'everything on one line': () => original.replaceAll(RegExp(r'[\r\n]+'), ' '),
      'Windows line endings': () => original.replaceAll('\r\n', '\n').replaceAll('\n', '\r\n'),
      'non-breaking spaces': () => original.replaceAll('\t', ' '),
      'zero-width characters inside cells': () =>
          original.replaceFirst('TBB1-CSE1008', 'TBB1​-CSE1008').replaceFirst('Lunch', 'Lun﻿ch'),
      'a class cell wrapped after a hyphen': () =>
          original.replaceFirst('TBB1-CSE1008-TH-506-CB-ALL', 'TBB1-CSE1008-\nTH-506-CB-ALL'),
      'a class cell wrapped before a hyphen': () =>
          original.replaceFirst('TBB1-CSE1008-TH-506-CB-ALL', 'TBB1-CSE1008-TH-506\n-CB-ALL'),
      'only the grid, without the page around it': () {
        final lines = original.replaceAll('\r', '').split('\n');
        final i = lines.indexWhere((l) => l.startsWith('THEORY\tStart'));
        return lines.sublist(i, i + 14).join('\n');
      },
    };
    mangled.forEach((name, make) {
      test(name, () {
        expect(make(), isNot(original));
        expect(templateFrom(make(), folder), seed(folder));
      });
    });

    test('grid pasted twice: first one used, with a warning', () {
      final r = parsed('$original\n$original');
      expect(r.warnings.single, contains('2 times'));
      expect(SlotTemplate.fromRawGrid(r.grid, semester: seed(folder).semester, semesterId: seed(folder).semesterId), seed(folder));
    });
  });

  group('fails with a reason instead of guessing', () {
    const folder = 'AP2025264_winter_2025-26';
    final original = read(folder, 'ctrlA_selection.txt');
    final lines = original.replaceAll('\r', '').split('\n');
    final head = lines.indexWhere((l) => l.startsWith('THEORY\tStart'));

    test('empty text', () => expect(failure('').error, GridParseError.noGrid));
    test('some other page', () {
      expect(failure('Spotlight COE Student Online Quiz URL 1').error, GridParseError.noGrid);
    });
    test('course list only (grid not selected)', () {
      expect(failure(lines.sublist(0, head).join('\n')).error, GridParseError.noGrid);
    });
    test('semester with no grid (internship only)', () {
      final f = failure(read('AP2026275_winter_2026-27', 'page_text.txt'));
      expect(f.error, GridParseError.noGrid);
    });
    test('day rows without the time header', () {
      final f = failure(lines.sublist(head + 4).join('\n'));
      expect(f.error, GridParseError.missingHeader);
      expect(f.message, contains('Select all'));
    });
    test('header only', () {
      expect(failure(lines.sublist(head, head + 4).join('\n')).error, GridParseError.noDays);
    });
    test('stops in the middle of the SAT LAB row', () {
      final cut = original.substring(0, original.indexOf('L55'));
      final f = failure(cut);
      expect(f.error, GridParseError.truncated);
      expect(f.message, contains('SAT LAB'));
    });
    test('stops inside the class-time rows', () {
      final cut = original.substring(0, original.indexOf('LAB\tStart') + 30);
      expect(failure(cut).error, GridParseError.truncated);
    });
    test('a cell missing from the WED THEORY row', () {
      final wed = lines.indexWhere((l) => l.startsWith('WED\tTHEORY'));
      final cells = lines[wed].split('\t')..removeAt(5);
      final damaged = [...lines]..[wed] = cells.join('\t');
      final f = failure(damaged.join('\n'));
      expect(f.error, GridParseError.rowLength);
      expect(f.message, contains('WED THEORY'));
    });
    test('a cell missing from the TUE LAB row', () {
      final tueLab = lines.indexWhere((l) => l.startsWith('TUE\tTHEORY')) + 1;
      final cells = lines[tueLab].split('\t')..removeAt(3);
      final damaged = [...lines]..[tueLab] = cells.join('\t');
      final f = failure(damaged.join('\n'));
      expect(f.error, GridParseError.rowLength);
      expect(f.message, contains('TUE LAB'));
    });
    test('a header value that is not a time', () {
      final f = failure(original.replaceFirst('Lunch', 'Lnch'));
      expect(f.error, GridParseError.badHeader);
      expect(f.message, contains('"Lnch"'));
    });
  });
}
