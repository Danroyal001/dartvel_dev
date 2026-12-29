import 'package:dartvel_core/dartvel.dart';

/// One comment, under the record named by [thread] (`blog/posts/rain`,
/// `Product:42`).
///
/// Only the team reads and writes comments directly, so Studio's Data
/// screen is the moderation queue: `status` is the model's status field, so
/// Studio counts the comments waiting, lists them with one press, and puts
/// Approve and Reject on each as one click. `approved` shows a comment,
/// `rejected` or `spam` keeps it hidden. Readers go
/// through the module's functions, which show approved comments only (and
/// a member their own held ones). A member's comments are theirs: erasing
/// their account erases them.
@DVModel(
  generatePages: false,
  subject: DVSubject.field('userId'),
  retain: DVRetention.indefinite,
)
@pragma('vm:entry-point')
class const _Comment({
  required final String id,
  required final String thread,
  // What Studio calls a comment: who wrote it ("Approve Ada").
  @DVModel.pageTitle() required final String authorName,
  @DVModel.mainContent() required final String body,
  required final DateTime postedAt,
  @DVModel.statusField(
    waiting: 'pending',
    actions: <String, String>{'Approve': 'approved', 'Reject': 'rejected'},
  )
  final String status = 'pending',
  final String parentId = '',
  @DVModel.sensitiveField() final String userId = '',
});
