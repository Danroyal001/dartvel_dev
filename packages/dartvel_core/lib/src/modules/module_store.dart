import 'dart:convert';

import '../database/adapter.dart';
import '../database/records.dart';
import 'module_state.dart';
import 'modules.dart';

/// The framework collection module state is kept in.
const String dvModuleStateTable = 'dartvel_module_state';

const DVRecordShape _moduleStateShape = DVRecordShape(
  collection: dvModuleStateTable,
  key: 'id',
  fields: <String, DVFieldType>{
    'id': DVFieldType.text,
    'state': DVFieldType.text,
  },
);

/// The framework collection the modules each tenant switched off for itself
/// are kept in: one record per tenant and module.
const String dvModuleTenantStateTable = 'dartvel_module_tenant_state';

const DVRecordShape _tenantSwitchShape = DVRecordShape(
  collection: dvModuleTenantStateTable,
  key: 'id',
  fields: <String, DVFieldType>{
    'id': DVFieldType.text,
    'tenant': DVFieldType.text,
    'module': DVFieldType.text,
  },
);

/// Framework-and-host: module state in the framework database, one record
/// per module, so a module switched off in Studio is still off after the
/// server restarts and no rebuild is needed to change it.
///
/// The generated server boots `DV.Modules` with this store.
class DVDatabaseModuleStateStore
    implements DVModuleStateStore, DVModuleTenantSwitchStore {
  DVDatabaseModuleStateStore([DVDatabaseAdapter? database])
      : _database = database;

  final DVDatabaseAdapter? _database;

  DVRecordAdapter get _records =>
      DVRecordAdapter.over(_database ?? const DVDatabase().adapter);

  @override
  Future<Map<String, DVModuleState>> load() async {
    final DVRecordAdapter records = _records;
    await records.ensure(_moduleStateShape);
    final List<Map<String, Object?>> rows =
        await records.find(dvModuleStateTable);
    final Map<String, DVModuleState> states = <String, DVModuleState>{};
    for (final Map<String, Object?> row in rows) {
      final Object? decoded = jsonDecode('${row['state']}');
      if (decoded is! Map) continue;
      final DVModuleState state =
          DVModuleState.fromJson(Map<String, Object?>.from(decoded));
      states[state.id] = state;
    }
    return states;
  }

  @override
  Future<void> save(DVModuleState state) async {
    final DVRecordAdapter records = _records;
    await records.ensure(_moduleStateShape);
    await records.delete(dvModuleStateTable,
        where: DVFilter.equals('id', state.id));
    await records.insert(dvModuleStateTable, <String, Object?>{
      'id': state.id,
      'state': jsonEncode(state.toJson()),
    });
  }

  @override
  Future<Map<String, Set<String>>> loadTenantSwitches() async {
    final DVRecordAdapter records = _records;
    await records.ensure(_tenantSwitchShape);
    final Map<String, Set<String>> off = <String, Set<String>>{};
    for (final Map<String, Object?> row
        in await records.find(dvModuleTenantStateTable)) {
      (off['${row['tenant']}'] ??= <String>{}).add('${row['module']}');
    }
    return off;
  }

  @override
  Future<void> saveTenantSwitch(String tenant, String moduleId,
      {required bool enabled}) async {
    final DVRecordAdapter records = _records;
    await records.ensure(_tenantSwitchShape);
    final String id = jsonEncode(<String>[tenant, moduleId]);
    await records.delete(dvModuleTenantStateTable,
        where: DVFilter.equals('id', id));
    if (!enabled) {
      await records.insert(dvModuleTenantStateTable, <String, Object?>{
        'id': id,
        'tenant': tenant,
        'module': moduleId,
      });
    }
  }
}

/// Framework-only: deletes every record in the table a module's data model
/// [table] resolves to, in the database that module's data lives in. The
/// generated registration hands this to `DVModule.ownsData` for each of a
/// module's data models, so uninstalling the module empties them.
///
/// The table itself stays, empty: its shape is the build's, and the next
/// install finds it ready rather than missing.
///
/// [column] is any column the table has (its key, by default `id`): the
/// filter "it is null or it is not" picks every record while staying a
/// filter, since the record engines refuse an empty one as a likely mistake.
Future<int> dvPurgeModuleTable(
  String moduleId,
  String table, {
  String column = 'id',
  DVDatabaseAdapter? database,
}) async {
  final DVModuleData data = DVModuleData(moduleId);
  final DVRecordAdapter records =
      DVRecordAdapter.over(database ?? data.database);
  final String collection = data.table(table);
  try {
    return await records.delete(collection,
        where: DVFilter.any(<DVFilter>[
          DVFilter.isNull(column),
          DVFilter.isNotNull(column),
        ]));
  } on Object catch (error) {
    // A table that was never created holds nothing to delete.
    if ('$error'.toLowerCase().contains('no such table')) return 0;
    rethrow;
  }
}
