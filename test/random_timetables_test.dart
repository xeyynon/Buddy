// Random timetables that are NOT the user's: random courses on random,
// non-clashing slots of the 8 real VTOP layouts, rendered as a VTOP copy.
// Checked against an answer key built without app code
// (test/support/random_timetable.dart). Seeds are fixed so failures reproduce.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/text_importer.dart';

import 'support/app_harness.dart';
import 'support/grid_from_copy.dart';
import 'support/import_helpers.dart';
import 'support/random_timetable.dart';

RandomTimetable make(int seed) {
  final rng = Random(seed);
  final folders = gridSemesters.keys.toList();
  return randomTimetable(folders[rng.nextInt(folders.length)], rng);
}

void main() {
  group('80 random timetables import exactly as the answer key says', () {
    for (var seed = 1; seed <= 80; seed++) {
      test('seed $seed', () {
        final r = make(seed);
        expect(r.periods, isNotEmpty);
        final outcome = importFromText(r.text, layouts: seedLayouts);
        if (outcome is ImportFailed) fail('${r.folder}: ${outcome.message}');
        final d = (outcome as ImportReady).draft;
        expect(d.notes, isEmpty, reason: r.folder);
        expect(d.toReview.map((s) => '$s ${s.notes}'), isEmpty, reason: r.folder);
        final got = {
          for (final s in d.sessions)
            '${s.dayLabel} ${s.kind.name == 'lab' ? 'LAB' : 'THEORY'} col${s.column} ${s.slot} '
                '${s.courseCode} ${s.component} ${s.venue} ${s.time}': s.title,
        };
        final want = {for (final p in r.periods) p.key: p.title};
        expect(got.keys.toSet(), want.keys.toSet(), reason: r.folder);
        got.forEach((k, title) => expect(title, want[k], reason: k));
        expect(d.withoutClasses.map((e) => e.courseCode), r.projects);
        expect(d.semesterId, r.folder.substring(0, 9));
      });
    }
  });

  group('random timetables through the real app screens (paste → review → save → Today)', () {
    for (var seed = 101; seed <= 106; seed++) {
      testWidgets('seed $seed', (tester) async {
        final r = make(seed);
        final rng = Random(seed);
        // A random moment in the week of Mon 14 – Sun 20 Dec 2026, 07:00–20:59 IST.
        final day = 14 + rng.nextInt(7), hour = 7 + rng.nextInt(14), minute = rng.nextInt(60);
        final now = DateTime.utc(2026, 12, day, hour, minute).subtract(const Duration(hours: 5, minutes: 30));
        final h = Harness(clipboard: r.text, clock: () => now);
        await h.pump(tester);

        await tapAndSettle(tester, find.text('Import timetable'));
        await tapAndSettle(tester, find.text('Copy the page'));
        await tapAndSettle(tester, find.text('Paste copied page'));
        expect(find.textContaining(RegExp('^${r.periods.length} (classes|periods) read')), findsOneWidget,
            reason: r.folder);
        expect(find.text('Check'), findsNothing);
        await tapAndSettle(tester, find.text('Save timetable'));

        // Answer key for this moment (campus wall clock).
        final wd = DateTime.utc(2026, 12, day).weekday;
        final nowMin = hour * 60 + minute;
        final blocks = r.blocks;
        final current = blocks.where((b) =>
            weekdayOf[b.first.day] == wd && b.first.start <= nowMin && nowMin < b.last.end);
        if (current.isNotEmpty) {
          final c = current.first;
          final card = find.ancestor(of: find.textContaining('Ends in'), matching: find.byType(Column)).first;
          expect(find.descendant(of: card, matching: find.text(c.first.venue)), findsOneWidget,
              reason: 'now should be ${c.first.code} in ${c.first.venue}');
          expect(find.descendant(of: card, matching: find.textContaining(c.first.code)), findsOneWidget);
          expect(find.descendant(of: card, matching: find.text('${hhmm(c.first.start)}–${hhmm(c.last.end)}')),
              findsOneWidget);
        } else {
          expect(find.textContaining('Ends in'), findsNothing, reason: 'no class should be on now');
        }

        // Next: earliest block start strictly after now, looking up to a week ahead.
        List<KeyPeriod>? next;
        var bestAt = 1 << 30, nextAhead = 0;
        for (final b in blocks) {
          for (var ahead = 0; ahead <= 7; ahead++) {
            if ((wd - 1 + ahead) % 7 + 1 != weekdayOf[b.first.day]) continue;
            final at = ahead * 1440 + b.first.start;
            if (at > nowMin && at < bestAt) {
              bestAt = at;
              next = b;
              nextAhead = ahead;
            }
          }
        }
        if (next != null) {
          // The card's label: "Starts in …" today, "Tomorrow, Friday 18 December", or the date.
          const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
          const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
              'September', 'October', 'November', 'December'];
          final date = DateTime.utc(2026, 12, day + nextAhead);
          final dateText = '${weekdays[date.weekday - 1]} ${date.day} ${months[date.month - 1]}';
          final label = switch (nextAhead) {
            0 => find.textContaining('Starts in '),
            1 => find.text('Tomorrow, $dateText'),
            _ => find.text(dateText),
          };
          expect(label, findsWidgets, reason: 'next label for ahead=$nextAhead ($dateText)');
          final card = find.ancestor(of: label, matching: find.byType(Column)).first;
          expect(find.descendant(of: card, matching: find.textContaining(next.first.code)), findsOneWidget,
              reason: 'next should be ${next.first.day} ${hhmm(next.first.start)} ${next.first.code}');
          expect(find.descendant(of: card, matching: find.text(next.first.venue)), findsOneWidget);
        }
      });
    }
  });
}
