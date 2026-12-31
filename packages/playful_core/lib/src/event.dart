import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'json_reader.dart';

/// Event types defined by the v1 contract. Apps may submit other types
/// that match [EventValidator.typePattern]; configuration decides their meaning.
abstract final class EventTypes {
  /// An activity was started.
  static const activityStarted = 'activity_started';

  /// An activity was completed.
  static const activityCompleted = 'activity_completed';

  /// An exercise was completed.
  static const exerciseCompleted = 'exercise_completed';

  /// A lesson was completed.
  static const lessonCompleted = 'lesson_completed';

  /// A reading activity was completed.
  static const readingActivityCompleted = 'reading_activity_completed';

  /// A skill progressed.
  static const skillProgressed = 'skill_progressed';

  /// A goal was completed.
  static const goalCompleted = 'goal_completed';

  /// All standard types.
  static const all = [
    activityStarted,
    activityCompleted,
    exerciseCompleted,
    lessonCompleted,
    readingActivityCompleted,
    skillProgressed,
    goalCompleted,
  ];
}

/// A subject-independent report from a consumer app.
///
/// Wire format (schema version 1):
/// `event_id, event_type, schema_version, source_app, profile_id,
/// activity_id, occurred_at (UTC ISO-8601), attributes`.
class PlayfulEvent {
  /// Creates an event. [occurredAt] is converted to UTC.
  PlayfulEvent({
    required this.eventId,
    required this.eventType,
    required this.sourceApp,
    required this.profileId,
    required this.activityId,
    required DateTime occurredAt,
    this.schemaVersion = currentSchemaVersion,
    Map<String, Object?> attributes = const {},
  }) : occurredAt = occurredAt.toUtc(),
       attributes = Map.unmodifiable(attributes);

