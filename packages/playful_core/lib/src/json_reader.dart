/// Thrown when configuration, catalog or serialized data is malformed.
///
/// [path] points at the offending location, for example `rules[2].xp`.
class ConfigException implements Exception {
  /// Creates an exception for [path] with a human readable [message].
  ConfigException(this.path, this.message);

  /// JSON path of the problem.
  final String path;

  /// Description of the problem.
  final String message;

  @override
  String toString() => 'ConfigException at $path: $message';
}

/// Typed reader over a JSON object that reports precise paths on errors.
class JsonReader {
  /// Wraps [map], reporting errors relative to [path].
  JsonReader(this.map, [this.path = r'$']);

  /// Creates a reader from an untyped value, which must be a JSON object.
  factory JsonReader.of(Object? value, [String path = r'$']) {
    if (value is Map) {
      return JsonReader(value.cast<String, Object?>(), path);
    }
    throw ConfigException(path, 'expected an object');
  }

  /// The wrapped object.
  final Map<String, Object?> map;

  /// Path of this object in the document.
  final String path;

  String _p(String key) => '$path.$key';

  /// Whether [key] is present and not null.
  bool has(String key) => map[key] != null;

  /// Required string.
  String string(String key) {
    final v = map[key];
    if (v is String && v.isNotEmpty) return v;
    throw ConfigException(_p(key), 'expected a non-empty string');
  }

  /// Optional string.
  String? optString(String key) {
    final v = map[key];
    if (v == null) return null;
    if (v is String) return v;
    throw ConfigException(_p(key), 'expected a string');
  }

  /// Required integer.
  int integer(String key) {
    final v = map[key];
    if (v is int) return v;
    if (v is double && v == v.roundToDouble()) return v.toInt();
    throw ConfigException(_p(key), 'expected an integer');
  }

  /// Optional integer with [fallback].
  int optInt(String key, int fallback) =>
      map[key] == null ? fallback : integer(key);

  /// Optional number with [fallback].
  double optNum(String key, double fallback) {
    final v = map[key];
    if (v == null) return fallback;
    if (v is num) return v.toDouble();
    throw ConfigException(_p(key), 'expected a number');
  }

  /// Optional boolean with [fallback].
  bool optBool(String key, bool fallback) {
    final v = map[key];
    if (v == null) return fallback;
    if (v is bool) return v;
    throw ConfigException(_p(key), 'expected a boolean');
  }

  /// Optional list of objects.
  List<JsonReader> objects(String key) {
    final v = map[key];
    if (v == null) return const [];
    if (v is! List) throw ConfigException(_p(key), 'expected a list');
    return [
      for (var i = 0; i < v.length; i++) JsonReader.of(v[i], '${_p(key)}[$i]'),
    ];
  }

  /// Optional list of strings.
  List<String> strings(String key) {
    final v = map[key];
    if (v == null) return const [];
    if (v is! List) throw ConfigException(_p(key), 'expected a list');
    return [
      for (var i = 0; i < v.length; i++)
        v[i] is String
            ? v[i] as String
            : throw ConfigException('${_p(key)}[$i]', 'expected a string'),
    ];
  }

  /// Optional nested object.
  JsonReader? object(String key) {
    final v = map[key];
    if (v == null) return null;
    return JsonReader.of(v, _p(key));
  }

  /// Optional free-form map (kept as is).
  Map<String, Object?> freeMap(String key) {
    final v = map[key];
    if (v == null) return const {};
    if (v is Map) return Map<String, Object?>.unmodifiable(v.cast());
    throw ConfigException(_p(key), 'expected an object');
  }

  /// Reads an enum-like string restricted to [allowed].
  String oneOf(String key, List<String> allowed, {String? fallback}) {
    final v = map[key];
    if (v == null && fallback != null) return fallback;
    final s = string(key);
    if (!allowed.contains(s)) {
      throw ConfigException(_p(key), 'must be one of ${allowed.join(', ')}');
    }
    return s;
  }
}
