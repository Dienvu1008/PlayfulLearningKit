# Privacy and guardian authorization

## What the kit stores

On the device only, in one SQLite file per app (or per shared store):

| Data | Example |
|------|---------|
| Profile | Id chosen by the app, a nickname, XP, level, timestamps, the app that created it |
| Activity events | Event type, activity id, app id, time, and the attributes the app sent (for example `completed`, `accuracy`) |
| Derived progress | XP ledger, counters, achievements, grants, inventory, character outfits, room layouts |

The kit has **no network code, no analytics, no advertising, no accounts and no crash reporting.** It never sends anything off the device on its own.

## Protected operations

Four operations act on a child's whole data set. The SDK refuses them unless a guardian approves:

| Operation | API | `ProtectedOperation` |
|-----------|-----|----------------------|
| Export a profile | `kit.backup.export` | `exportProfile` |
| Restore or import a profile | `kit.backup.restore` | `restoreProfile` |
| Delete a profile | `kit.profiles.delete` | `deleteProfile` |
| Sync through a transport | `kit.backup.pushTo`, `kit.backup.restoreFrom` | `sync` |

The check is inside the SDK, not in a widget. With no configuration the kit uses `DenyAllGuardian` and refuses all four. A refusal throws `GuardianDeniedException` before anything is read, written or sent. An authorizer that throws counts as a refusal. The kit asks on every call and caches nothing.

`package:playful_kit` does not export the unguarded storage functions. They live in `package:playful_core/storage_admin.dart` for trusted tooling and tests. The app owns its repository object, so code with direct repository access is trusted app code. The guardian check protects the SDK surface; it is not a sandbox against the app itself.

### Supplying an authorizer

```dart
class PinGuardian implements GuardianAuthorizer {
  PinGuardian(this.navigatorKey);
  final GlobalKey<NavigatorState> navigatorKey;

  @override
  Future<bool> authorize(GuardianRequest r) async {
    final ok = await showDialog<bool>(
      context: navigatorKey.currentContext!,
      builder: (_) => GrownUpPinDialog(
        title: switch (r.operation) {
          ProtectedOperation.deleteProfile => 'Delete ${r.profileName ?? r.profileId}?',
          ProtectedOperation.exportProfile => 'Copy ${r.profileName ?? r.profileId}\'s progress?',
          ProtectedOperation.restoreProfile => 'Restore a saved profile?',
          ProtectedOperation.sync => 'Send progress to your account?',
        },
      ),
    );
    return ok ?? false;
  }
}

PlayfulBootstrap(..., guardian: PinGuardian(navigatorKey));
// or, without Flutter:
PlayfulConfiguration(..., guardian: PinGuardian(...));
```

A dialog the child can dismiss with one tap is not a real check. Use something a young child cannot pass easily: a PIN set by the parent, the platform's device authentication, or the parent's account in your own backend.

## Responsibilities of consumer apps

The kit cannot meet legal duties for an app. Each app must:

1. Decide its legal basis and parental consent flow under the laws that apply to it (for example COPPA in the US, GDPR and the UK Age Appropriate Design Code in Europe).
2. Supply a real `GuardianAuthorizer` before offering export, restore, deletion or sync.
3. Use nicknames, not real names, as `displayName`. Never put personal data in event attributes or profile ids.
4. If it adds a `SyncTransport`: say where data goes, encrypt it in transit and at rest, and let the guardian delete the remote copy too.
5. Give the guardian a way to delete a profile (`kit.profiles.delete`). It removes every record the profile owns, atomically (`docs/DATABASE.md`).
6. Not add analytics, advertising or tracking SDKs to code paths that see kit data.

## Limits

- The SQLite file is not encrypted. It relies on the platform's app sandbox. Apps that need encryption at rest can use SQLCipher through the `sqlite3` package's build options. This is not tested here.
- Backups made by the operating system (for example Android Auto Backup) may copy the database. Apps should decide whether to exclude it.
- Rows moved to `orphan_records` by migration 2 belong to no profile and are not removed by `profiles.delete`.
