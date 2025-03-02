import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/raw_grid.dart';
import 'package:timetable/features/import/slot_template.dart';
import 'package:timetable/models/class_session.dart';

import '../../support/grid_from_copy.dart';

SlotTemplate templateOf(String folder) =>
    SlotTemplate.fromRawGrid(gridFromCopyFile(copyOf(folder)));

/// Hand transcription from MD/timetable_patterns.md: '-' = empty, '|' = Lunch.
List<String?> row(String s) =>
    [for (final t in s.split(' ')) (t == '-' || t == '|') ? null : t];

const tue = DateTime.tuesday, wed = DateTime.wednesday, thu = DateTime.thursday;
const fri = DateTime.friday, sat = DateTime.saturday, mon = DateTime.monday;

void main() {
  group('derives from every captured VTOP grid', () {
    gridSemesters.forEach((folder, label) {
      test('$label ($folder)', () => expect(() => templateOf(folder), returnsNormally));
    });
  });

  group('layout A (semester 4) matches the hand transcription', () {
    final t = templateOf('AP2024254_winter_2024-25');
    test('22 columns, lunch at column 10, days TUE..SAT', () {
      expect(t.columns.length, 22);
      expect([for (var i = 0; i < 22; i++) if (t.columns[i].isLunch) i], [10]);
      expect(t.weekdays, [tue, wed, thu, fri, sat]);
    });
    test('theory rows', () {
      expect(t.day(tue)!.theory, row('TEE1 A1 - B1 - C1 - D1 - - | E2 SE1 A2 - TBB2 G2 C2 - TDD2 - -'));
      expect(t.day(wed)!.theory, row('TG1 D1 - F1 - E1 SC2 B1 - - | D2 - E2 SC1 F2 - B2 - TCC2 - -'));
      expect(t.day(thu)!.theory, row('TF1 TC1 - TD1 - TA1 - TFF1 CLUBS/ECS - | B2 - F2 - TD2 - TA2 - TEE2 - -'));
      expect(t.day(fri)!.theory, row('TCC1 TB1 - TAA1 G1 F1 - TE1 SD2 - | C2 - TB2 - TAA2 G2 TE2 SD1 TF2 - -'));
      expect(t.day(sat)!.theory, row('TDD1 E1 SE2 C1 - TBB1 G1 A1 - - | D2 - TC2 - A2 - SF1 CLUBS/ECS TG2 ECS/CLUBS -'));
    });
    test('duplicate columns take the previous column\'s time', () {
      expect(t.timeAt(SessionKind.theory, 1).toString(), '09:00-09:50');
      expect(t.columns[2].theoryDuplicate, isTrue);
      expect(t.timeAt(SessionKind.theory, 2).toString(), '09:00-09:50');
      expect(t.columns[4].labDuplicate, isTrue);
      expect(t.timeAt(SessionKind.lab, 4).toString(), '09:50-10:40');
      expect(t.columns[3].theoryDuplicate, isFalse);
      expect(t.timeAt(SessionKind.lab, 21).toString(), '18:50-19:30');
    });
    test('positions and vocabulary', () {
      expect(t.positionsOf('A1'), [
        const SlotPosition(tue, SessionKind.theory, 1),
        const SlotPosition(sat, SessionKind.theory, 7),
      ]);
      expect(t.positionsOf('TA1'), [const SlotPosition(thu, SessionKind.theory, 5)]);
      expect(t.positionsOf('L43'), [const SlotPosition(thu, SessionKind.lab, 11)]);
      expect(t.vocabulary, containsAll(['TEE1', 'L1', 'L60', 'CLUBS/ECS', 'SF1']));
      expect(t.vocabulary.any((s) => s.startsWith('-') || s == 'Lunch'), isFalse);
    });
  });

  test('layout B (semester 2) theory rows match the transcription', () {
    final t = templateOf('AP2023247_winter_2023-24');
    expect(t.day(tue)!.theory, row('TF1 TA1 - E1 STC2 D1 - B1 - | TA2 - E2 STC1 D2 - B2 TF2 -'));
    expect(t.day(wed)!.theory, row('TCC1 E1 STA2 G1 TFF1 TBB1 - TDD1 - | E2 STA1 G2 TFF2 TBB2 - TDD2 TCC2 -'));
    expect(t.day(sat)!.theory, row('TG1 TB1 - TC1 - A1 - F1 - | TB2 - TC2 - A2 - F2 TG2 -'));
    expect(t.timeAt(SessionKind.lab, 1).toString(), '08:50-09:40');
    expect(t.timeAt(SessionKind.lab, 2).toString(), '08:50-09:40'); // 08:51 duplicate
  });

  test('layout D (semester 1) theory rows match the transcription', () {
    final t = templateOf('AP2023243_fall_2023-24');
    expect(t.day(thu)!.theory, row('TG1 TD1 E1 SG1 F1 A1 - - | E2 - TD2 - A2 - F2 TG2 -'));
    expect(t.day(sat)!.theory, row('TE1 TC1 TBB1 TGG1 TA1 TDD1 TFF1 - | TDD2 TFF2 TC2 - TBB2 TGG2 TA2 TE2 -'));
    expect(t.columns[3].theoryDuplicate, isTrue); // repeated 10:00
    expect(t.timeAt(SessionKind.lab, 12).toString(), '15:00-15:50'); // odd column, kept as printed
    expect(t.columns[12].labDuplicate, isFalse);
  });

  group('every registered cell of semesters 1-4 sits where the template says, at the verified time', () {
    const pairs = {
      'sem1_layoutD': 'AP2023243_fall_2023-24',
      'sem2_layoutB': 'AP2023247_winter_2023-24',
      'sem3_layoutC': 'AP2024252_fall_2024-25',
      'sem4_layoutA': 'AP2024254_winter_2024-25',
    };
    pairs.forEach((fixture, folder) {
      test(fixture, () {
        final t = templateOf(folder);
        final doc = jsonDecode(File('test/fixtures/screenshots/$fixture.expected.json')
            .readAsStringSync()) as Map<String, dynamic>;
        final sessions = (doc['sessions'] as List).cast<Map<String, dynamic>>();
        for (final s in sessions) {
          final wd = SlotTemplate.dayLabels[s['day']]!;
          final kind = s['row'] == 'LAB' ? SessionKind.lab : SessionKind.theory;
          final col = s['col'] as int;
          final where = '${s['day']} ${s['row']} col$col';
          expect(t.slotAt(wd, kind, col), s['slot'], reason: where);
          expect(t.timeAt(kind, col).toString(), '${s['start']}-${s['end']}', reason: where);
        }
      });
    });
  });

  test('summer term: MON..SAT, 11 columns, suffix-less slots', () {
    final t = templateOf('AP2025266_summer_2025-26');
    expect(t.weekdays, [mon, tue, wed, thu, fri, sat]);
    expect(t.columns.length, 11);
    expect(t.day(mon)!.theory, row('TAA TAA1 TBB TBB1 | TCC TCC1 TD TD1 - -'));
    expect(t.day(mon)!.lab, row('L1 L2 L3 L4 | L25 L26 L27 L28 L49 L50'));
    expect(t.timeAt(SessionKind.theory, 0).toString(), '09:00-09:50');
    expect(t.timeAt(SessionKind.lab, 10).toString(), '18:50-19:30');
  });

  test('JSON round trip for every captured grid', () {
    for (final folder in gridSemesters.keys) {
      final t = templateOf(folder);
      final back = SlotTemplate.fromJson(jsonDecode(jsonEncode(t.toJson())));
      expect(back, t, reason: folder);
      expect(back.positionsOf('L1'), t.positionsOf('L1'), reason: folder);
    }
  });

  group('rejects unusable grids with a reason', () {
    RawGrid base({
      List<String>? ts,
      List<String>? te,
      List<String>? ls,
      List<String>? le,
      List<RawDay>? days,
    }) =>
        RawGrid(
          theoryStart: ts ?? ['08:00', '09:00', 'Lunch', '14:00'],
          theoryEnd: te ?? ['08:50', '09:50', 'Lunch', '14:50'],
          labStart: ls ?? ['08:00', '08:50', 'Lunch', '14:00'],
          labEnd: le ?? ['08:50', '09:40', 'Lunch', '14:50'],
          days: days ??
              [
                RawDay('TUE', ['TA1', 'A1', 'Lunch', 'A2'], ['L1', 'L2', 'Lunch', 'L31']),
              ],
        );

    test('the small valid grid is accepted', () {
      final t = SlotTemplate.fromRawGrid(base());
      expect(t.day(tue)!.theory, ['TA1', 'A1', null, 'A2']);
    });

    final bad = <String, RawGrid Function()>{
      'header rows of different length': () => base(te: ['08:50', '09:50', 'Lunch']),
      'day row of wrong length': () =>
          base(days: [RawDay('TUE', ['TA1', 'Lunch', 'A2'], ['L1', 'L2', 'Lunch', 'L31'])]),
      'unknown day label': () =>
          base(days: [RawDay('XYZ', ['TA1', 'A1', 'Lunch', 'A2'], ['L1', 'L2', 'Lunch', 'L31'])]),
      'same day twice': () => base(days: [
            RawDay('TUE', ['TA1', 'A1', 'Lunch', 'A2'], ['L1', 'L2', 'Lunch', 'L31']),
            RawDay('TUE', ['TA1', 'A1', 'Lunch', 'A2'], ['L1', 'L2', 'Lunch', 'L31']),
          ]),
      'not a time': () => base(ts: ['08:00', '44:00', 'Lunch', '14:00']),
      'ends before it starts': () => base(te: ['08:50', '08:30', 'Lunch', '14:50']),
      'times going backwards': () =>
          base(ts: ['09:00', '08:00', 'Lunch', '14:00'], te: ['09:50', '08:50', 'Lunch', '14:50']),
      'lunch only in some header rows': () => base(ls: ['08:00', '08:50', '12:00', '14:00']),
      'a class in the lunch column': () =>
          base(days: [RawDay('TUE', ['TA1', 'A1', 'A9', 'A2'], ['L1', 'L2', 'Lunch', 'L31'])]),
      'no columns': () => base(ts: [], te: [], ls: [], le: []),
      'no days': () => base(days: []),
    };
    bad.forEach((name, grid) {
      test(name, () => expect(() => SlotTemplate.fromRawGrid(grid()), throwsA(isA<TemplateException>())));
    });

    test('fromJson rejects broken stored templates', () {
      final good = SlotTemplate.fromRawGrid(base()).toJson();
      Map<String, Object?> copy() => jsonDecode(jsonEncode(good)) as Map<String, Object?>;
      final broken = [
        copy()..remove('campus'),
        copy()..['columns'] = 'x',
        copy()..['days'] = [1],
        copy()..['semester'] = 3,
        copy()..['columns'] = [{'theory': '9-10'}],
        copy()..['days'] = [
          {'weekday': 2, 'theory': ['TA1', 5, null, 'A2'], 'lab': ['L1', 'L2', null, 'L31']}
        ],
      ];
      for (final b in broken) {
        expect(() => SlotTemplate.fromJson(b), throwsA(isA<TemplateException>()), reason: '$b');
      }
      expect(() => SlotTemplate.fromJson('nope'), throwsA(isA<TemplateException>()));
    });
  });
}
