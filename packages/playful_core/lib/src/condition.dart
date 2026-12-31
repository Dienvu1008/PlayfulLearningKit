import 'json_reader.dart';

/// A single comparison over a flat context map.
///
/// JSON: `{"attr": "accuracy", "op": "gte", "value": 0.8}`.
/// Operators: eq, neq, gt, gte, lt, lte, in, exists.
/// A missing attribute makes every operator except `neq` and `exists:false` fail.
class Condition {
  /// Creates a condition.
  const Condition(this.attr, this.op, [this.value]);

  /// Parses a condition.
  factory Condition.fromJson(JsonReader r) {
    final op = r.oneOf('op', ops);
    if (op != 'exists' && r.map['value'] == null) {
      throw ConfigException('${r.path}.value', 'required for operator $op');
    }
    return Condition(r.string('attr'), op, r.map['value']);
  }

  /// Supported operators.
  static const ops = ['eq', 'neq', 'gt', 'gte', 'lt', 'lte', 'in', 'exists'];

  /// Context key to read.
  final String attr;

  /// Operator name.
  final String op;

  /// Comparison value.
  final Object? value;

  /// Evaluates against [context].
  bool test(Map<String, Object?> context) {
    final actual = context[attr];
    switch (op) {
      case 'exists':
        final want = value is bool ? value as bool : true;
        return (actual != null) == want;
      case 'eq':
        return actual != null && _eq(actual, value);
      case 'neq':
        return actual == null || !_eq(actual, value);
      case 'in':
        final list = value;
        return actual != null &&
            list is List &&
            list.any((e) => _eq(actual, e));
      default:
        if (actual is! num || value is! num) return false;
        final a = actual;
        final b = value as num;
        return switch (op) {
          'gt' => a > b,
          'gte' => a >= b,
          'lt' => a < b,
          'lte' => a <= b,
          _ => false,
        };
    }
  }

  static bool _eq(Object a, Object? b) {
    if (a is num && b is num) return a == b;
    return a == b;
  }

  /// JSON form.
  Map<String, Object?> toJson() => {
    'attr': attr,
    'op': op,
    if (value != null) 'value': value,
  };

  /// Parses a list under [key] and returns it.
  static List<Condition> list(JsonReader r, String key) => [
    for (final c in r.objects(key)) Condition.fromJson(c),
  ];

  /// True when every condition in [all] passes.
  static bool allPass(List<Condition> all, Map<String, Object?> context) =>
      all.every((c) => c.test(context));
}
