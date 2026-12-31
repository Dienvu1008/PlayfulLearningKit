# Integrating PlayfulLearningKit

## 1. Add the packages

The packages are not published yet. In a workspace or with path dependencies:

```yaml
dependencies:
  playful_kit: { path: ../PlayfulLearningKit/packages/playful_kit }        # logic only
  playful_flutter: { path: ../PlayfulLearningKit/packages/playful_flutter } # widgets
  playful_demo_pack: { path: ../PlayfulLearningKit/content/demo_pack }      # sample content
```

## 2. Start the kit (Flutter)

```dart
PlayfulBootstrap(
  appId: 'my_math_app',                 // snake_case, identifies your app in events
  profileId: 'local_kid',
  profileName: 'Mai',
  loadPack: () => ContentPack.fromBundle('playful_demo_pack'),
  builder: (context) => MyHome(),
)
```

Place `PlayfulBootstrap` inside `MaterialApp`. Data goes to `playful_kit.db` in the application support directory.

Without Flutter widgets:

```dart
final kit = await PlayfulLearningKit.openLocal(
  appId: 'my_app',
  databasePath: '/path/kit.db',
  gamification: gamificationConfig,
  catalog: catalog,
);
await kit.profiles.ensure('kid_1', displayName: 'Mai');
```

## 3. Report activity

```dart
final result = await kit.events.report(
  eventId: myPersistedId,      // reuse on retry
  occurredAt: myFixedTime,     // reuse on retry
  eventType: 'exercise_completed',
  profileId: 'kid_1',
  activityId: 'addition_level_2',
  completed: true,
  accuracy: 0.9,
  difficulty: 'medium',
  attempts: 1,
);
```

`result` has `xpAwarded`, `level`, `leveledUp`, `newItems`, `unlockedAchievements`, `completedCollections`. Do not compute rewards in the UI.

## 4. Show progress

| Need | API / widget |
|------|--------------|
| XP and level | `kit.progress.of(profileId)`, `LevelBar` |
| Achievements | `kit.achievements.list(profileId)` |
| Inventory | `kit.inventory.list(profileId)` |
| Collections | `kit.collections.list(profileId)` |
| Gallery page | `GalleryPage` |
| Celebration dialog | wrap content in `RewardListener` |
| Refresh signal | `kit.changes` stream |

Dialogs and pushed routes live below the `Navigator`. Use `PlayfulScope.of(context).rewrap(child)` when you push your own route that contains kit widgets.

## 5. Configure your rules

Rules are JSON (`gamification.json`). See `content/demo_pack/gamification.json`. Every XP value is non-negative and rewards are fixed by rules, never random. Metrics available to achievements: `events.total`, `events.type.<type>`, `events.source.<app>`, `activities.completed`, `activities.distinct`, `event_types.distinct`, `source_apps.distinct`, `days.active`, `xp.total`, `level`, `items.owned`, `collections.completed`.

## 6. Accessibility

`PlayfulPreferences(reduceMotion: true)` removes celebration motion. The system "disable animations" setting is honored too.

## API stability

`PlayfulLearningKit.apiVersion` is 1. Everything exported from `package:playful_kit/playful_kit.dart` and `package:playful_flutter/playful_flutter.dart` is public. Anything under `src/` is not.
