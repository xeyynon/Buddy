import 'dart:convert';

import '../../models/timetable.dart';
import 'key_value_store.dart';

/// Result of reading the saved timetable. Never throws for bad stored data.
sealed class TimetableLoad {
  const TimetableLoad();
}

/// Nothing has been saved yet (or it was deleted).
class NoTimetable extends TimetableLoad {
  const NoTimetable();
}

class LoadedTimetable extends TimetableLoad {
  const LoadedTimetable(this.timetable);
  final Timetable timetable;
}

/// Something is stored but cannot be used. The raw value is left in place so a
/// newer app version (or a bug fix) can still read it; saving a new import
/// replaces it.
class UnreadableTimetable extends TimetableLoad {
  const UnreadableTimetable(this.reason);
  final UnreadableReason reason;
}

enum UnreadableReason {
  /// Not valid JSON, or the wrong shape.
  corrupt,

  /// Written by a newer app version (schemaVersion higher than this app knows).
  newerVersion,
}

/// Saves and loads the one current timetable.
///
/// Stored as `{"schemaVersion": N, "timetable": {...}}` under [storageKey].
class TimetableRepository {
  TimetableRepository(this._store);

  final KeyValueStore _store;

  static const storageKey = 'fasd.timetable';

  /// Bump when the stored shape changes, and add a migration in [_decode].
  static const schemaVersion = 1;

  Future<TimetableLoad> load() async {
    final raw = await _store.read(storageKey);
    if (raw == null) return const NoTimetable();
    return _decode(raw);
  }

  Future<void> save(Timetable timetable) => _store.write(
      storageKey,
      jsonEncode({'schemaVersion': schemaVersion, 'timetable': timetable.toJson()}));

  Future<void> delete() => _store.delete(storageKey);

  TimetableLoad _decode(String raw) {
    try {
      final envelope = jsonDecode(raw);
      if (envelope is! Map) return const UnreadableTimetable(UnreadableReason.corrupt);
      final version = envelope['schemaVersion'];
      if (version is! int || version < 1) {
        return const UnreadableTimetable(UnreadableReason.corrupt);
      }
      if (version > schemaVersion) {
        return const UnreadableTimetable(UnreadableReason.newerVersion);
      }
      // version == 1: current shape; older versions would be migrated here.
      return LoadedTimetable(Timetable.fromJson(envelope['timetable']));
    } on FormatException {
      return const UnreadableTimetable(UnreadableReason.corrupt);
    }
  }
}
