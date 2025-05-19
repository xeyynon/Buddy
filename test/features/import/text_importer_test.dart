import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/slot_template.dart';
import 'package:timetable/features/import/text_importer.dart';
import 'package:timetable/features/import/timetable_draft.dart';
import 'package:timetable/models/class_session.dart';
import 'package:timetable/models/time_range.dart';

import '../../support/grid_from_copy.dart';

final layouts = [
  for (final f in gridSemesters.keys)
    SlotTemplate.fromJson(jsonDecode(File('assets/templates/vitap/$f.json').readAsStringSync())),
];

TimetableDraft draftOf(String text) {
  final r = importFromText(text, layouts: layouts);
  if (r is ImportFailed) fail(r.message);
  return (r as ImportReady).draft;
}

String failureOf(String text) {
  final r = importFromText(text, layouts: layouts);
  if (r is ImportReady) fail('expected failure, got ${r.draft.sessions.length} sessions');
  return (r as ImportFailed).message;
}

/// Hand-checked: class cells per semester and the semester's VTOP name.
const expected = {
  'AP2023243_fall_2023-24': (27, 'Fall Semester 2023-24 Freshers'),
  'AP2023247_winter_2023-24': (26, 'Winter Semester 2023-24 Freshers'),
  'AP2024252_fall_2024-25': (23, 'Fall Semester 2024-25'),
  'AP2024254_winter_2024-25': (22, 'Winter Semester 2024-25'),
  'AP2024257_summer_2024-25': (40, 'Short Summer Semester I 2024-25'),
  'AP2025262_fall_2025-26': (26, 'Fall Semester 2025-26'),
  'AP2025264_winter_2025-26': (22, 'Winter Semester 2025-26'),
  'AP2025266_summer_2025-26': (40, 'Short Summer Semester I 2025-26'),
};

