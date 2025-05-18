// TEST-ONLY: builds a random, valid VTOP Time Table copy on one of the real
// captured layouts, plus an independent answer key.
//
// The answer key never uses app code: times come straight from the printed
// header with the simple rule "a minute ending in 1 is a duplicate column of
// hh:m0" (checked on all 8 captured grids by MD/assets/check_fixtures_against_vtop.py).
import 'dart:math';

import 'grid_from_copy.dart';

/// One registered period in the answer key.
class KeyPeriod {
  KeyPeriod(this.day, this.lab, this.col, this.slot, this.code, this.comp, this.venue, this.title,
      this.start, this.end);
  final String day; // TUE
  final bool lab;
  final int col;
  final String slot, code, comp, venue, title;
  final int start, end; // minutes of day

  String get key => '$day ${lab ? 'LAB' : 'THEORY'} col$col $slot $code $comp $venue '
      '${hhmm(start)}-${hhmm(end)}';
}

String hhmm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

const weekdayOf = {'MON': 1, 'TUE': 2, 'WED': 3, 'THU': 4, 'FRI': 5, 'SAT': 6, 'SUN': 7};

class RandomTimetable {
  RandomTimetable(this.folder, this.text, this.periods, this.projects);
  final String folder;
  final String text;
  final List<KeyPeriod> periods;

  /// Course codes of rows with NILL slots (no classes).
  final List<String> projects;

  /// Periods merged when one ends exactly as the next starts (same day, kind,
  /// course, component, venue) — what Today/Timetable call a class.
  List<List<KeyPeriod>> get blocks {
    final sorted = [...periods]..sort((a, b) {
        final d = weekdayOf[a.day]!.compareTo(weekdayOf[b.day]!);
        return d != 0 ? d : a.start.compareTo(b.start);
      });
    final out = <List<KeyPeriod>>[];
    for (final p in sorted) {
      final i = out.lastIndexWhere((b) =>
          b.last.day == p.day &&
          b.last.end == p.start &&
          b.last.lab == p.lab &&
          b.last.code == p.code &&
          b.last.comp == p.comp &&
          b.last.venue == p.venue);
      if (i < 0) {
        out.add([p]);
      } else {
        out[i].add(p);
      }
    }
    return out;
  }
}

int _minutes(String raw) {
  final p = raw.split(':');
  var m = int.parse(p[0]) * 60 + int.parse(p[1]);
  if (raw.endsWith('1')) m -= 1; // duplicate column (09:01 → 09:00)
  return m;
}

const _prefixes = ['CSE', 'MAT', 'PHY', 'ECE', 'STS', 'ENG', 'CHY', 'MGT', 'HUM', 'BIO', 'EEE', 'MEC'];
const _words = [
  'Advanced', 'Applied', 'Data', 'Systems', 'Theory', 'Design', 'Networks', 'Signals', 'Logic',
  'Physics', 'Chemistry', 'Communication', 'Analysis', 'Machine', 'Learning', 'Computing',
  'Introduction to', 'Fundamentals of', 'Structures', 'Methods', 'Security', 'Graphics', 'Optics',
];

