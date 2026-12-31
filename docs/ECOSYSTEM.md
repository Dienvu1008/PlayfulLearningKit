# Ecosystem: several apps, one kit

## What is shared

Every consumer app embeds the same packages (`playful_kit`, optionally `playful_flutter`, `playful_render_3d`) and a content pack. Rewards, inventory, achievements, characters and rooms are implemented once, in the kit. The two demos prove it: `examples/learning_app` (appId `learning_demo`) and `examples/math_app` (appId `math_demo`) differ only in their activities and a few lines of shell code.

## Ownership boundaries

| Thing | Owner | Rule |
|-------|-------|------|
| Profile id | The first app that registers it, or the app's account system | The kit never invents identities. `ensure()` is idempotent and a later app cannot rename or take over a profile (`origin_app` stays). |
| Source of an event | The reporting app | `report()` stamps the app's own id. `source_app` is stored on every event and kept in history. Event ids are unique per source app. |
| XP, inventory, collections, characters, rooms | The profile | One balance and one inventory per profile in a store, whichever app earned them. |
| Learning content and meaning of an activity | The consumer app | The kit sees only event types, attributes and ids. |
| Rules, items, art | The content pack | Versioned, validated in CI. |

## Where a store lives

A store is one SQLite file (or any `PlayfulRepository`). Two apps share a profile when they open the same store. On Android and iOS apps are sandboxed from each other, so separate apps do **not** share a store by default. The kit does not work around the sandbox. Supported ways to share:

1. One host app that embeds several learning modules (works today).
2. Export a `ProfileSnapshot` from one app and restore it in another with the guardian's help (works today, manual).
3. A `SyncTransport` supplied by an app or by the owner's infrastructure (interface only, no implementation shipped).

Only one process should write to a store at a time. The kit serializes writes inside a process but does not coordinate across processes.

## Backup, restore and sync

`kit.backup.export(profileId)` returns a versioned `ProfileSnapshot`: profile, processed events, XP ledger, grants, inventory, achievements, activity history, counters, characters, rooms. `restore` writes it into a store as a new profile and refuses to overwrite an existing one. Restored stores keep idempotency: old events replay as no-ops and one-time rewards are not granted again.

Consistency model for future sync: every record has a globally stable key (event: source app + id, grant: key, XP entry: id, item: id) and changes are append-only or monotonic (XP never decreases, a grant happens once, an unlocked achievement stays unlocked). Merging two copies is therefore a set union with earliest-timestamp wins. Not implemented: merging two divergent snapshots of the same profile. A transport must never be added without the guardian's consent.

## Versioning and compatibility

| Surface | Version | Policy |
|---------|---------|--------|
| SDK | `PlayfulLearningKit.apiVersion` = 1 | Changes only on breaking API changes. Everything exported from `package:playful_kit/playful_kit.dart` is public. |
| Event wire format | `schema_version` 1 | Only optional fields are added within a version. A hash of a fixed event is pinned by a test (`ecosystem_test.dart`) so idempotency survives releases. |
| Content pack | manifest `schema_version` 1, `min_kit_api` | A pack that needs a newer API is refused with a clear message. |
| Database | `PRAGMA user_version` | Migrations are append-only scripts, each run in a transaction. A failing migration rolls back. A database from a newer build is refused untouched. Real production migration history: see `docs/DATABASE.md`. |
| Snapshot | `schema_version` 1 | Unknown versions are refused. |

## Privacy and parental controls

The kit stores a nickname, progress and cosmetic choices on the device. It has no analytics, ads, accounts or network code. Planned but not implemented: a guardian gate in front of `pushTo`, export and delete of a profile, and a "simple graphics, no animation" preference store. Apps that add a transport carry the legal duty for the data they send (for example COPPA and GDPR-K); the kit only guarantees it sends nothing on its own.
