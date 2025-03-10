import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/manual_entry.dart';

ManualEntry ok(String line) {
  final r = parseManualEntry(line);
  if (r is ManualEntryError) fail(r.message);
  return (r as ManualEntryOk).entry;
}

String error(String line) {
  final r = parseManualEntry(line);
  if (r is ManualEntryOk) fail('expected an error for "$line"');
  return (r as ManualEntryError).message;
}

void main() {
  test('slots, course, room and title', () {
    final e = ok('A1+TA1 CSE2007 101-AB-2 Database Management Systems');
    expect(e.slots, ['A1', 'TA1']);
    expect((e.courseCode, e.venue, e.title), ('CSE2007', '101-AB-2', 'Database Management Systems'));
  });

  test('title is optional', () => expect(ok('L43+L44 CSE2007 306-AB-2').title, isNull));

  test('lower case, commas, extra spaces and a VTOP-style dash are accepted', () {
    final e = ok('  a1,ta1,taa1   mat1003  -  118-ab-2 ');
    expect(e.slots, ['A1', 'TA1', 'TAA1']);
    expect((e.courseCode, e.venue), ('MAT1003', '118-AB-2'));
  });

  test('a trailing + is ignored', () => expect(ok('A1+ CSE2007 101-AB-2').slots, ['A1']));

  test('summer and online shapes', () {
    expect(ok('C+C1+TC+TC1+TCC+TCC1 ECE1002 G14-CB').slots.length, 6);
    expect(ok('L31+L32 MGT1001 ONL01015-ONL').venue, 'ONL01015-ONL');
  });

  test('clear messages for bad input', () {
    expect(error(''), contains('e.g. "A1+TA1 CSE2007 101-AB-2"'));
    expect(error('A1 CSE2007'), contains('slots, course code and room'));
    expect(error('1A CSE2007 101-AB-2'), contains('not a slot list'));
    expect(error('A1+A1 CSE2007 101-AB-2'), contains('same slot twice'));
    expect(error('A1 CS207 101-AB-2'), contains('not a course code'));
    expect(error('A1 CSE2007 101_AB'), contains('not a room'));
  });
}
