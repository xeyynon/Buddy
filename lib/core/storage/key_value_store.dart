import 'package:shared_preferences/shared_preferences.dart';

/// The few string operations the app's storage needs. Injected so tests can use
/// [InMemoryKeyValueStore] instead of the platform plugin.
abstract interface class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Device storage via `shared_preferences` (Android SharedPreferences).
class SharedPreferencesStore implements KeyValueStore {
  SharedPreferencesStore(this._prefs);

  final SharedPreferences _prefs;

  static Future<SharedPreferencesStore> open() async =>
      SharedPreferencesStore(await SharedPreferences.getInstance());

  /// A non-String value under [key] is returned as its text form, so callers see
  /// it as damaged data rather than as "nothing saved".
  @override
  Future<String?> read(String key) async => _prefs.get(key)?.toString();

  @override
  Future<void> write(String key, String value) async {
    final ok = await _prefs.setString(key, value);
    if (!ok) throw StateError('Could not save "$key" to device storage');
  }

  @override
  Future<void> delete(String key) async {
    await _prefs.remove(key);
  }
}

/// For tests and previews.
class InMemoryKeyValueStore implements KeyValueStore {
  InMemoryKeyValueStore([Map<String, String>? initial]) : values = {...?initial};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}
