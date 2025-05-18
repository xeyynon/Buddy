import 'dart:convert';

import 'package:flutter/material.dart' show ThemeMode;

import '../../app/tokens.dart' show AppAccent;
import '../../core/storage/key_value_store.dart';
import '../reminders/reminder_service.dart';
import '../schedule/weekly_schedule.dart';

/// What the student did about reminder set-up (chunk 17). Kept apart from
/// [ReminderSettings], which is part of the reminder contract.
class ReminderSetup {
  const ReminderSetup({this.offered = false, this.testSentAt, this.testReceivedAt});

  /// The set-up sheet was shown once after the first save. It is never shown
  /// again by itself (no nagging); Settings and the Today notice remain.
  final bool offered;

  /// When the last test reminder was asked for (UTC); null if none is waiting
  /// for an answer.
  final DateTime? testSentAt;

  /// When the student said a test reminder arrived (UTC).
  final DateTime? testReceivedAt;

  ReminderSetup copyWith({
    bool? offered,
    DateTime? Function()? testSentAt,
    DateTime? Function()? testReceivedAt,
  }) =>
      ReminderSetup(
        offered: offered ?? this.offered,
        testSentAt: testSentAt == null ? this.testSentAt : testSentAt(),
        testReceivedAt: testReceivedAt == null ? this.testReceivedAt : testReceivedAt(),
      );

  Map<String, Object?> toJson() => {
        'offered': offered,
        if (testSentAt != null) 'testSentAt': testSentAt!.toUtc().toIso8601String(),
        if (testReceivedAt != null) 'testReceivedAt': testReceivedAt!.toUtc().toIso8601String(),
      };

  /// Lenient: unknown or bad values read as "not done".
  factory ReminderSetup.fromJson(Object? json) {
    if (json is! Map) return const ReminderSetup();
    DateTime? time(Object? v) => v is String ? DateTime.tryParse(v)?.toUtc() : null;
    return ReminderSetup(
      offered: json['offered'] == true,
      testSentAt: time(json['testSentAt']),
      testReceivedAt: time(json['testReceivedAt']),
    );
  }
}

/// Keeps the student's reminder preferences, set-up answers and breaks
/// (holidays and exams) on the phone.
///
/// Lenient like [ReminderSettings.fromJson]: damaged data reads as defaults.
class ReminderSettingsStore {
  ReminderSettingsStore(this._store);

  final KeyValueStore _store;

  static const storageKey = 'fasd.reminderSettings';
  static const setupKey = 'fasd.reminderSetup';
  static const pausesKey = 'fasd.pauses';
  static const appearanceKey = 'fasd.appearance';

  /// Colour theme and light/dark choice. Anything unreadable falls back to the
  /// default (Ink, follow the phone).
  Future<(AppAccent, ThemeMode)> loadAppearance() async {
    final raw = await _store.read(appearanceKey);
    if (raw == null) return (AppAccent.ink, ThemeMode.system);
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return (AppAccent.ink, ThemeMode.system);
      final mode = ThemeMode.values.where((m) => m.name == j['mode']).firstOrNull ?? ThemeMode.system;
      return (AppAccent.byName(j['accent'] as String?), mode);
    } on FormatException {
      return (AppAccent.ink, ThemeMode.system);
    }
  }

  Future<void> saveAppearance(AppAccent accent, ThemeMode mode) =>
      _store.write(appearanceKey, jsonEncode({'accent': accent.name, 'mode': mode.name}));

  Future<ReminderSettings> load() async {
    final raw = await _store.read(storageKey);
    if (raw == null) return const ReminderSettings();
    try {
      return ReminderSettings.fromJson(jsonDecode(raw));
    } on FormatException {
      return const ReminderSettings();
    }
  }

  Future<void> save(ReminderSettings settings) =>
      _store.write(storageKey, jsonEncode(settings.toJson()));

  Future<ReminderSetup> loadSetup() async {
    final raw = await _store.read(setupKey);
    if (raw == null) return const ReminderSetup();
    try {
      return ReminderSetup.fromJson(jsonDecode(raw));
    } on FormatException {
      return const ReminderSetup();
    }
  }

  Future<void> saveSetup(ReminderSetup setup) => _store.write(setupKey, jsonEncode(setup.toJson()));

  /// Breaks, sorted by start. A damaged entry is skipped, not guessed.
  Future<List<Pause>> loadPauses() async {
    final raw = await _store.read(pausesKey);
    if (raw == null) return const [];
    Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return const [];
    }
    if (json is! List) return const [];
    final out = <Pause>[];
    for (final e in json) {
      if (e is! Map) continue;
      final from = e['from'] is String ? DateTime.tryParse(e['from'] as String) : null;
      final to = e['to'] is String ? DateTime.tryParse(e['to'] as String) : null;
      if (from == null || to == null || to.isBefore(from)) continue;
      out.add(Pause(from, to));
    }
    return sortPauses(out);
  }

  Future<void> savePauses(List<Pause> pauses) => _store.write(
      pausesKey,
      jsonEncode([
        for (final p in pauses) {'from': _date(p.from), 'to': _date(p.to)},
      ]));

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Sorted by start, then end.
List<Pause> sortPauses(Iterable<Pause> pauses) => [...pauses]..sort((a, b) {
    final d = a.from.compareTo(b.from);
    return d != 0 ? d : a.to.compareTo(b.to);
  });
