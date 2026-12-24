/// 数据库结构定义（v3）。周期期次单独记录，删除或编辑流水均不影响自动记账防重进度。
const schemaStatements = <String>[
  '''CREATE TABLE categories (
    id TEXT PRIMARY KEY NOT NULL,
    type TEXT NOT NULL CHECK(type IN ('expense', 'income')),
    name TEXT NOT NULL,
    icon_kind TEXT NOT NULL CHECK(icon_kind IN ('builtin', 'emoji')),
    icon_key TEXT NOT NULL,
    color INTEGER NOT NULL,
    sort_order INTEGER NOT NULL,
    hidden INTEGER NOT NULL DEFAULT 0 CHECK(hidden IN (0, 1))
  )''',
  '''CREATE TABLE recurrence_rules (
    id TEXT PRIMARY KEY NOT NULL,
    type TEXT NOT NULL CHECK(type IN ('expense', 'income')),
    amount_cents INTEGER NOT NULL CHECK(amount_cents > 0),
    category_id TEXT NOT NULL REFERENCES categories(id),
    note TEXT NOT NULL DEFAULT '',
    anchor_local TEXT NOT NULL,
    anchor_offset_minutes INTEGER NOT NULL,
    unit TEXT NOT NULL CHECK(unit IN ('day', 'week', 'month', 'year')),
    interval_count INTEGER NOT NULL CHECK(interval_count > 0),
    month_day_mode TEXT NOT NULL DEFAULT 'exact' CHECK(month_day_mode IN ('exact', 'first', 'last')),
    day_of_month INTEGER CHECK(day_of_month IS NULL OR (day_of_month >= 1 AND day_of_month <= 31)),
    month_of_year INTEGER CHECK(month_of_year IS NULL OR (month_of_year >= 1 AND month_of_year <= 12)),
    end_date TEXT,
    state TEXT NOT NULL CHECK(state IN ('active', 'paused', 'ended', 'deleted')),
    anchor_index INTEGER NOT NULL DEFAULT 0 CHECK(anchor_index >= 0),
    next_index INTEGER NOT NULL DEFAULT 0 CHECK(next_index >= 0),
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  )''',
  '''CREATE TABLE transactions (
    id TEXT PRIMARY KEY NOT NULL,
    type TEXT NOT NULL CHECK(type IN ('expense', 'income')),
    amount_cents INTEGER NOT NULL CHECK(amount_cents > 0),
    category_id TEXT NOT NULL REFERENCES categories(id),
    note TEXT NOT NULL DEFAULT '',
    occurred_local TEXT NOT NULL,
    offset_minutes INTEGER NOT NULL,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    edited_local TEXT,
    rule_id TEXT,
    occurrence_index INTEGER,
    recurrence_snapshot TEXT,
    CHECK((rule_id IS NULL AND occurrence_index IS NULL) OR
          (rule_id IS NOT NULL AND occurrence_index IS NOT NULL))
  )''',
  '''CREATE TABLE processed_occurrences (
    rule_id TEXT NOT NULL REFERENCES recurrence_rules(id),
    occurrence_index INTEGER NOT NULL CHECK(occurrence_index >= 0),
    PRIMARY KEY(rule_id, occurrence_index)
  )''',
  'CREATE INDEX transactions_date ON transactions(occurred_local)',
  'CREATE INDEX transactions_category_date ON transactions(category_id, occurred_local)',
  '''CREATE TABLE settings (
    key TEXT PRIMARY KEY NOT NULL,
    value TEXT NOT NULL
  )''',
];
