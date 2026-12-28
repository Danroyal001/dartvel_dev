/// Where Studio's Activity log is kept: the table, its shape, and the one
/// thing a server without Studio still has to do to it.
///
/// Split from `studio_activity.dart` for the same reason
/// `dvEraseStudioGrants` is a function in `studio_access.dart`: account
/// deletion runs on every server, and a server built without Studio
/// (`dartvel.studio` false) must not carry Studio's classes to erase what a
/// Studio build wrote before.
library;

import '../database/adapter.dart';
import '../database/records.dart';

/// The table the Activity log is kept in.
const String dvStudioActivityTable = 'dartvel_studio_activity';

/// One row per thing that happened: when, on which tenant, who, what kind,
/// on which screen and object, a sentence, where from, and what changed.
///
/// Append-only. Nothing updates a row except the erasure of an account,
/// which takes the person out of the rows that name them; the retention
/// setting removes old rows whole.
const DVRecordShape dvStudioActivityShape = DVRecordShape(
  collection: dvStudioActivityTable,
  key: 'id',
  fields: <String, DVFieldType>{
    'id': DVFieldType.text,
    'at': DVFieldType.integer,
    'tenant': DVFieldType.text,
    'user_id': DVFieldType.text,
    'user_email': DVFieldType.text,
    'kind': DVFieldType.text,
    'screen': DVFieldType.text,
    'object': DVFieldType.text,
    'summary': DVFieldType.text,
    'source': DVFieldType.text,
    'changes': DVFieldType.text,
  },
  indexes: <DVRecordIndex>[
    DVRecordIndex(<String>['at']),
    DVRecordIndex(<String>['tenant', 'at']),
    DVRecordIndex(<String>['user_id']),
    DVRecordIndex(<String>['kind']),
  ],
);

/// Takes [userId] out of every Activity entry that names them, and answers
/// how many entries did.
///
/// The entries stay -- what happened to the application's pages and data is
/// the application's record, not the person's -- but who did it becomes
/// [pseudonym] and their address is removed, as the erasure does everywhere
/// else it keeps a row.
Future<int> dvEraseStudioActivityOf(
  DVDatabaseAdapter adapter,
  String userId, {
  required String pseudonym,
}) async {
  if (userId.trim().isEmpty) return 0;
  final DVRecordAdapter records = DVRecordAdapter.over(adapter);
  await records.ensure(dvStudioActivityShape);
  return records.update(
    dvStudioActivityTable,
    <String, Object?>{'user_id': pseudonym, 'user_email': null},
    where: DVFilter.equals('user_id', userId.trim()),
  );
}
