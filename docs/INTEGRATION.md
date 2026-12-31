# Integrating PlayfulLearningKit into your app

This guide is for an app in **its own repository** (for example VietnameseLearning or MathLearning). You never copy kit source code. You depend on the kit through Git, pinned to a release tag or commit.

## 1. Versions and compatibility

| Item | Current | Rule |
|------|---------|------|
| Package version (all kit packages share one) | 0.2.0 | Pre-1.0: a **minor** bump (0.x → 0.y) may break APIs; a patch bump never does. Every break is listed in `CHANGELOG.md` with upgrade steps. |
| `PlayfulLearningKit.apiVersion` | 2 | Increases only on breaking SDK changes. Content packs declare `min_kit_api`. |
| Event wire format | `schema_version` 1 | Only optional fields are added within a version. A golden payload hash test protects idempotency across releases. |
| Database schema | 2 | Upgraded automatically on first open. Never downgraded: an older app refuses a newer database without touching it. |
| Flutter / Dart | 3.47.2 / 3.13.2 | The versions CI tests. Newer stable Flutter deprecates `material.dart` (risk R8). |

Release tags have the form `v0.2.0` and point at commits on `main` that passed CI.

## 2. Add the dependency (Git, pinned)

```yaml
# pubspec.yaml of your app
dependencies:
  playful_kit:                      # logic, storage, guardian, backup
    git:
      url: https://github.com/Dienvu1008/PlayfulLearningKit.git
      path: packages/playful_kit
      ref: v0.2.0                   # a tag, or a full commit SHA
  playful_flutter:                  # widgets (optional)
    git:
      url: https://github.com/Dienvu1008/PlayfulLearningKit.git
      path: packages/playful_flutter
      ref: v0.2.0
  playful_render_3d:                # optional 3D viewer; pulls three_js and ANGLE
    git:
      url: https://github.com/Dienvu1008/PlayfulLearningKit.git
      path: packages/playful_render_3d
      ref: v0.2.0
```

The kit packages depend on each other through relative paths inside the repository, so pub fetches them from the same commit. You do not list `playful_core` or `playful_storage_sqlite` yourself.

**Reproducible builds.** Commit your `pubspec.lock`. It records `resolved-ref`, the exact commit. Use `ref:` with a tag or SHA, never a branch: a branch moves, and `dart pub upgrade` would silently change the kit.

Verified in Phase 09 with a fresh project outside this repository: it resolved `playful_kit`, `playful_core` and `playful_storage_sqlite` at one commit (`resolved-ref` in the lock file), ran the SQLite build hook, and executed SDK calls.

**Content.** Ship your own content pack as a Flutter package or folder (`docs/CONTENT_PACKS.md`). The demo pack is only for trying the kit, and its art license is pending.

**Android.** The SQLite native library is bundled automatically. If you add `playful_render_3d`, install CMake 3.31.4 in the Android SDK (`sdkmanager "cmake;3.31.4"`). If your pub cache and project are on different Windows drives, add `kotlin.incremental=false` to `android/gradle.properties`.

## 3. Initialize

Flutter:

```dart
MaterialApp(
  navigatorKey: navigatorKey,
  home: PlayfulBootstrap(
    appId: 'vietnamese_learning',            // snake_case, unique per app
    profileId: currentChildId,               // your own stable id
    profileName: currentChildNickname,       // a nickname, not a real name
    loadPack: () => ContentPack.fromBundle('my_content_pack'),
    guardian: ParentPinGuardian(navigatorKey),   // see section 6
    builder: (context) => const HomePage(),
  ),
);
```

Without Flutter widgets (or for full control):

```dart
final kit = await PlayfulLearningKit.initialize(
  configuration: PlayfulConfiguration(
    appId: 'math_learning',
    repository: SqliteRepository.open('${supportDir.path}/playful_kit.db'),
    gamification: pack.gamification,
    catalog: pack.catalog,
    guardian: ParentPinGuardian(navigatorKey),
  ),
);
```

Open one kit per database file and keep it for the app's lifetime. Call `kit.close()` when done.

## 4. Several children on one device

```dart
await kit.profiles.ensure('child_a', displayName: 'Mai');
await kit.profiles.ensure('child_b', displayName: 'Nam');
final all = await kit.profiles.list();
```