void main() {
  group('a clean copy of every captured semester imports with nothing to review', () {
    expected.forEach((folder, want) {
      test(folder, () {
        final d = draftOf(text(folder));
        expect(d.notes, isEmpty);
        expect(d.toReview, isEmpty);
        expect(d.isClean, isTrue);
        expect(d.sessions.length, want.$1);
        expect(d.semesterId, folder.substring(0, 9));
        expect(d.semesterName, want.$2);
        expect(d.sessions.every((s) => s.title != null && s.time != null), isTrue);
      });
    });
  });

  test('times and titles of one known class (semester 4, THU L43)', () {
    final l43 = draftOf(text('AP2024254_winter_2024-25')).sessions.singleWhere((s) => s.slot == 'L43');
    expect((l43.weekday, l43.kind, l43.time.toString()), (DateTime.thursday, SessionKind.lab, '14:00-14:50'));
    expect((l43.title, l43.courseType, l43.venue), ('Database Management Systems', 'Embedded Lab', '306-AB-2'));
  });

  group('class-time rows missing from the copy', () {
    const folder = 'AP2025264_winter_2025-26';
    final full = text(folder);
    final lines = full.replaceAll('\r', '').split('\n');
    final head = lines.indexWhere((l) => l.startsWith('THEORY\tStart'));
    final noHeader = [...lines.sublist(0, head), ...lines.sublist(head + 4)].join('\n');

    test('times come from the matching known layout, marked inferred', () {
      final complete = draftOf(full);
      final d = draftOf(noHeader);
      expect(d.sessions.length, complete.sessions.length);
      for (var i = 0; i < d.sessions.length; i++) {
        expect(d.sessions[i].time, complete.sessions[i].time);
        expect(d.sessions[i].certainty[DraftField.time], Certainty.inferred);
      }
      expect(d.toReview.length, d.sessions.length);
      // Fall and Winter 2025-26 share this layout; the class numbers pick Winter.
      expect(d.semesterName, 'Winter Semester 2025-26');
      // Plain words, never "layout" (O-05).
      expect(d.notes.single, 'The class times were not in the copied text, so they were taken from the '
          'Winter Semester 2025-26 timetable, which has the same slots. Check them.');
      expect(d.sessions.first.notes.single, 'Time taken from the Winter Semester 2025-26 timetable (not in the copy).');
    });

    test('...but fail in plain words when the semesters with these slots have different times', () {
      // Winter 2025-26 and a hand-made copy of it whose first class time ends later.
      final winter = layouts.singleWhere((t) => t.semesterId == 'AP2025264');
      final i = winter.columns.indexWhere((c) => c.theory != null);
      final c = winter.columns[i];
      final later = TimeRange(c.theory!.start, winter.columns.lastWhere((c) => c.theory != null).theory!.end);
      final changed = SlotTemplate(
        campus: winter.campus,
        semester: 'Hand-made test semester',
        columns: [...winter.columns]..[i] = GridColumn(theory: later, lab: c.lab),
        days: winter.days,
      );
      final r = importFromText(noHeader, layouts: [winter, changed]);
      expect((r as ImportFailed).message, 'The class times are missing from the copy, and the semesters the app '
          'knows with the same slots have different class times. Select all on the Time Table page and copy again.');
    });

    test('...but fail when no known layout matches exactly', () {
      final altered = noHeader.replaceFirst('\tTGG1\t', '\tTXX1\t');
      expect(altered, isNot(noHeader));
      expect(failureOf(altered), 'The class times (THEORY / LAB Start and End rows) are missing from the copy, '
          'and no semester the app knows has the same slots, so they cannot be filled in. Select all on the '
          'Time Table page and copy again.');
    });
  });

  test('a time that disagrees with the known layout is flagged on those classes only', () {
    const folder = 'AP2024254_winter_2024-25';
    final full = text(folder);
    final clean = draftOf(full);
    final target = clean.sessions.firstWhere((s) => s.kind == SessionKind.theory && s.slot == 'A1');
    expect(target.time.toString(), '09:00-09:50');
    // THEORY End row: first "09:50" after "08:50" belongs to column 1 (A1's column).
    final lines = full.replaceAll('\r', '').split('\n');
    final endRow = lines.indexWhere((l) => l.startsWith('THEORY\tStart')) + 1;
    final cells = lines[endRow].split('\t');
    expect(cells[2], '09:50'); // [End, 08:50, 09:50, ...]
    cells[2] = '09:40';
    final planted = ([...lines]..[endRow] = cells.join('\t')).join('\n');

    final d = draftOf(planted);
    final flagged = d.toReview;
    expect(flagged, isNotEmpty);
    for (final s in flagged) {
      expect(s.certainty[DraftField.time], Certainty.doubtful);
      expect(s.kind, SessionKind.theory);
      expect(s.time.toString(), '09:00-09:40');
      // Times with an en dash, as the app shows them; "timetable", not "layout".
      expect(s.notes.single, 'The copy says 09:00–09:40 but the Winter Semester 2024-25 timetable says 09:00–09:50.');
    }
    expect(flagged.map((s) => s.slot), contains('A1'));
    expect(d.sessions.where((s) => s.kind == SessionKind.lab).every((s) => !s.needsReview), isTrue);
  });

  test('a lab missing its partner slot flags that lab, not the course\'s theory classes', () {
    final t = text('AP2024254_winter_2024-25').replaceFirst('L44-CSE2007-ELA-306-AB-2-ALL', 'L44');
    final d = draftOf(t);
    final review = d.toReview;
    expect(review.map((s) => s.slot), ['L43']);
    expect(review.single.notes.single,
        'The course list gives CSE2007 slot L44, but the grid does not show it.');
    expect(d.sessions.where((s) => s.courseCode == 'CSE2007' && s.kind == SessionKind.theory)
        .every((s) => !s.needsReview), isTrue);
  });

  test('a lab code in a THEORY row is flagged twice over', () {
    final t = text('AP2024254_winter_2024-25')
        .replaceFirst('TB1-STS2009-TH-307-CB-ALL', 'TB1-STS2009-ELA-307-CB-ALL');
    final s = draftOf(t).toReview.single;
    expect((s.slot, s.certainty[DraftField.cell]), ('TB1', Certainty.doubtful));
    expect(s.notes, [
      'ELA is a lab code but this class is in the THEORY row.',
      'The course list says "Theory Only" (usually TH) but the grid says ELA.',
    ]);
  });

  test('grid copied without the course list: classes import, names missing, noted', () {
    final lines = text('AP2024254_winter_2024-25').replaceAll('\r', '').split('\n');
    final head = lines.indexWhere((l) => l.startsWith('THEORY\tStart'));
    final d = draftOf(lines.sublist(head, head + 14).join('\n'));
    expect(d.sessions.length, 22);
    expect(d.sessions.every((s) => s.title == null && !s.needsReview), isTrue);
    expect(d.notes.single, contains('course list was not in the copied text'));
    expect((d.semesterId, d.semesterName), (null, null));
  });

  test('semester with only an internship: no classes, but not an error', () {
    final d = draftOf(text('AP2026275_winter_2026-27'));
    expect(d.sessions, isEmpty);
    expect(d.withoutClasses.single.courseCode, 'BIC4002');
    expect(d.semesterId, 'AP2026275');
    expect(d.notes.single, contains('no scheduled classes'));
  });

  test('two whole semesters pasted: the first one is imported, with a warning', () {
    final d = draftOf('${text('AP2024254_winter_2024-25')}\n${text('AP2025264_winter_2025-26')}');
    expect(d.semesterId, 'AP2024254');
    expect(d.sessions.length, 22);
    expect(d.notes.single, contains('2 times'));
  });

  test('class times that do not make sense: plain words, no developer text (O-05)', () {
    final full = text('AP2024254_winter_2024-25');
    final lines = full.replaceAll('\r', '').split('\n');
    final endRow = lines.indexWhere((l) => l.startsWith('THEORY\tStart')) + 1;
    final cells = lines[endRow].split('\t');
    cells[2] = '08:30'; // column 1 now ends before it starts (09:00)
    final broken = ([...lines]..[endRow] = cells.join('\t')).join('\n');
    expect(failureOf(broken), 'The timetable grid could not be read. Copy the page again; '
        'if it keeps happening, VTOP may have changed its Time Table page.');
  });

  test('course rows from two semesters are noted and no semester is assumed', () {
    final other = text('AP2025264_winter_2025-26');
    final otherList = other.substring(0, other.indexOf('THEORY\tStart'));
    final d = draftOf('$otherList\n${text('AP2024254_winter_2024-25')}');
    expect(d.semesterId, isNull);
    expect(d.semesterName, isNull);
    // The internal ids are not shown (U-17).
    expect(d.notes, contains('The course list has classes from more than one semester. Copy one semester at a time.'));
    expect(d.notes.where((n) => n.contains('AP20')), isEmpty);
  });

  test('not a timetable at all', () {
    expect(failureOf('hello'), contains('No timetable grid found'));
  });

  test('a reviewed draft becomes a Timetable', () {
    final d = draftOf(text('AP2024254_winter_2024-25'));
    final t = d.toTimetable(
        semester: d.semesterName!, campus: 'VIT-AP', importedAt: DateTime.utc(2026, 12, 9));
    expect(t.sessions.length, 22);
    expect(t.semester, 'Winter Semester 2024-25');
    final l43 = t.sessions.singleWhere((s) => s.slots.single == 'L43');
    expect((l43.start.toString(), l43.end.toString(), l43.courseTitle),
        ('14:00', '14:50', 'Database Management Systems'));
  });
}
