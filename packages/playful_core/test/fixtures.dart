import 'package:playful_core/playful_core.dart';

/// Sample configuration used across tests.
Map<String, Object?> sampleConfigJson() => {
  'schema_version': 1,
  'levels': {
    'type': 'thresholds',
    'thresholds': [0, 50, 150, 300],
  },
  'xp_rules': [
    {'id': 'participation', 'xp': 10},
    {
      'id': 'completion',
      'event_types': ['exercise_completed', 'lesson_completed'],
      'conditions': [
        {'attr': 'completed', 'op': 'eq', 'value': true},
      ],
      'xp': 5,
      'score_factor': 0.2,
    },
    {
      'id': 'improvement',
      'conditions': [
        {'attr': 'improved', 'op': 'eq', 'value': true},
      ],
      'xp': 5,
    },
  ],
  'reward_rules': [
    {
      'id': 'first_completion',
      'event_types': ['exercise_completed'],
      'conditions': [
        {'attr': 'completed', 'op': 'eq', 'value': true},
      ],
      'grants': [
        {'type': 'item', 'item': 'sticker_star'},
      ],
    },
    {
      'id': 'great_work',
      'once': false,
      'conditions': [
        {'attr': 'accuracy', 'op': 'gte', 'value': 0.9},
      ],
      'grants': [
        {'type': 'xp', 'amount': 3},
      ],
    },
  ],
  'achievements': [
    {
      'id': 'first_steps',
      'title': 'First steps',
      'category': 'milestone',
      'metric': 'activities.completed',
      'threshold': 1,
      'rewards': [
        {'type': 'item', 'item': 'sticker_rocket'},
        {'type': 'xp', 'amount': 20},
      ],
    },
    {
      'id': 'explorer',
      'title': 'Explorer',
      'category': 'exploration',
      'metric': 'event_types.distinct',
      'threshold': 2,
    },
    {
      'id': 'sticker_fan',
      'title': 'Sticker fan',
      'category': 'collection',
      'metric': 'items.owned',
      'threshold': 2,
    },
  ],
};

/// Sample catalog.
Map<String, Object?> sampleCatalogJson() => {
  'schema_version': 1,
  'pack_id': 'test_pack',
  'version': '1.0.0',
  'assets': [
    for (final id in ['star', 'rocket', 'moon'])
      {'id': 'a_$id', 'path': 'stickers/$id.svg', 'format': 'svg'},
  ],
  'items': [
    for (final id in ['star', 'rocket', 'moon'])
      {
        'id': 'sticker_$id',
        'name': id,
        'category': 'sticker',
        'thumbnail': 'a_$id',
        'assets': ['a_$id'],
      },
  ],
  'collections': [
    {
      'id': 'space',
      'name': 'Space',
      'items': ['sticker_star', 'sticker_rocket'],
      'rewards': [
        {'type': 'item', 'item': 'sticker_moon'},
        {'type': 'xp', 'amount': 25},
      ],
    },
  ],
};

PlayfulEvent event(
  String id, {
  String type = 'exercise_completed',
  String app = 'app_a',
  String profile = 'p1',
  String activity = 'act1',
  DateTime? at,
  Map<String, Object?>? attributes,
}) => PlayfulEvent(
  eventId: id,
  eventType: type,
  sourceApp: app,
  profileId: profile,
  activityId: activity,
  occurredAt: at ?? DateTime.utc(2026, 1, 1, 12),
  attributes:
      attributes ??
      {'completed': true, 'accuracy': 0.8, 'difficulty': 'medium'},
);

final fixedNow = DateTime.utc(2026, 6, 1);

Future<(EventProcessor, InMemoryRepository)> makeProcessor({
  PlayfulRepository? repo,
}) async {
  final r = (repo ?? InMemoryRepository()) as InMemoryRepository;
  final p = EventProcessor(
    repository: r,
    config: GamificationConfig.fromJson(sampleConfigJson()),
    catalog: ContentCatalog.fromJson(sampleCatalogJson()),
    clock: () => fixedNow,
  );
  await r.saveProfile(
    Profile(
      id: 'p1',
      displayName: 'Mai',
      createdAt: fixedNow,
      updatedAt: fixedNow,
    ),
  );
  return (p, r);
}
