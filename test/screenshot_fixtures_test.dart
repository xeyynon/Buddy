// Guards the hand-transcribed screenshot fixtures that later chunks test against.
// Expected counts below are hand-written literals (MD/timetable_patterns.md), not
// computed by app code.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const fixtureDir = 'test/fixtures/screenshots';

// fixture name -> (layout, number of registered cells, number of courses)
const expected = {
  'sem1_layoutD': ('D', 27, 6),
  'sem2_layoutB': ('B', 26, 6),
  'sem3_layoutC': ('C', 23, 7),
  'sem4_layoutA': ('A', 22, 5),
  'classmate_layoutA': ('A', 29, 7),
};

final _time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

Map<String, dynamic> load(String name) => jsonDecode(
    File('$fixtureDir/$name.expected.json').readAsStringSync()) as Map<String, dynamic>;

int minutes(String hhmm) {
  final p = hhmm.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

void main() {
  test('every expected file in the folder is listed here', () {
    final onDisk = Directory(fixtureDir)
        .listSync()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => n.endsWith('.expected.json'))
        .map((n) => n.replaceAll('.expected.json', ''))
        .toSet();
    expect(onDisk, expected.keys.toSet());
  });

  for (final entry in expected.entries) {
    final name = entry.key;
    final (layout, cells, courses) = entry.value;

    group(name, () {
      final doc = load(name);
      final sessions = (doc['sessions'] as List).cast<Map<String, dynamic>>();
      final header = doc['header'] as Map<String, dynamic>;

      test('images exist', () {
        for (final img in doc['images'] as List) {
          expect(File('$fixtureDir/$img').existsSync(), isTrue, reason: '$img missing');
        }
      });

      test('layout and counts match the transcription notes', () {
        expect(doc['layout'], layout);
        expect(sessions.length, cells);
        expect(sessions.map((s) => s['course']).toSet().length, courses);
      });

      test('days are TUE..SAT, never MON', () {
        expect(doc['days'], ['TUE', 'WED', 'THU', 'FRI', 'SAT']);
      });

      test('header rows have equal length and one Lunch column', () {
        final rows = ['theoryStart', 'theoryEnd', 'labStart', 'labEnd']
            .map((k) => (header[k] as List).cast<String>())
            .toList();
        expect(rows.map((r) => r.length).toSet().length, 1);
        for (final r in rows) {
          expect(r.where((c) => c == 'Lunch').length, 1);
        }
      });

      test('each session is well formed', () {
        for (final s in sessions) {
          final where = '${s['day']} ${s['row']} col${s['col']} ${s['slot']}';
          expect(_time.hasMatch(s['start']), isTrue, reason: where);
          expect(_time.hasMatch(s['end']), isTrue, reason: where);
          expect(minutes(s['end']), greaterThan(minutes(s['start'])), reason: where);
          expect(s['cell'],
              '${s['slot']}-${s['course']}-${s['component']}-${s['venue']}-ALL',
              reason: where);
          expect(RegExp(r'^[A-Z]{3,4}\d{4}$').hasMatch(s['course']), isTrue, reason: where);
          expect(['THEORY', 'LAB'], contains(s['row']), reason: where);
        }
      });
    });
  }
}
