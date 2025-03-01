import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable/core/storage/key_value_store.dart';
import 'package:timetable/core/storage/timetable_repository.dart';
import 'package:timetable/models/class_session.dart';
import 'package:timetable/models/clock_time.dart';
import 'package:timetable/models/timetable.dart';

const _days = {'MON': 1, 'TUE': 2, 'WED': 3, 'THU': 4, 'FRI': 5, 'SAT': 6, 'SUN': 7};

/// The user's semester 4 (Winter 2024-25), from the VTOP-verified fixture.
/// Test-only conversion: one session per registered cell (no lab merging here).
Timetable sem4() {
  final doc = jsonDecode(
          File('test/fixtures/screenshots/sem4_layoutA.expected.json').readAsStringSync())
      as Map<String, dynamic>;
  return Timetable(
    semester: 'Winter Semester 2024-25',
    campus: 'VIT-AP',
    importedAt: DateTime.utc(2026, 12, 9, 10, 30),
    source: ImportSource.copiedText,
    sessions: [
      for (final s in (doc['sessions'] as List).cast<Map<String, dynamic>>())
        ClassSession(
          weekday: _days[s['day']]!,
          start: ClockTime.parse(s['start']),
          end: ClockTime.parse(s['end']),
          kind: s['row'] == 'LAB' ? SessionKind.lab : SessionKind.theory,
          slots: [s['slot'] as String],
          courseCode: s['course'],
          component: s['component'],
          venue: s['venue'],
        ),
    ],
  );
}

/// Semester 8 (Winter 2026-27): internship only, no classes at all.
Timetable internshipOnly() => Timetable(
      semester: 'Winter Semester 2026-27',
      campus: 'VIT-AP',
      importedAt: DateTime.utc(2026, 12, 9),
      source: ImportSource.copiedText,
      sessions: const [],
    );

void main() {
  late InMemoryKeyValueStore store;
  late TimetableRepository repo;

  setUp(() {
    store = InMemoryKeyValueStore();
    repo = TimetableRepository(store);
  });

  test('nothing saved -> NoTimetable', () async {
    expect(await repo.load(), isA<NoTimetable>());
  });

  test('save then load returns an equal timetable (22 sessions of semester 4)', () async {
    final t = sem4();
    expect(t.sessions.length, 22);
    await repo.save(t);
    final loaded = await repo.load();
    expect(loaded, isA<LoadedTimetable>());
    final back = (loaded as LoadedTimetable).timetable;
    expect(back, t);
    expect(back.sessions.length, 22);
    expect(back.sessions.first.toString(), 'ClassSession(TUE 09:00-09:50 A1 CSE2007 ETH 101-AB-2)');
  });

  test('a semester with no classes round-trips', () async {
    await repo.save(internshipOnly());
    final back = (await repo.load() as LoadedTimetable).timetable;
    expect(back.sessions, isEmpty);
    expect(back.semester, 'Winter Semester 2026-27');
  });

  test('stored envelope has the schema version', () async {
    await repo.save(internshipOnly());
    final raw = jsonDecode(store.values[TimetableRepository.storageKey]!) as Map;
    expect(raw['schemaVersion'], 1);
    expect((raw['timetable'] as Map)['source'], 'copiedText');
  });

  test('saving replaces the previous timetable', () async {
    await repo.save(sem4());
    await repo.save(internshipOnly());
    expect((await repo.load() as LoadedTimetable).timetable.sessions, isEmpty);
  });

  test('delete -> NoTimetable', () async {
    await repo.save(sem4());
    await repo.delete();
    expect(await repo.load(), isA<NoTimetable>());
  });

  test('importedAt is kept as the same instant in UTC', () async {
    final local = Timetable(
      semester: 'S',
      campus: 'VIT-AP',
      importedAt: DateTime.parse('2026-12-09T16:00:00+05:30'),
      source: ImportSource.manual,
      sessions: const [],
    );
    await repo.save(local);
    final back = (await repo.load() as LoadedTimetable).timetable;
    expect(back.importedAt, DateTime.utc(2026, 12, 9, 10, 30));
  });

  group('damaged stored data never throws', () {
    String validWith(void Function(Map<String, dynamic> timetable) edit) {
      final envelope = {'schemaVersion': 1, 'timetable': sem4().toJson()};
      edit(envelope['timetable'] as Map<String, dynamic>);
      return jsonEncode(envelope);
    }

    final corrupt = <String, String Function()>{
      'not JSON': () => '{"schemaVersion": 1, "timet',
      'empty string': () => '',
      'JSON array': () => '[1,2,3]',
      'no schemaVersion': () => jsonEncode({'timetable': sem4().toJson()}),
      'schemaVersion 0': () => jsonEncode({'schemaVersion': 0, 'timetable': {}}),
      'schemaVersion as string': () => jsonEncode({'schemaVersion': '1', 'timetable': {}}),
      'timetable missing': () => jsonEncode({'schemaVersion': 1}),
      'session with end before start': () =>
          validWith((t) => ((t['sessions'] as List).first as Map)['end'] = '08:00'),
      'unknown source': () => validWith((t) => t['source'] = 'email'),
      'bad importedAt': () => validWith((t) => t['importedAt'] = 'yesterday'),
      'empty semester': () => validWith((t) => t['semester'] = ' '),
    };
    corrupt.forEach((name, raw) {
      test('$name -> Unreadable(corrupt)', () async {
        store.values[TimetableRepository.storageKey] = raw();
        final r = await repo.load();
        expect(r, isA<UnreadableTimetable>());
        expect((r as UnreadableTimetable).reason, UnreadableReason.corrupt);
      });
    });

    test('newer schema -> Unreadable(newerVersion), raw value kept', () async {
      final raw = jsonEncode({'schemaVersion': 2, 'timetable': {}});
      store.values[TimetableRepository.storageKey] = raw;
      final r = await repo.load();
      expect((r as UnreadableTimetable).reason, UnreadableReason.newerVersion);
      expect(store.values[TimetableRepository.storageKey], raw);
    });

    test('a new save replaces unreadable data', () async {
      store.values[TimetableRepository.storageKey] = 'garbage';
      await repo.save(internshipOnly());
      expect(await repo.load(), isA<LoadedTimetable>());
    });
  });

  group('SharedPreferencesStore (plugin in test mode)', () {
    test('round trip through SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = TimetableRepository(await SharedPreferencesStore.open());
      expect(await repo.load(), isA<NoTimetable>());
      await repo.save(sem4());
      expect((await repo.load() as LoadedTimetable).timetable, sem4());
      await repo.delete();
      expect(await repo.load(), isA<NoTimetable>());
    });

    test('a non-string value under the key is reported as corrupt, not as nothing saved',
        () async {
      SharedPreferences.setMockInitialValues({TimetableRepository.storageKey: 42});
      final repo = TimetableRepository(await SharedPreferencesStore.open());
      final r = await repo.load();
      expect((r as UnreadableTimetable).reason, UnreadableReason.corrupt);
    });
  });
}
