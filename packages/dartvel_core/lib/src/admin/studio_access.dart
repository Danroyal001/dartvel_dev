/// Who may open Studio, the admin dashboard, on a deployed application.
///
/// Not everybody who can sign in. An application that lets customers sign
/// up gives every customer a live session, and a dashboard that opened for
/// any session handed each of them the application's models, routes, jobs
/// and data. So opening it is an authorization question, asked through
/// `DV.Auth.authorization` like every other: may this caller
/// [dvStudioAccessAction]?
///
/// Nobody may, by default. The framework's answer is a grant kept in the
/// application's database, written by `dartvel admin grant`, and an
/// application that already knows who its operators are registers its own
/// answer with `registerAction(dvStudioAccessAction, ...)`, which is asked
/// instead.
library;

import '../../dartvel.dart' show DVAuthAuthorization;
import '../auth/session_authentication.dart';
import '../database/adapter.dart';
import '../database/records.dart';
import '../tenancy/tenants.dart';

/// The action a signed-in caller needs to open Studio.
const String dvStudioAccessAction = 'Studio.access';

/// The table Studio grants are kept in, unless a [DVStudioGrants] names
/// another.
const String dvStudioGrantsTable = 'dv_studio_grants';

/// The shape of the grants table: who, on which tenant, since when.
DVRecordShape _grantsShape(String table) => DVRecordShape(
      collection: table,
      fields: const <String, DVFieldType>{
        'user_id': DVFieldType.text,
        'tenant': DVFieldType.text,
        'granted_at': DVFieldType.integer,
      },
    );

/// Removes every Studio grant of [userId], on every tenant, and answers how
/// many there were. For an account being deleted: a grant left under its id
/// keeps the person on the list of the application's operators.
///
/// A function rather than a [DVStudioGrants] method so account deletion,
/// which every server carries, does not keep Studio's class in a binary
/// built without Studio (`dartvel.studio` false). Rows a Studio build wrote
/// before are still removed.
Future<int> dvEraseStudioGrants(
  DVDatabaseAdapter adapter,
  String userId, {
  String table = dvStudioGrantsTable,
}) async {
  if (userId.trim().isEmpty) {
    throw ArgumentError.value(userId, 'userId', 'must not be empty');
  }
  final DVRecordAdapter records = DVRecordAdapter.over(adapter);
  await records.ensure(_grantsShape(table));
  final DVFilter theirs = DVFilter.equals('user_id', userId.trim());
  final int count = await records.count(table, where: theirs);
  if (count > 0) await records.delete(table, where: theirs);
  return count;
}

/// One person allowed into Studio, on one tenant.
typedef DVStudioGrant = ({String userId, String tenant, DateTime grantedAt});

/// The Studio grants, kept in the application's database.
class DVStudioGrants {
  DVStudioGrants(
    this.adapter, {
    this.table = dvStudioGrantsTable,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DVDatabaseAdapter adapter;
  final String table;
  final DateTime Function() _clock;

  Future<void>? _ready;

  /// Records, not SQL, so Studio can be granted on a document database.
  DVRecordAdapter get _records => DVRecordAdapter.over(adapter);

  Future<void> _ensure() => _ready ??= _records.ensure(_grantsShape(table));

  DVFilter _grantOf(String user, String tenant) => DVFilter.all(<DVFilter>[
        DVFilter.equals('user_id', user),
        DVFilter.equals('tenant', tenant),
      ]);

  /// Lets [userId] open Studio on [tenant]. Granting twice is one grant.
  Future<void> grant(
    String userId, {
    String tenant = DVTenants.defaultTenant,
  }) async {
    final String user = _required(userId, 'userId');
    if (await isGranted(user, tenant: tenant)) return;
    await _records.insert(table, <String, Object?>{
      'user_id': user,
      'tenant': tenant,
      'granted_at': _clock().toUtc().millisecondsSinceEpoch,
    });
  }

  /// Takes the grant away. False when there was none.
  Future<bool> revoke(
    String userId, {
    String tenant = DVTenants.defaultTenant,
  }) async {
    final String user = _required(userId, 'userId');
    if (!await isGranted(user, tenant: tenant)) return false;
    await _records.delete(table, where: _grantOf(user, tenant));
    return true;
  }

  /// Takes every grant of [userId] away, on every tenant, and answers how
  /// many there were. For an account being deleted: a grant left under its
  /// id keeps the person on the list of the application's operators.
  Future<int> revokeAll(String userId) =>
      dvEraseStudioGrants(adapter, _required(userId, 'userId'), table: table);

  /// Whether [userId] may open Studio on [tenant].
  Future<bool> isGranted(
    String userId, {
    String tenant = DVTenants.defaultTenant,
  }) async {
    if (userId.isEmpty) return false;
    await _ensure();
    return await _records.count(table, where: _grantOf(userId, tenant)) > 0;
  }

  /// Every grant, oldest first.
  Future<List<DVStudioGrant>> list() async {
    await _ensure();
    final List<Map<String, Object?>> rows = await _records.find(
      table,
      orderBy: const <DVSort>[DVSort('granted_at')],
    );
    return <DVStudioGrant>[
      for (final Map<String, Object?> row in rows)
        (
          userId: '${row['user_id']}',
          tenant: '${row['tenant']}',
          grantedAt: DateTime.fromMillisecondsSinceEpoch(
              (row['granted_at'] as num?)?.toInt() ?? 0,
              isUtc: true),
        ),
    ];
  }

  /// Makes these grants the framework's answer to [dvStudioAccessAction]: a
  /// signed-in session whose user was granted on the session's tenant.
  /// Anything else -- no session, an API key, a person nobody granted -- is
  /// refused.
  void install() {
    const DVAuthAuthorization().registerDeclaredAction(
      dvStudioAccessAction,
      (Object? caller, Object? _) async {
        final DVSessionPrincipal? principal =
            caller is DVSessionPrincipal ? caller : DVSessionPrincipal.current;
        if (principal == null) return false;
        return isGranted(principal.userId, tenant: principal.tenant);
      },
    );
  }

  static String _required(String value, String name) {
    final String trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, name, 'must not be empty');
    }
    return trimmed;
  }
}

/// Removes every Studio grant on [tenant], for whoever it was given to, and
/// answers how many there were. For a tenant being closed
/// (`DV.Tenants.remove`): a grant on a tenant that is gone would let its
/// operators into Studio on a tenant of the same name opened later.
Future<int> dvEraseStudioGrantsOfTenant(
  DVDatabaseAdapter adapter,
  String tenant, {
  String table = dvStudioGrantsTable,
}) async {
  final DVRecordAdapter records = DVRecordAdapter.over(adapter);
  await records.ensure(_grantsShape(table));
  final DVFilter onIt = DVFilter.equals('tenant', tenant);
  final int count = await records.count(table, where: onIt);
  if (count > 0) await records.delete(table, where: onIt);
  return count;
}