  /// Parses the JSON wire format. Throws [ConfigException] on bad shape.
  factory PlayfulEvent.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json, 'event');
    final at = DateTime.tryParse(r.string('occurred_at'));
    if (at == null) {
      throw ConfigException('event.occurred_at', 'not an ISO-8601 timestamp');
    }
    return PlayfulEvent(
      eventId: r.string('event_id'),
      eventType: r.string('event_type'),
      schemaVersion: r.integer('schema_version'),
      sourceApp: r.string('source_app'),
      profileId: r.string('profile_id'),
      activityId: r.string('activity_id'),
      occurredAt: at,
      attributes: r.freeMap('attributes'),
    );
  }

  /// Latest event schema version understood by this library.
  static const currentSchemaVersion = 1;

  /// Unique within [sourceApp]. Used for idempotency.
  final String eventId;

  /// Snake-case event type.
  final String eventType;

  /// Version of the event contract.
  final int schemaVersion;

  /// Identifier of the reporting app.
  final String sourceApp;

  /// Local profile this event belongs to.
  final String profileId;

  /// App-defined activity identifier.
  final String activityId;

  /// When the activity happened, in UTC.
  final DateTime occurredAt;

  /// Free-form attributes such as `completed`, `accuracy`, `difficulty`.
  final Map<String, Object?> attributes;

  /// Wire format.
  Map<String, Object?> toJson() => {
    'event_id': eventId,
    'event_type': eventType,
    'schema_version': schemaVersion,
    'source_app': sourceApp,
    'profile_id': profileId,
    'activity_id': activityId,
    'occurred_at': occurredAt.toIso8601String(),
    'attributes': attributes,
  };

  /// `YYYY-MM-DD` of [time] in the device's local time zone. Pass the result
  /// as `local_date` (or `report(localDate: ...)`) so days are counted the way
  /// the child lives them.
  static String localDateOf(DateTime time) {
    final d = time.toLocal();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  /// Calendar day of the activity, `YYYY-MM-DD`, used for active-day counts
  /// and daily XP caps.
  ///
  /// Apps should send the child's local date as the `local_date` attribute,
  /// because a UTC date splits a day in the wrong place for most time zones
  /// (for example at 07:00 in Vietnam). Without it the UTC date is used.
  String get activityDay {
    final local = attributes['local_date'];
    if (local is String && EventValidator.isValidLocalDate(local, occurredAt)) {
      return local;
    }
    final d = occurredAt;
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  /// Stable SHA-256 of the canonical JSON, used to detect id reuse.
  String get payloadHash =>
      sha256.convert(utf8.encode(canonicalJson(toJson()))).toString();
}

/// Serializes [value] with sorted map keys so equal data gives equal text.
String canonicalJson(Object? value) => jsonEncode(_canonical(value));

Object? _canonical(Object? v) {
  if (v is Map) {
    final keys = v.keys.cast<String>().toList()..sort();
    return {for (final k in keys) k: _canonical(v[k])};
  }
  if (v is List) return v.map(_canonical).toList();
  return v;
}

/// One problem found while validating an event.
class EventIssue {
  /// Creates an issue about [field].
  const EventIssue(this.field, this.message);

  /// Field name.
  final String field;

  /// Problem description.
  final String message;

  @override
  String toString() => '$field: $message';
}

/// Validates events against the v1 contract.
class EventValidator {
  /// Creates a validator.
  const EventValidator({this.maxClockSkew = const Duration(days: 1)});

  /// Allowed distance into the future for `occurred_at`.
  final Duration maxClockSkew;

  /// Pattern for event types and ids of apps.
  static final typePattern = RegExp(r'^[a-z][a-z0-9_]{1,63}$');

  static final _idPattern = RegExp(r'^[A-Za-z0-9_.:\-]{1,128}$');

  static final _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  /// Whether [value] is a real `YYYY-MM-DD` date at most one day away from the
  /// UTC date of [occurredAt] (time zones span UTC-12 to UTC+14).
  static bool isValidLocalDate(String value, DateTime occurredAt) {
    if (!_datePattern.hasMatch(value)) return false;
    final parsed = DateTime.tryParse('${value}T00:00:00Z');
    if (parsed == null) return false;
    final iso = parsed.toIso8601String().substring(0, 10);
    if (iso != value) return false; // rejects 2026-02-30
    final utc = occurredAt.toUtc();
    final utcDay = DateTime.utc(utc.year, utc.month, utc.day);
    return parsed.difference(utcDay).inDays.abs() <= 1;
  }

  /// Returns all issues; an empty list means the event is valid.
  List<EventIssue> validate(PlayfulEvent e, {DateTime? now}) {
    final issues = <EventIssue>[];
    if (e.schemaVersion != PlayfulEvent.currentSchemaVersion) {
      issues.add(
        EventIssue(
          'schema_version',
          'unsupported version ${e.schemaVersion}; supported: ${PlayfulEvent.currentSchemaVersion}',
        ),
      );
    }
    if (!typePattern.hasMatch(e.eventType)) {
      issues.add(
        const EventIssue(
          'event_type',
          'must be snake_case, 2-64 chars, start with a letter',
        ),
      );
    }
    if (!typePattern.hasMatch(e.sourceApp)) {
      issues.add(
        const EventIssue(
          'source_app',
          'must be snake_case, 2-64 chars, start with a letter',
        ),
      );
    }
    for (final entry in {
      'event_id': e.eventId,
      'profile_id': e.profileId,
      'activity_id': e.activityId,
    }.entries) {
      if (!_idPattern.hasMatch(entry.value)) {
        issues.add(
          EventIssue(
            entry.key,
            'must be 1-128 chars of letters, digits, _ . : -',
          ),
        );
      }
    }
    final limit = (now ?? DateTime.now()).toUtc().add(maxClockSkew);
    if (e.occurredAt.isAfter(limit)) {
      issues.add(const EventIssue('occurred_at', 'is too far in the future'));
    }
    final a = e.attributes;
    final accuracy = a['accuracy'];
    if (accuracy != null &&
        !(accuracy is num && accuracy >= 0 && accuracy <= 1)) {
      issues.add(const EventIssue('attributes.accuracy', 'must be 0..1'));
    }
    final attempts = a['attempts'];
    if (attempts != null && !(attempts is int && attempts >= 1)) {
      issues.add(
        const EventIssue('attributes.attempts', 'must be integer >= 1'),
      );
    }
    final completed = a['completed'];
    if (completed != null && completed is! bool) {
      issues.add(const EventIssue('attributes.completed', 'must be boolean'));
    }
    final localDate = a['local_date'];
    if (localDate != null &&
        !(localDate is String && isValidLocalDate(localDate, e.occurredAt))) {
      issues.add(
        const EventIssue(
          'attributes.local_date',
          'must be YYYY-MM-DD and within one day of occurred_at',
        ),
      );
    }
    final difficulty = a['difficulty'];
    if (difficulty != null && difficulty is! String) {
      issues.add(const EventIssue('attributes.difficulty', 'must be string'));
    }
    return issues;
  }
}