/// A random timetable on the layout of [folder] (a captured VTOP grid).
RandomTimetable randomTimetable(String folder, Random rng) {
  final lines = text(folder).replaceAll('\r', '').split('\n');
  final h = lines.indexWhere((l) => l.startsWith('THEORY\tStart\t'));
  final header = lines.sublist(h, h + 4);
  final ts = header[0].split('\t').sublist(2), te = header[1].split('\t').sublist(1);
  final ls = header[2].split('\t').sublist(2), le = header[3].split('\t').sublist(1);

  // Bare slot names per cell (registered cells of the real student reduced to their slot).
  String? bare(String c) {
    if (c == 'Lunch' || RegExp(r'^[-_]*$').hasMatch(c)) return null;
    return c.endsWith('-ALL') ? c.split('-').first : c;
  }

  final days = <(String, List<String>, List<String>)>[]; // label, theory raw, lab raw
  for (var k = h + 4; k + 1 < lines.length && RegExp(r'^[A-Z]{3}\tTHEORY\t').hasMatch(lines[k]); k += 2) {
    final t = lines[k].split('\t');
    days.add((t[0], t.sublist(2), lines[k + 1].split('\t').sublist(1)));
  }
  String cellText(String raw) {
    final b = bare(raw);
    return b ?? (raw == 'Lunch' ? 'Lunch' : raw);
  }

  final theoryGrid = [for (final d in days) [for (final c in d.$2) cellText(c)]];
  final labGrid = [for (final d in days) [for (final c in d.$3) cellText(c)]];

  final taken = <String, List<(int, int)>>{}; // day → busy intervals
  bool free(String day, int s, int e) => (taken[day] ?? []).every((iv) => e <= iv.$1 || s >= iv.$2);
  void take(String day, int s, int e) => (taken[day] ??= []).add((s, e));

  final usedCodes = <String>{};
  String newCode() {
    while (true) {
      final c = '${_prefixes[rng.nextInt(_prefixes.length)]}${1000 + rng.nextInt(9000)}';
      if (usedCodes.add(c)) return c;
    }
  }

  String newTitle() {
    final n = 2 + rng.nextInt(4);
    final t = [for (var i = 0; i < n; i++) _words[rng.nextInt(_words.length)]].join(' ');
    return rng.nextInt(6) == 0 ? '$t - Part II' : t; // sometimes a title with " - "
  }

  String newVenue() => switch (rng.nextInt(5)) {
        0 => '${100 + rng.nextInt(500)}-CB',
        1 => '${100 + rng.nextInt(400)}-AB-${1 + rng.nextInt(2)}',
        2 => 'G${10 + rng.nextInt(20)}-CB',
        3 => '${500 + rng.nextInt(20)}${'ABC'[rng.nextInt(3)]}-CB',
        _ => '${200 + rng.nextInt(50)}-A-AB-2',
      };

  final periods = <KeyPeriod>[];
  final rows = <(String code, String title, String type, double credits, List<String> slots, String venue)>[];

  // Theory slot names available in this layout, with every position they occupy.
  final theoryPositions = <String, List<(int, int)>>{}; // slot → (dayIndex, col)
  for (var d = 0; d < days.length; d++) {
    for (var c = 0; c < theoryGrid[d].length; c++) {
      final s = bare(days[d].$2[c]);
      if (s != null && !s.contains('/') && !s.startsWith('CLUB') && !s.startsWith('ECS')) {
        (theoryPositions[s] ??= []).add((d, c));
      }
    }
  }
  final names = theoryPositions.keys.toList()..shuffle(rng);

  final courses = 3 + rng.nextInt(6);
  var nameIdx = 0;
  for (var k = 0; k < courses && nameIdx < names.length; k++) {
    // 1–3 theory slots that fit without clashes.
    final want = 1 + rng.nextInt(3);
    final chosen = <String>[];
    while (chosen.length < want && nameIdx < names.length) {
      final s = names[nameIdx++];
      final pos = theoryPositions[s]!;
      final ok = pos.every((p) {
        final day = days[p.$1].$1;
        return free(day, _minutes(ts[p.$2]), _minutes(te[p.$2]));
      });
      if (!ok) continue;
      for (final p in pos) {
        take(days[p.$1].$1, _minutes(ts[p.$2]), _minutes(te[p.$2]));
      }
      chosen.add(s);
    }
    if (chosen.isEmpty) break;
    final code = newCode(), title = newTitle(), venue = newVenue();
    final embedded = rng.nextBool();
    final comp = embedded ? 'ETH' : 'TH';
    for (final s in chosen) {
      for (final p in theoryPositions[s]!) {
        theoryGrid[p.$1][p.$2] = '$s-$code-$comp-$venue-ALL';
        periods.add(KeyPeriod(days[p.$1].$1, false, p.$2, s, code, comp, venue, title,
            _minutes(ts[p.$2]), _minutes(te[p.$2])));
      }
    }
    rows.add((code, title, embedded ? 'Embedded Theory' : 'Theory Only', chosen.length.toDouble(), chosen, venue));

    // Embedded courses often have a lab: two neighbouring lab cells on one day.
    if (embedded && rng.nextInt(3) > 0) {
      final labVenue = newVenue();
      for (var attempt = 0; attempt < 40; attempt++) {
        final d = rng.nextInt(days.length);
        final c = rng.nextInt(labGrid[d].length - 1);
        // next non-duplicate lab column with a slot name
        var c2 = c + 1;
        while (c2 < labGrid[d].length && bare(days[d].$3[c2]) == null && days[d].$3[c2] != 'Lunch') {
          c2++;
        }
        if (c2 >= labGrid[d].length) continue;
        final s1 = bare(days[d].$3[c]), s2 = bare(days[d].$3[c2]);
        if (s1 == null || s2 == null || !RegExp(r'^L\d+$').hasMatch(s1) || !RegExp(r'^L\d+$').hasMatch(s2)) continue;
        if (ls[c] == 'Lunch' || ls[c2] == 'Lunch') continue;
        final day = days[d].$1;
        final a = (_minutes(ls[c]), _minutes(le[c])), b = (_minutes(ls[c2]), _minutes(le[c2]));
        if (!free(day, a.$1, a.$2) || !free(day, b.$1, b.$2)) continue;
        take(day, a.$1, a.$2);
        take(day, b.$1, b.$2);
        labGrid[d][c] = '$s1-$code-ELA-$labVenue-ALL';
        labGrid[d][c2] = '$s2-$code-ELA-$labVenue-ALL';
        periods.add(KeyPeriod(day, true, c, s1, code, 'ELA', labVenue, title, a.$1, a.$2));
        periods.add(KeyPeriod(day, true, c2, s2, code, 'ELA', labVenue, title, b.$1, b.$2));
        rows.add((code, title, 'Embedded Lab', 1.0, [s1, s2], labVenue));
        break;
      }
    }
  }

  // Sometimes a project with no classes (NILL - NIL-ONL).
  final projects = <String>[];
  if (rng.nextInt(3) == 0) {
    final code = newCode();
    projects.add(code);
    rows.add((code, newTitle(), 'Project', 2.0, const [], 'NIL-ONL'));
  }

  final semesterId = folder.substring(0, 9);
  final b = StringBuffer()
    ..writeln(' \n23XXX0000 (STUDENT) \n Time Table\nSemester\n* Only Registered Semester')
    ..writeln('Select\tSl.No\tClass Group\tCourse\tL T P J C\tCategory\tCourse Option\tClass Nbr\tSlot -\n'
        'Venue\tFaculty Details\tRegistered / Updated\nDate & Time\tAttendance\nDate - Type\tStatus & Ref No');
  var n = 0;
  var total = 0.0;
  for (final r in rows) {
    n++;
    total += r.$4;
    final nbr = '$semesterId${(100000 + rng.nextInt(900000))}';
    final slots = r.$5.isEmpty ? 'NILL' : r.$5.join('+');
    b.write('\t$n\tGeneral (Semester)\t\n${r.$1} - ${r.$2}\n( ${r.$3} )\n'
        '${r.$4.toInt()} 0 0 0 ${r.$4.toStringAsFixed(1)}\t-\t\nRegular\n$nbr\t\n$slots -\n${r.$6}\n'
        'Test Faculty $n -\nSCOPE\n17-Nov-2024 11:50\t18-Nov-2024\n- Biometric\tSubject to Offering\n');
  }
  b.writeln('Total Number Of Credits: ${total.toStringAsFixed(1)}');
  for (final l in header) {
    b.writeln(l);
  }
  for (var d = 0; d < days.length; d++) {
    b.writeln('${days[d].$1}\tTHEORY\t${theoryGrid[d].join('\t')}');
    b.writeln('LAB\t${labGrid[d].join('\t')}');
  }
  return RandomTimetable(folder, b.toString(), periods, projects);
}
