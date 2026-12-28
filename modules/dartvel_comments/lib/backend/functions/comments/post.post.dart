import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_comments/src/rules.dart';
import 'package:dartvel_comments/src/store.dart';
import 'package:dartvel_comments/src/thread.dart';

/// Posts a comment under [thread], or a reply to [parentId]. The rules are
/// the server's: who may comment, how long, and whether it waits for a
/// moderator.
///
/// TODO(#589): spam is the framework's, not this module's: once "Spam
/// protection on every form" (https://github.com/Danroyal001/dartvel_dev/pull/589)
/// is merged, every backend function checks the form's signed proof
/// (DVFormStamps) and the app's captcha, and this module adds no honeypot
/// or timing of its own.
@DVBackendFunction()
Future<CommentPosted> _commentsPost(
  DVContext context, {
  required String thread,
  required String name,
  required String text,
  String parentId = '',
}) async {
  final String userId = context.session?.userId ?? '';
  final CommentCheck check = await commentRules().check(
    name: name,
    body: text,
    thread: thread,
    signedIn: userId.isNotEmpty,
  );
  if (check.refusal != null) return CommentPosted(refusal: check.refusal!);
  if (check.errors.isNotEmpty) return CommentPosted(errors: check.errors);
  final String status = check.status!;
  final comment = await commentSave(
    thread: thread,
    authorName: name,
    body: text,
    status: status,
    parentId: parentId,
    userId: userId,
  );
  return CommentPosted(status: status, comment: status == 'approved' ? comment : null);
}
