/// Comments, read and written on the server. Imports no Flutter.
library;

import 'dart:math';

import 'package:dartvel_core/dartvel.dart';

import '../dartvel_client/models_server.g.dart';
import 'rules.dart';
import 'views.dart';

DVModule? _module() => dvModuleRegistry.maybeGet('comments');

/// The module's settings, as its rules read them.
CommentRules commentRules() {
  final DVModule? module = _module();
  return CommentRules(
    membersOnly: module?.settings.get<bool>('membersOnly') ?? false,
    moderation: module?.settings.get<String>('moderation') ?? 'hold',
    maxLength: module?.settings.get<int>('maxLength') ?? 2000,
  );
}

/// The most comments one thread shows.
const int commentsShownLimit = 1000;

/// What a reader of [thread] is shown: approved comments, and the signed-in
/// [viewerId]'s own held ones. The database filters, orders and limits;
/// [commentsFor] only puts each reply under the comment it answers.
Future<List<CommentView>> commentsShown(String thread, {String viewerId = ''}) async {
  final List<Comment> rows = await Comment.where((row) {
    final DVWhere<Comment> approved = row.status.equals('approved');
    final DVWhere<Comment> visible = viewerId.isEmpty
        ? approved
        : approved | (row.status.equals('pending') & row.userId.equals(viewerId));
    return row.thread.equals(thread) & visible;
  }).orderBy((row) => <DVOrder<Comment>>[row.postedAt.asc]).limit(commentsShownLimit).all();
  return commentsFor(
    <CommentView>[for (final Comment comment in rows) CommentView.fromJson(comment.toJson()).forReader(viewerId)],
    thread: thread,
    viewerId: viewerId,
  );
}

final Random _random = Random.secure();

String _newId() => List<String>.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

/// Stores a comment [status] says, and returns it as a view.
Future<CommentView> commentSave({
  required String thread,
  required String authorName,
  required String body,
  required String status,
  String parentId = '',
  String userId = '',
}) async {
  final Comment saved = await Comment(
    id: _newId(),
    thread: thread,
    authorName: authorName.trim(),
    body: body.trim(),
    postedAt: DateTime.now().toUtc(),
    status: status,
    parentId: parentId,
    userId: userId,
  ).save();
  return CommentView.fromJson(saved.toJson());
}
