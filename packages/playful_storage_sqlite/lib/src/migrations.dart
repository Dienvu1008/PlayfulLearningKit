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
  // 2: foreign keys from every profile-owned table to profiles, with
  // ON DELETE CASCADE. SQLite cannot add constraints in place, so each
  // table is rebuilt. Rows whose profile does not exist are moved to
  // orphan_records (never dropped). Released in Phase 09.
  '''
CREATE TABLE orphan_records (
  seq INTEGER PRIMARY KEY AUTOINCREMENT,
  table_name TEXT NOT NULL,
  profile_id TEXT,
  row_json TEXT NOT NULL,
  moved_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
CREATE TABLE events_v2 (
  source_app TEXT NOT NULL,
  event_id TEXT NOT NULL,
  profile_id TEXT NOT NULL,
  event_type TEXT NOT NULL,
  payload_hash TEXT NOT NULL,
  occurred_at TEXT NOT NULL,
  processed_at TEXT NOT NULL,
  result_json TEXT NOT NULL,
  PRIMARY KEY (source_app, event_id),
  FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE
);
INSERT INTO orphan_records (table_name, profile_id, row_json)
  SELECT 'events', profile_id, json_object('source_app', source_app, 'event_id', event_id, 'profile_id', profile_id, 'event_type', event_type, 'payload_hash', payload_hash, 'occurred_at', occurred_at, 'processed_at', processed_at, 'result_json', result_json)
  FROM events WHERE profile_id NOT IN (SELECT id FROM profiles);
INSERT INTO events_v2 (source_app, event_id, profile_id, event_type, payload_hash, occurred_at, processed_at, result_json)
  SELECT source_app, event_id, profile_id, event_type, payload_hash, occurred_at, processed_at, result_json FROM events
  WHERE profile_id IN (SELECT id FROM profiles);
DROP TABLE events;
ALTER TABLE events_v2 RENAME TO events;
CREATE INDEX events_by_profile ON events(profile_id, processed_at);
CREATE TABLE xp_ledger_v2 (
  seq INTEGER PRIMARY KEY AUTOINCREMENT,
  id TEXT NOT NULL UNIQUE,
  profile_id TEXT NOT NULL,
  amount INTEGER NOT NULL CHECK (amount >= 0),
  source TEXT NOT NULL,
  balance_after INTEGER NOT NULL,
  event_id TEXT,
  created_at TEXT NOT NULL,
  FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE
);
INSERT INTO orphan_records (table_name, profile_id, row_json)
  SELECT 'xp_ledger', profile_id, json_object('seq', seq, 'id', id, 'profile_id', profile_id, 'amount', amount, 'source', source, 'balance_after', balance_after, 'event_id', event_id, 'created_at', created_at)
  FROM xp_ledger WHERE profile_id NOT IN (SELECT id FROM profiles);
INSERT INTO xp_ledger_v2 (seq, id, profile_id, amount, source, balance_after, event_id, created_at)
  SELECT seq, id, profile_id, amount, source, balance_after, event_id, created_at FROM xp_ledger
  WHERE profile_id IN (SELECT id FROM profiles);
DROP TABLE xp_ledger;
ALTER TABLE xp_ledger_v2 RENAME TO xp_ledger;
CREATE INDEX xp_by_profile ON xp_ledger(profile_id, seq);
CREATE TABLE counters_v2 (
  profile_id TEXT NOT NULL,
  key TEXT NOT NULL,
  value INTEGER NOT NULL,
  PRIMARY KEY (profile_id, key),
  FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE
);
INSERT INTO orphan_records (table_name, profile_id, row_json)
  SELECT 'counters', profile_id, json_object('profile_id', profile_id, 'key', key, 'value', value)
  FROM counters WHERE profile_id NOT IN (SELECT id FROM profiles);
INSERT INTO counters_v2 (profile_id, key, value)
  SELECT profile_id, key, value FROM counters
  WHERE profile_id IN (SELECT id FROM profiles);
DROP TABLE counters;
ALTER TABLE counters_v2 RENAME TO counters;
CREATE TABLE activity_progress_v2 (
  profile_id TEXT NOT NULL,
  activity_id TEXT NOT NULL,
  attempts INTEGER NOT NULL,
  best_score INTEGER NOT NULL,
  last_score INTEGER NOT NULL,
  first_seen_at TEXT NOT NULL,
  last_seen_at TEXT NOT NULL,
  PRIMARY KEY (profile_id, activity_id),
  FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE
);
INSERT INTO orphan_records (table_name, profile_id, row_json)
  SELECT 'activity_progress', profile_id, json_object('profile_id', profile_id, 'activity_id', activity_id, 'attempts', attempts, 'best_score', best_score, 'last_score', last_score, 'first_seen_at', first_seen_at, 'last_seen_at', last_seen_at)
  FROM activity_progress WHERE profile_id NOT IN (SELECT id FROM profiles);
INSERT INTO activity_progress_v2 (profile_id, activity_id, attempts, best_score, last_score, first_seen_at, last_seen_at)
  SELECT profile_id, activity_id, attempts, best_score, last_score, first_seen_at, last_seen_at FROM activity_progress
  WHERE profile_id IN (SELECT id FROM profiles);
DROP TABLE activity_progress;
ALTER TABLE activity_progress_v2 RENAME TO activity_progress;
CREATE TABLE achievements_v2 (
  profile_id TEXT NOT NULL,
  achievement_id TEXT NOT NULL,
  progress INTEGER NOT NULL,
  threshold INTEGER NOT NULL,
  unlocked_at TEXT,
  PRIMARY KEY (profile_id, achievement_id),
  FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE
);
INSERT INTO orphan_records (table_name, profile_id, row_json)
  SELECT 'achievements', profile_id, json_object('profile_id', profile_id, 'achievement_id', achievement_id, 'progress', progress, 'threshold', threshold, 'unlocked_at', unlocked_at)
  FROM achievements WHERE profile_id NOT IN (SELECT id FROM profiles);
INSERT INTO achievements_v2 (profile_id, achievement_id, progress, threshold, unlocked_at)
  SELECT profile_id, achievement_id, progress, threshold, unlocked_at FROM achievements
  WHERE profile_id IN (SELECT id FROM profiles);
DROP TABLE achievements;
ALTER TABLE achievements_v2 RENAME TO achievements;
CREATE TABLE grants_v2 (
  profile_id TEXT NOT NULL,
  key TEXT NOT NULL,
  kind TEXT NOT NULL,
  event_id TEXT,
  created_at TEXT NOT NULL,
  detail_json TEXT NOT NULL,
  PRIMARY KEY (profile_id, key),
  FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE
);
INSERT INTO orphan_records (table_name, profile_id, row_json)
  SELECT 'grants', profile_id, json_object('profile_id', profile_id, 'key', key, 'kind', kind, 'event_id', event_id, 'created_at', created_at, 'detail_json', detail_json)
  FROM grants WHERE profile_id NOT IN (SELECT id FROM profiles);
INSERT INTO grants_v2 (profile_id, key, kind, event_id, created_at, detail_json)
  SELECT profile_id, key, kind, event_id, created_at, detail_json FROM grants
  WHERE profile_id IN (SELECT id FROM profiles);
DROP TABLE grants;
ALTER TABLE grants_v2 RENAME TO grants;
CREATE TABLE inventory_v2 (
  profile_id TEXT NOT NULL,
  item_id TEXT NOT NULL,
  quantity INTEGER NOT NULL CHECK (quantity >= 1),
  acquired_at TEXT NOT NULL,
  origin TEXT NOT NULL,
  event_id TEXT,
  last_used_at TEXT,
  PRIMARY KEY (profile_id, item_id),
  FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE
);
INSERT INTO orphan_records (table_name, profile_id, row_json)
  SELECT 'inventory', profile_id, json_object('profile_id', profile_id, 'item_id', item_id, 'quantity', quantity, 'acquired_at', acquired_at, 'origin', origin, 'event_id', event_id, 'last_used_at', last_used_at)
  FROM inventory WHERE profile_id NOT IN (SELECT id FROM profiles);
INSERT INTO inventory_v2 (profile_id, item_id, quantity, acquired_at, origin, event_id, last_used_at)
  SELECT profile_id, item_id, quantity, acquired_at, origin, event_id, last_used_at FROM inventory
  WHERE profile_id IN (SELECT id FROM profiles);
DROP TABLE inventory;
ALTER TABLE inventory_v2 RENAME TO inventory;
CREATE TABLE documents_v2 (
  profile_id TEXT NOT NULL,
  kind TEXT NOT NULL,
  id TEXT NOT NULL,
  json TEXT NOT NULL,
  PRIMARY KEY (profile_id, kind, id),
  FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE
);
INSERT INTO orphan_records (table_name, profile_id, row_json)
  SELECT 'documents', profile_id, json_object('profile_id', profile_id, 'kind', kind, 'id', id, 'json', json)
  FROM documents WHERE profile_id NOT IN (SELECT id FROM profiles);
INSERT INTO documents_v2 (profile_id, kind, id, json)
  SELECT profile_id, kind, id, json FROM documents
  WHERE profile_id IN (SELECT id FROM profiles);
DROP TABLE documents;
ALTER TABLE documents_v2 RENAME TO documents;
''',
];
