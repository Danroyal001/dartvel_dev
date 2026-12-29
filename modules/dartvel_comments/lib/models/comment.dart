import 'package:dartvel_core/dartvel.dart';

/// One comment, under the record named by [thread] (`blog/posts/rain`,
/// `Product:42`).
///
/// Only the team reads and writes comments directly, so Studio's Data
/// screen is the moderation queue: filter by `status`, and set a comment to
/// `approved` to show it, `rejected` or `spam` to keep it hidden. Readers go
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
  required final String authorName,
  @DVModel.mainContent() required final String body,
  required final DateTime postedAt,
  final String status = 'pending',
  final String parentId = '',
  @DVModel.sensitiveField() final String userId = '',
});
