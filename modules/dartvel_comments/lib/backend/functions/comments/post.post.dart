import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_comments/src/rules.dart';
import 'package:dartvel_comments/src/store.dart';
import 'package:dartvel_comments/src/thread.dart';

/// Posts a comment under [thread], or a reply to [parentId]. The rules are
/// the server's: who may comment, how long, and whether it waits for a
/// moderator. [website] is the honeypot a person never fills.
///
/// TODO(#589): once "Spam protection on every form" is merged, every backend
/// function checks the form's signed stamp and the app's captcha when the
/// request carries them; this function adds nothing of its own for those.
@DVBackendFunction()
Future<CommentPosted> _commentsPost(
  DVContext context, {
  required String thread,
  required String name,
  required String text,
  String parentId = '',
  String website = '',
}) async {
  final String userId = context.session?.userId ?? '';
  final CommentCheck check = commentRules().check(
    name: name,
    body: text,
    thread: thread,
    signedIn: userId.isNotEmpty,
    honeypot: website,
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
  // Spam is answered as held, so a bot learns nothing from the reply.
  return CommentPosted(status: status == 'spam' ? 'pending' : status, comment: status == 'approved' ? comment : null);
}
