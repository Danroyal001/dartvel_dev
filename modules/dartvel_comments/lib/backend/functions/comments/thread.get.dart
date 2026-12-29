import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_comments/src/rules.dart';
import 'package:dartvel_comments/src/store.dart';
import 'package:dartvel_comments/src/thread.dart';

/// The comments a reader of [thread] sees, and whether they may comment.
@DVBackendFunction()
Future<CommentThread> _commentsThread(DVContext context, String thread) async {
  if (!commentThreadIsValid(thread)) throw const DVRefusal('Comments are not open here.', status: 404);
  final String viewer = context.session?.userId ?? '';
  final CommentRules rules = commentRules();
  return CommentThread(
    thread: thread,
    comments: await commentsShown(thread, viewerId: viewer),
    signedIn: viewer.isNotEmpty,
    membersOnly: rules.membersOnly,
    maxLength: rules.maxLength,
  );
}