Every read and write takes a `profileId`. Profiles never share XP, items, characters or rooms. To switch the active child in Flutter, rebuild `PlayfulBootstrap` (or `PlayfulScope`) with another `profileId`. `ensure` is idempotent and never renames an existing profile or changes the app that created it.

## 5. Report activities

```dart
final result = await kit.events.report(
  eventId: pendingId,            // generate once, store with the pending event, reuse on retry
  occurredAt: pendingTime,       // also store and reuse on retry
  localDate: PlayfulEvent.localDateOf(pendingTime),  // the child's calendar day
  eventType: 'exercise_completed',
  profileId: childId,
  activityId: 'spelling_unit3_ex2',
  completed: true,
  accuracy: 0.8,                 // 0..1
  difficulty: 'medium',
  attempts: 2,
);
if (result.newItems.isNotEmpty) { /* RewardListener already celebrates */ }
```

- Retrying with the same id and the same content is safe: the stored result comes back with `replayed: true` and nothing changes.
- The same id with different content throws `EventConflictException`.
- Events for an unregistered profile throw `UnknownProfileException`.
- Never send speed, real names or other personal data in attributes. Rules ignore unknown attributes unless a rule mentions them.

Standard event types, attributes and validation rules are in `docs/EVENT_CONTRACT.md`. The scoring model is in `docs/SCORING.md`.

## 6. Guardian authorization (required for export, restore, delete, sync)

```dart
class ParentPinGuardian implements GuardianAuthorizer {
  ParentPinGuardian(this.navigatorKey);
  final GlobalKey<NavigatorState> navigatorKey;

  @override
  Future<bool> authorize(GuardianRequest request) async {
    final context = navigatorKey.currentContext;
    if (context == null) return false;           // fail closed
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => ParentPinDialog(request: request),   // your UI
        ) ??
        false;
  }
}
```

Without a guardian, the kit uses `DenyAllGuardian` and refuses these operations with `GuardianDeniedException`. See `docs/PRIVACY.md` for what a real check needs and for your app's privacy duties.

## 7. Backup, restore and deletion

```dart
// Export (asks the guardian). The snapshot is JSON; store it where the guardian chose.
final snapshot = await kit.backup.export(childId);
final json = jsonEncode(snapshot!.toJson());

// Restore on another device or after reinstalling (asks the guardian).
// Refuses with SnapshotConflictException if the profile already exists.
await kit.backup.restore(ProfileSnapshot.fromJson((jsonDecode(json) as Map).cast<String, Object?>()));

// Delete a child's data permanently (asks the guardian). Atomic.
final deleted = await kit.profiles.delete(childId);
```

The kit ships no cloud service. `SyncTransport` is an interface for apps that build one. `pushTo` and `restoreFrom` need `ProtectedOperation.sync` approval.

## 8. Platform support

| Platform | Core and 2D UI | 3D viewer | Evidence |
|----------|----------------|-----------|----------|
| Windows 11 (x64) | Platform verified | Platform verified (GPU) | CI integration tests; release benchmark (`docs/PERFORMANCE.md`) |
| Android 14 (x86_64 emulator) | Platform verified: first launch, events, restart after process kill, room and character restore, gallery, background and foreground, `integrity_check` | Runs, but software-rendered at about 24 fps; fallback verified | Two-process runtime test, fallback test |
| Android physical devices | **Not verified** | **Not verified** | None available |
| iOS, macOS, Linux, Web | Not built or tested | Disabled by `Viewer3DSupport` | |

## 9. Upgrading

1. Read `CHANGELOG.md` for every version between yours and the target.
2. Change `ref:` in all kit dependencies to the new tag, then run `flutter pub get` and commit the lock file.
3. Run your tests. On the first launch the database migrates in place. Keep a backup build of the previous app version until users have upgraded. The older version cannot open a migrated database; it refuses with `DatabaseTooNewException` and does not modify the file.

### 0.1.0 → 0.2.0

- Pass `guardian:` if you use `kit.backup`. Without one, export, restore and sync are refused.
- Replace `ProfileSnapshot.export(repo, id)` and `snapshot.restore(repo)` with `kit.backup.export(id)` and `kit.backup.restore(snapshot)`.
- Custom `PlayfulRepository` implementations must add `deleteProfile` and `listActivityProgress`, and must refuse writes for profiles that do not exist. Run `runRepositoryContract` from `package:playful_core/testing.dart`.
- Optionally add `localDate:` to `report()` and `max_per_activity_per_day` to repeatable XP rules (`docs/SCORING.md`).
