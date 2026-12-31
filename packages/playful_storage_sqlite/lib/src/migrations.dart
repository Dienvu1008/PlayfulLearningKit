/// Ordered schema migrations. Index `i` upgrades `user_version` i to i + 1.
/// Never edit a released migration; append a new one.
const List<String> migrations = [
  // 1: initial schema
  '''
CREATE TABLE profiles (
  id TEXT PRIMARY KEY,
  display_name TEXT NOT NULL,
  origin_app TEXT,
  xp INTEGER NOT NULL,
  level INTEGER NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  schema_version INTEGER NOT NULL
);
CREATE TABLE events (
  source_app TEXT NOT NULL,
  event_id TEXT NOT NULL,
  profile_id TEXT NOT NULL,
  event_type TEXT NOT NULL,
  payload_hash TEXT NOT NULL,
  occurred_at TEXT NOT NULL,
  processed_at TEXT NOT NULL,
  result_json TEXT NOT NULL,
  PRIMARY KEY (source_app, event_id)
);
CREATE INDEX events_by_profile ON events(profile_id, processed_at);
CREATE TABLE xp_ledger (
  seq INTEGER PRIMARY KEY AUTOINCREMENT,
  id TEXT NOT NULL UNIQUE,
  profile_id TEXT NOT NULL,
  amount INTEGER NOT NULL CHECK (amount >= 0),
  source TEXT NOT NULL,
  balance_after INTEGER NOT NULL,
  event_id TEXT,
  created_at TEXT NOT NULL
);
CREATE INDEX xp_by_profile ON xp_ledger(profile_id, seq);
CREATE TABLE counters (
  profile_id TEXT NOT NULL,
  key TEXT NOT NULL,
  value INTEGER NOT NULL,
  PRIMARY KEY (profile_id, key)
);
CREATE TABLE activity_progress (
  profile_id TEXT NOT NULL,
  activity_id TEXT NOT NULL,
  attempts INTEGER NOT NULL,
  best_score INTEGER NOT NULL,
  last_score INTEGER NOT NULL,
  first_seen_at TEXT NOT NULL,
  last_seen_at TEXT NOT NULL,
  PRIMARY KEY (profile_id, activity_id)
);
CREATE TABLE achievements (
  profile_id TEXT NOT NULL,
  achievement_id TEXT NOT NULL,
  progress INTEGER NOT NULL,
  threshold INTEGER NOT NULL,
  unlocked_at TEXT,
  PRIMARY KEY (profile_id, achievement_id)
);
CREATE TABLE grants (
  profile_id TEXT NOT NULL,
  key TEXT NOT NULL,
  kind TEXT NOT NULL,
  event_id TEXT,
  created_at TEXT NOT NULL,
  detail_json TEXT NOT NULL,
  PRIMARY KEY (profile_id, key)
);
CREATE TABLE inventory (
  profile_id TEXT NOT NULL,
  item_id TEXT NOT NULL,
  quantity INTEGER NOT NULL CHECK (quantity >= 1),
  acquired_at TEXT NOT NULL,
  origin TEXT NOT NULL,
  event_id TEXT,
  last_used_at TEXT,
  PRIMARY KEY (profile_id, item_id)
);
CREATE TABLE documents (
  profile_id TEXT NOT NULL,
  kind TEXT NOT NULL,
  id TEXT NOT NULL,
  json TEXT NOT NULL,
  PRIMARY KEY (profile_id, kind, id)
);
''',
];
