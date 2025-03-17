import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/ocr/cell_text.dart';
import 'package:timetable/features/import/timetable_draft.dart';

void main() {
  group('slot names snap only to what the layout has at that position', () {
    test('exact read is confirmed', () {
      final s = snapSlot('C1', expected: 'C1')!;
      expect((s.value, s.certainty), ('C1', Certainty.confirmed));
    });
    test('"€1" -> C1 (TF-1 misread), inferred, never confirmed', () {
      final s = snapSlot('€1', expected: 'C1')!;
      expect((s.value, s.certainty), ('C1', Certainty.inferred));
      expect(s.note, contains('€1'));
    });
    test('digit look-alikes only where the slot has a digit: "L4l" -> L41, "TBBl" -> TBB1', () {
      expect(snapSlot('L4l', expected: 'L41')!.value, 'L41');
      expect(snapSlot('TBBl', expected: 'TBB1')!.value, 'TBB1');
      // "0" is no look-alike of "D": the layout's D1 is kept, but only as a doubt.
      expect(snapSlot('01', expected: 'D1')!.certainty, Certainty.doubtful);
    });
    test('another real slot name where the layout has a different one is doubtful', () {
      final s = snapSlot('TF2', expected: 'TF1', vocabulary: {'TF1', 'TF2'})!;
      expect((s.value, s.certainty), ('TF1', Certainty.doubtful));
    });
    test('dashes and noise are no slot', () {
      expect(snapSlot('--', expected: 'L5'), isNull);
      expect(snapSlot('xyz', expected: 'C1'), isNull);
    });
    test('without a layout: the grid\'s own slot names are the vocabulary', () {
      expect(snapSlot('€1', vocabulary: {'C1', 'D1'})!.value, 'C1');
      expect(snapSlot('C1', vocabulary: {'C1'})!.certainty, Certainty.confirmed);
    });
  });

  group('course codes', () {
    test('"STs2009" -> STS2009, inferred when other cells show STS2009', () {
      final s = snapCourse('STs2009', seen: {'STS2009': 2})!;
      expect((s.value, s.certainty), ('STS2009', Certainty.inferred));
    });
    test('a corrected code no other cell shows is only a guess', () {
      expect(snapCourse('STs2009')!.certainty, Certainty.doubtful);
    });
    test('letters/digits swapped only in their own part: "CSE2O07" -> CSE2007, "C5E2007" -> CSE2007', () {
      expect(snapCourse('CSE2O07', seen: {'CSE2007': 3})!.value, 'CSE2007');
      expect(snapCourse('C5E2007', seen: {'CSE2007': 3})!.value, 'CSE2007');
    });
    test('two real codes one digit apart are both kept (CSE2003 / CSE2013)', () {
      expect(snapCourse('CSE2003', seen: {'CSE2003': 2, 'CSE2013': 3})!.certainty, Certainty.confirmed);
      // ...but a lone reading next to a common code is doubtful.
      expect(snapCourse('CSE2003', seen: {'CSE2003': 1, 'CSE2013': 3})!.certainty, Certainty.doubtful);
    });
    test('not a course code', () {
      expect(snapCourse('ALL'), isNull);
      expect(snapCourse('CSE20077'), isNull);
    });
  });

  group('times', () {
    test('"44:00" is rejected, not guessed (TF-1)', () => expect(snapTime('44:00'), isNull));
    test('clean read', () => expect(snapTime('14:00')!.certainty, Certainty.confirmed));
    test('"14:O0" -> 14:00 inferred; "08.50" -> 08:50 inferred', () {
      expect((snapTime('14:O0')!.value, snapTime('14:O0')!.certainty), ('14:00', Certainty.inferred));
      expect(snapTime('08.50')!.value, '08:50');
    });
    test('Lunch', () {
      expect(snapTime('Lunch')!.value, 'Lunch');
      expect(isLunch('lunch'), isTrue);
      expect(isLunch('L1'), isFalse);
    });
    test('minutes over 59 are rejected', () => expect(snapTime('10:70'), isNull));
  });

  group('class types and rooms', () {
    test('closed list', () {
      expect(snapComponent('ETH')!.certainty, Certainty.confirmed);
      expect((snapComponent('L0')!.value, snapComponent('L0')!.certainty), ('LO', Certainty.inferred));
      expect(snapComponent('EIA')!.certainty, Certainty.doubtful);
    });
    test('rooms: grammar only', () {
      expect(snapVenue('502C-CB')!.certainty, Certainty.confirmed);
      expect(snapVenue('101-AB-2')!.value, '101-AB-2');
      expect(snapVenue('g17-cb')!.certainty, Certainty.doubtful);
    });
  });

  group('class cells are read only when the whole grammar is there', () {
    test('wrapped lines are joined', () {
      final r = parseRegistered(['D1-', 'CSE2013-', 'TH-213-', 'CB-ALL'])!;
      expect((r.slot, r.course, r.component, r.venue), ('D1', 'CSE2013', 'TH', '213-CB'));
    });
    test('a hyphen lost at a line end comes back', () {
      expect(parseRegistered(['L41', 'CSE4004-', 'ELA-', '502C-CB-', 'ALL'])!.canonical, 'L41-CSE4004-ELA-502C-CB-ALL');
    });
    test('unicode dashes', () {
      expect(parseRegistered(['A1–CSE2007—ETH-101-AB-2-ALL'])!.venue, '101-AB-2');
    });
    test('cut off at the top (slot line hidden) or bottom (no ALL): not read', () {
      expect(parseRegistered(['CSE4004-', 'ETH-', 'G17-CB-', 'ALL']), isNull);
      expect(parseRegistered(['D1-', 'CSE2013-', 'TH-213-']), isNull);
      expect(parseRegistered(['E1-']), isNull);
    });
  });

  group('real-phone misreads (bugs.md O-02, O-03, 2026-12-09)', () {
    test('a grid line read as a bar beside Lunch is still Lunch', () {
      expect(isLunch('|Lunch'), isTrue);
      expect(isLunch('| Lunch'), isTrue);
      expect(isLunch('Lunch!'), isTrue);
      expect(isLunch('Luncn'), isTrue);
      expect(isLunch('L1'), isFalse);
      expect(isLunch('|L44'), isFalse);
    });
    test('a bar before a header time is dropped, and the time is not confirmed', () {
      final t = snapTime('|13:30')!;
      expect(t.value, '13:30');
      expect(t.certainty, Certainty.inferred);
      expect(snapTime('|44'), isNull);
    });
    test('lone punctuation is noise, not a slot', () {
      expect(isNoise('!'), isTrue);
      expect(isNoise('|'), isTrue);
      expect(isNoise('L1'), isFalse);
    });
    test('near-misses of a slot name', () {
      expect(slotNearMiss('TEF1', 'TFF1'), isTrue);
      expect(slotNearMiss('TEE1', 'TFF1'), isTrue);
      expect(slotNearMiss('L4', 'L49'), isTrue);
      expect(slotNearMiss('TG1', 'TEE1'), isFalse);
      expect(slotNearMiss('!', 'L1'), isFalse);
    });
  });
}
