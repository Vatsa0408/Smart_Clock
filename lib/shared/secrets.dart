import 'dart:convert';
import 'dart:io';

/// App-private JSON file for credentials. Never part of hydrated state.
/// Android: the app files dir (unreadable by other apps; backup is disabled). Windows: %APPDATA% support dir.
class SecretsStore {
  SecretsStore(Directory dir) : _file = File('${dir.path}${Platform.pathSeparator}secrets.json');

  final File _file;
  Map<String, Object?>? _cache;

  Future<Map<String, Object?>> _read() async {
    if (_cache != null) return _cache!;
    try {
      return _cache = await _file.exists()
          ? (jsonDecode(await _file.readAsString()) as Map).cast<String, Object?>()
          : {};
    } catch (_) {
      return _cache = {}; // corrupt file: start empty rather than crash the clock
    }
  }

  Future<T?> get<T>(String key) async => (await _read())[key] as T?;

  Future<bool> has(String key) async => (await _read()).containsKey(key);

  /// Atomic: write a temp file, then rename over the old one. A null value removes the key.
  Future<void> set(String key, Object? value) async {
    final m = {...await _read()};
    value == null ? m.remove(key) : m[key] = value;
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(jsonEncode(m), flush: true);
    await tmp.rename(_file.path);
    _cache = m;
  }
}
