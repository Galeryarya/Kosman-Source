const schema = <String, String>{
  'properties': '''
    CREATE TABLE properties (
      id TEXT PRIMARY KEY, name TEXT NOT NULL, address TEXT NOT NULL, notes TEXT NOT NULL,
      archived INTEGER NOT NULL DEFAULT 0 CHECK (archived IN (0,1)), created TEXT NOT NULL
    )''',
  'rooms': '''
    CREATE TABLE rooms (
      id TEXT PRIMARY KEY, property_id TEXT NOT NULL REFERENCES properties(id),
      name TEXT NOT NULL COLLATE NOCASE, rent INTEGER NOT NULL CHECK(rent > 0),
      notes TEXT NOT NULL, archived INTEGER NOT NULL DEFAULT 0 CHECK (archived IN (0,1)),
      monthly_rate INTEGER, daily_rate INTEGER NOT NULL DEFAULT 0, weekly_rate INTEGER NOT NULL DEFAULT 0,
      created TEXT NOT NULL, UNIQUE(property_id, name)
    )''',
  'tenants': '''
    CREATE TABLE tenants (
      id TEXT PRIMARY KEY, name TEXT NOT NULL, phone TEXT NOT NULL, emergency TEXT NOT NULL,
      notes TEXT NOT NULL, archived INTEGER NOT NULL DEFAULT 0 CHECK (archived IN (0,1)),
      created TEXT NOT NULL
    )''',
  'rentals': '''
    CREATE TABLE rentals (
      id TEXT PRIMARY KEY, tenant_id TEXT NOT NULL REFERENCES tenants(id),
      room_id TEXT NOT NULL REFERENCES rooms(id), start TEXT NOT NULL, end TEXT NOT NULL,
      rate INTEGER NOT NULL CHECK(rate > 0), closed INTEGER NOT NULL DEFAULT 0 CHECK (closed IN (0,1)),
      cadence TEXT NOT NULL DEFAULT 'monthly', checkout_plan TEXT NOT NULL DEFAULT '',
      created TEXT NOT NULL, CHECK(start <= end)
    )''',
  'rental_events': '''
    CREATE TABLE rental_events (
      id TEXT PRIMARY KEY, rental_id TEXT NOT NULL REFERENCES rentals(id),
      next_rental_id TEXT REFERENCES rentals(id), action TEXT NOT NULL, date TEXT NOT NULL,
      detail TEXT NOT NULL, created TEXT NOT NULL
    )''',
  'bills': '''
    CREATE TABLE bills (
      id TEXT PRIMARY KEY, rental_id TEXT NOT NULL REFERENCES rentals(id),
      period TEXT NOT NULL, due TEXT NOT NULL, amount INTEGER NOT NULL CHECK(amount > 0),
      description TEXT NOT NULL, created TEXT NOT NULL, UNIQUE(rental_id, period)
    )''',
  'payments': '''
    CREATE TABLE payments (
      id TEXT PRIMARY KEY, bill_id TEXT NOT NULL REFERENCES bills(id),
      date TEXT NOT NULL, amount INTEGER NOT NULL CHECK(amount != 0), method TEXT NOT NULL,
      notes TEXT NOT NULL, reversal_of TEXT UNIQUE REFERENCES payments(id), created TEXT NOT NULL,
      CHECK ((amount > 0 AND reversal_of IS NULL) OR (amount < 0 AND reversal_of IS NOT NULL))
    )''',
  'cash_entries': '''
    CREATE TABLE cash_entries (
      id TEXT PRIMARY KEY, property_id TEXT NOT NULL REFERENCES properties(id),
      date TEXT NOT NULL, kind TEXT NOT NULL CHECK(kind IN ('income','expense','deposit','refund')),
      amount INTEGER NOT NULL CHECK(amount > 0), description TEXT NOT NULL,
      rental_id TEXT REFERENCES rentals(id), created TEXT NOT NULL
    )''',
  'maintenance': '''
    CREATE TABLE maintenance (
      id TEXT PRIMARY KEY, room_id TEXT NOT NULL REFERENCES rooms(id), title TEXT NOT NULL,
      priority TEXT NOT NULL, status TEXT NOT NULL, estimate INTEGER NOT NULL CHECK(estimate >= 0),
      actual INTEGER NOT NULL CHECK(actual >= 0), paid INTEGER NOT NULL CHECK(paid IN (0,1)),
      notes TEXT NOT NULL, scheduled TEXT NOT NULL DEFAULT '', created TEXT NOT NULL
    )''',
  'maintenance_events': '''
    CREATE TABLE maintenance_events (
      id TEXT PRIMARY KEY, request_id TEXT NOT NULL REFERENCES maintenance(id),
      status TEXT NOT NULL, actual INTEGER NOT NULL, paid INTEGER NOT NULL, notes TEXT NOT NULL,
      created TEXT NOT NULL
    )''',
  'attachments': '''
    CREATE TABLE attachments (
      id TEXT PRIMARY KEY, property_id TEXT REFERENCES properties(id), room_id TEXT REFERENCES rooms(id),
      tenant_id TEXT REFERENCES tenants(id), payment_id TEXT REFERENCES payments(id),
      maintenance_id TEXT REFERENCES maintenance(id), name TEXT NOT NULL, bytes BLOB NOT NULL,
      created TEXT NOT NULL, CHECK (
        (property_id IS NOT NULL) + (room_id IS NOT NULL) + (tenant_id IS NOT NULL) +
        (payment_id IS NOT NULL) + (maintenance_id IS NOT NULL) = 1
      )
    )''',
  'settings':
      'CREATE TABLE settings (id TEXT PRIMARY KEY, value TEXT NOT NULL)',
  'prospects': '''
    CREATE TABLE prospects (
      id TEXT PRIMARY KEY, name TEXT NOT NULL, phone TEXT NOT NULL,
      room_id TEXT REFERENCES rooms(id), desired TEXT NOT NULL DEFAULT '',
      visit TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '',
      status TEXT NOT NULL DEFAULT 'open' CHECK(status IN ('open','lost','converted')),
      rental_id TEXT REFERENCES rentals(id), created TEXT NOT NULL
    )''',
  'import_receipts': '''
    CREATE TABLE import_receipts (id TEXT PRIMARY KEY, signature TEXT NOT NULL, created TEXT NOT NULL)
  ''',
  'audit': '''
    CREATE TABLE audit (id TEXT PRIMARY KEY, message TEXT NOT NULL, created TEXT NOT NULL)
  ''',
};

const indexes = [
  'CREATE INDEX rental_room_dates ON rentals(room_id, start, end)',
  'CREATE INDEX rental_tenant_dates ON rentals(tenant_id, start, end)',
  'CREATE INDEX payment_bill ON payments(bill_id)',
  'CREATE INDEX cash_property_date ON cash_entries(property_id, date)',
];

const v4AddedColumns = <String, Map<String, String>>{
  'rooms': {
    'monthly_rate': 'INTEGER',
    'daily_rate': 'INTEGER NOT NULL DEFAULT 0',
    'weekly_rate': 'INTEGER NOT NULL DEFAULT 0',
  },
  'rentals': {
    'cadence': "TEXT NOT NULL DEFAULT 'monthly'",
    'checkout_plan': "TEXT NOT NULL DEFAULT ''",
  },
  'maintenance': {'scheduled': "TEXT NOT NULL DEFAULT ''"},
};

const v4NewTables = ['prospects', 'import_receipts'];
