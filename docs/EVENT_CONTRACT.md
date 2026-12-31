# Event contract v1

An event is a subject-independent report that something happened. The kit does not know what a spelling exercise or an addition is. Rules decide what an event is worth.

## Wire format

```json
{
  "event_id": "evt_001",
  "event_type": "exercise_completed",
  "schema_version": 1,
  "source_app": "vietnamese_learning",
  "profile_id": "profile_example",
  "activity_id": "spelling_1",
  "occurred_at": "2026-12-31T00:00:00Z",
  "attributes": {
    "completed": true,
    "accuracy": 0.85,
    "difficulty": "medium",
    "attempts": 2
  }
}
```

| Field | Rule |
|-------|------|
| `event_id` | 1 to 128 chars of `A-Za-z0-9_.:-`. Unique within `source_app`. |
| `event_type` | snake_case, 2 to 64 chars. Standard types: `activity_started`, `activity_completed`, `exercise_completed`, `lesson_completed`, `reading_activity_completed`, `skill_progressed`, `goal_completed`. Apps may add their own. |
| `schema_version` | Must be `1`. Unknown versions are rejected with a clear error. |
| `source_app` | snake_case id of the reporting app. |
| `profile_id`, `activity_id` | Same character rules as `event_id`. |
| `occurred_at` | ISO-8601. Stored as UTC. At most 1 day in the future. |
| `attributes` | Free-form object. Known keys below. Unknown keys are kept and usable in rule conditions. |

Known attributes: `completed` (bool), `accuracy` (0 to 1), `difficulty` (string), `attempts` (int, at least 1). `duration` or speed values are never used by the default scoring.

## Idempotency

The key is `(source_app, event_id)`. The payload hash is SHA-256 of the canonical JSON (sorted keys).

| Situation | Result |
|-----------|--------|
| First submission | Processed, result stored. |
| Same key, same payload | Stored result returned with `replayed: true`. Nothing changes. |
| Same key, different payload (including a different `occurred_at`) | `EventConflictException`. Nothing changes. |
| Invalid event | `InvalidEventException` listing every problem. Nothing stored. |
| Unknown profile | `UnknownProfileException`. Nothing stored. |

A retrying app must keep the original event (or at least its id and timestamp) and resend it unchanged.

## Processing order

1. Validate. 2. Duplicate check. 3. Activity score. 4. XP rules. 5. Reward rules. 6. Achievements, collections (repeated until nothing new unlocks). 7. Store the result. All inside one database transaction.

## Derived values for rule conditions

Besides the event attributes, rules can test `event_type`, `source_app`, `activity_id`, `activity_score`, `previous_best_score`, `improved`, `first_attempt`.

## Compatibility policy

Within `schema_version` 1 only optional fields may be added. A breaking change creates version 2, and the kit will accept both for at least one minor release.
