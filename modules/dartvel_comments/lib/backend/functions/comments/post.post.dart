import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_comments/src/rules.dart';
import 'package:dartvel_comments/src/store.dart';
import 'package:dartvel_comments/src/thread.dart';

/// Posts a comment under [thread], or a reply to [parentId]. The rules are
/// the server's: who may comment, how long, and whether it waits for a
/// moderator.
///
/// Spam is the framework's: the call must carry the comment form's proof
/// (its signed stamp, the honeypot and the captcha where the project names
/// one, see `dartvel.forms`), so a script cannot post here directly.
@DVBackendFunction(formProof: DVFormCheck.required)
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
