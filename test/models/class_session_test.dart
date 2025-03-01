import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/models/class_session.dart';
import 'package:timetable/models/clock_time.dart';

// Real cell from the user's semester 4 (Winter 2024-25): THU LAB L43+L44. Title from
// test/fixtures/vtop/AP2024254_winter_2024-25/page_text.txt ("CSE2007 - Database Management Systems").
ClassSession lab() => ClassSession(
      weekday: DateTime.thursday,
      start: const ClockTime(14, 0),
      end: const ClockTime(15, 40),
      kind: SessionKind.lab,
      slots: ['L43', 'L44'],
      courseCode: 'CSE2007',
      component: 'ELA',
      venue: '306-AB-2',
      courseTitle: 'Database Management Systems',
    );

void main() {
  test('JSON round trip keeps every field', () {
    final s = lab();
    final json = s.toJson();
    expect(json, {
      'weekday': 4,
      'start': '14:00',
      'end': '15:40',
      'kind': 'lab',
      'slots': ['L43', 'L44'],
      'courseCode': 'CSE2007',
      'component': 'ELA',
      'venue': '306-AB-2',
      'courseTitle': 'Database Management Systems',
    });
    expect(ClassSession.fromJson(json), s);
  });

  test('courseTitle is optional and omitted from JSON when absent', () {
    final s = ClassSession(
      weekday: DateTime.tuesday,
      start: const ClockTime(9, 0),
      end: const ClockTime(9, 50),
      kind: SessionKind.theory,
      slots: ['A1'],
      courseCode: 'CSE2007',
      component: 'ETH',
      venue: '101-AB-2',
    );
    expect(s.toJson().containsKey('courseTitle'), isFalse);
    expect(ClassSession.fromJson(s.toJson()), s);
  });

  test('slots cannot be changed after construction', () {
    expect(() => lab().slots.add('L45'), throwsUnsupportedError);
  });

  group('constructor rejects', () {
    ClassSession make({int weekday = 4, String start = '14:00', String end = '14:50',
            List<String> slots = const ['L43'], String code = 'CSE2007'}) =>
        ClassSession(
          weekday: weekday,
          start: ClockTime.parse(start),
          end: ClockTime.parse(end),
          kind: SessionKind.lab,
          slots: slots,
          courseCode: code,
          component: 'ELA',
          venue: '306-AB-2',
        );

    test('weekday 0 and 8', () {
      expect(() => make(weekday: 0), throwsArgumentError);
      expect(() => make(weekday: 8), throwsArgumentError);
    });
    test('end not after start', () {
      expect(() => make(start: '14:50', end: '14:50'), throwsArgumentError);
      expect(() => make(start: '15:00', end: '14:50'), throwsArgumentError);
    });
    test('no slots or blank slot', () {
      expect(() => make(slots: []), throwsArgumentError);
      expect(() => make(slots: ['L43', ' ']), throwsArgumentError);
    });
    test('blank course code', () {
      expect(() => make(code: ''), throwsArgumentError);
    });
  });

  group('fromJson rejects with FormatException', () {
    Map<String, Object?> good() => Map.of(lab().toJson());
    final cases = <String, Map<String, Object?> Function()>{
      'missing weekday': () => good()..remove('weekday'),
      'weekday as string': () => good()..['weekday'] = 'THU',
      'weekday out of range': () => good()..['weekday'] = 9,
      'bad time': () => good()..['start'] = '25:00',
      'end before start': () => good()..['end'] = '13:00',
      'unknown kind': () => good()..['kind'] = 'tutorial',
      'slots not a list': () => good()..['slots'] = 'L43',
      'slot not a string': () => good()..['slots'] = ['L43', 44],
      'empty slots': () => good()..['slots'] = <String>[],
      'missing venue': () => good()..remove('venue'),
      'title not a string': () => good()..['courseTitle'] = 7,
    };
    cases.forEach((name, build) {
      test(name, () => expect(() => ClassSession.fromJson(build()), throwsFormatException));
    });
    test('not an object', () {
      expect(() => ClassSession.fromJson('x'), throwsFormatException);
      expect(() => ClassSession.fromJson(null), throwsFormatException);
    });
  });
}
