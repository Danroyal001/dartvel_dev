// The generated models' tables, applied the way a web-server binary applies
// them when it starts: on a first run against a database it has just
// created, and on every later run against the one it left.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Map<String, Object?> _notes({bool withPinned = false}) => <String, Object?>{
      'table': 'notes',
      'columns': <String>['id', 'text', if (withPinned) 'pinned'],
      'createSql': 'CREATE TABLE IF NOT EXISTS notes (id TEXT PRIMARY KEY, '
          'text TEXT${withPinned ? ', pinned TEXT' : ''})',
    };

void main() {
  _tenantKey();
  test('a first run creates the tables and says it did', () async {
    final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.memory();
    addTearDown(db.close);

    final DVGeneratedSchemaReport report = await dvApplyGeneratedSchema(
      db,
      <Map<String, Object?>>[_notes()],
      engine: DVDatabaseEngine.sqlite,
    );

    expect(report.created, <String>['notes']);
    await db.execute("INSERT INTO notes (id, text) VALUES ('1', 'kept')");
    expect(await db.query('SELECT text FROM notes'), <Map<String, Object?>>[
      <String, Object?>{'text': 'kept'},
    ]);
  });

  test('a later run keeps the rows and adds what a model gained', () async {
    final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.memory();
    addTearDown(db.close);
    await dvApplyGeneratedSchema(db, <Map<String, Object?>>[_notes()],
        engine: DVDatabaseEngine.sqlite);
    await db.execute("INSERT INTO notes (id, text) VALUES ('1', 'kept')");

    final DVGeneratedSchemaReport again = await dvApplyGeneratedSchema(
      db,
      <Map<String, Object?>>[_notes(withPinned: true)],
      engine: DVDatabaseEngine.sqlite,
    );

    expect(again.created, isEmpty, reason: 'the table was already there');
    expect(again.added, <String>['notes.pinned']);
    expect(await db.query('SELECT text, pinned FROM notes'),
        <Map<String, Object?>>[
      <String, Object?>{'text': 'kept', 'pinned': null},
    ]);
  });
}

// A table with rows that becomes tenant-scoped kept the single-column primary
// key of its old CREATE, so a second tenant's row with an id the first tenant
// already had (a settings row `hotel`, demo ids) was refused -- or, with
// last-write-wins, landed on the first tenant's row (hotel-dv, H20). A new
// tenant-scoped table has no such key; the migrated one now matches it.
void _tenantKey() {
  Map<String, Object?> scoped() => <String, Object?>{
        'table': 'settings',
        'tenantScoped': true,
        'columns': <String>['dv_tenant', 'id', 'name'],
        'createSql': 'CREATE TABLE IF NOT EXISTS "settings" ('
            '"dv_tenant" VARCHAR(255), "id" TEXT NOT NULL, "name" TEXT)',
        'indexes': <Object?>[
          <String, Object?>{
            'columns': <String>['dv_tenant', 'id'],
            'unique': true,
          },
        ],
      };

  test('a table scoped to tenants with its rows loses its single-column key',
      () async {
    final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.memory();
    addTearDown(db.close);
    await db.execute('CREATE TABLE IF NOT EXISTS "settings" '
        '("id" TEXT PRIMARY KEY, "name" TEXT)');
    await db.execute("INSERT INTO settings (id, name) VALUES ('hotel', 'A')");

    final DVGeneratedSchemaReport report = await dvApplyGeneratedSchema(
      db,
      <Map<String, Object?>>[scoped()],
      engine: DVDatabaseEngine.sqlite,
      tenant: 'default',
    );

    expect(report.rekeyed, <String>['settings']);
    await db.execute(
        "INSERT INTO settings (dv_tenant, id, name) VALUES ('grand', 'hotel', 'B')");
    expect(
        await db.query('SELECT dv_tenant, id, name FROM settings ORDER BY dv_tenant'),
        <Map<String, Object?>>[
          <String, Object?>{'dv_tenant': 'default', 'id': 'hotel', 'name': 'A'},
          <String, Object?>{'dv_tenant': 'grand', 'id': 'hotel', 'name': 'B'},
        ]);
    // One tenant still has one row per id.
    expect(
        () => db.execute(
            "INSERT INTO settings (dv_tenant, id, name) VALUES ('grand', 'hotel', 'C')"),
        throwsA(anything));

    final DVGeneratedSchemaReport again = await dvApplyGeneratedSchema(
        db, <Map<String, Object?>>[scoped()],
        engine: DVDatabaseEngine.sqlite);
    expect(again.rekeyed, isEmpty, reason: 'done once');
  });
}
