/// What a comment must be to be taken, and which comments a reader sees.
/// Pure, so the server, the widget and the tests share it.
library;

import 'package:dartvel_core/dartvel.dart' show DVRule, DVValidationResult, dvValidate;

import 'views.dart';

/// Whether [thread] names a record: what a page passes as `DVComments(thread:)`,
/// such as `blog/posts/rain` or `Product:42`.
bool commentThreadIsValid(String thread) => RegExp(r'^[A-Za-z0-9:/_.\-]{1,200}$').hasMatch(thread);

/// What the server decided about a comment.
class const CommentCheck({
  final Map<String, String> errors = const <String, String>{},
  final String? refusal,
  final String? status,
});

/// The module's settings, as the rules read them.
class const CommentRules({
  final bool membersOnly = false,
  final String moderation = 'hold',
  final int maxLength = 2000,
}) {
  /// The fields' rules, checked by the framework's validator.
  Map<String, List<DVRule>> get fields => <String, List<DVRule>>{
        'name': const <DVRule>[DVRule.required, DVRule.string, DVRule.max(80)],
        'body': <DVRule>[DVRule.required, DVRule.string, DVRule.max(maxLength)],
      };

  /// Whether a comment is taken, with what status, or why not. Spam is
  /// the framework's job: see the TODO on the post function.
  Future<CommentCheck> check({
    required String name,
    required String body,
    required String thread,
    required bool signedIn,
  }) async {
    if (!commentThreadIsValid(thread)) return const CommentCheck(refusal: 'Comments are not open here.');
    if (membersOnly && !signedIn) return const CommentCheck(refusal: 'Sign in to comment.');
    final DVValidationResult result = await dvValidate(
      <String, Object?>{'name': name.trim(), 'body': body.trim()},
      fields,
      attributes: const <String, String>{'name': 'Your name', 'body': 'Comment'},
    );
    if (result.fails) {
      return CommentCheck(errors: <String, String>{
        for (final String field in fields.keys)
          if (result.errors.first(field) case final String message) field: message,
      });
    }
    final bool approved = switch (moderation) {
      'none' => true,
      'members' => signedIn,
      _ => false,
    };
    return CommentCheck(status: approved ? 'approved' : 'pending');
  }
}

/// The comments [thread] shows: approved ones, oldest first, each reply
/// right under the comment it answers (one level: a reply to a reply is
/// shown under the first comment). [viewerId] also sees their own held ones,
/// last, still marked pending.
List<CommentView> commentsFor(Iterable<CommentView> all, {required String thread, String viewerId = ''}) {
  final List<CommentView> approved = all
      .where((CommentView c) => c.thread == thread && c.status == 'approved')
      .toList()
    ..sort((CommentView a, CommentView b) => a.postedAt.compareTo(b.postedAt));
  final Map<String, CommentView> byId = <String, CommentView>{for (final CommentView c in approved) c.id: c};

  String rootOf(CommentView comment) {
    String parent = comment.parentId;
    final Set<String> seen = <String>{comment.id};
    while (parent.isNotEmpty && byId.containsKey(parent) && seen.add(parent)) {
      final CommentView above = byId[parent]!;
      if (above.parentId.isEmpty || !byId.containsKey(above.parentId)) return parent;
      parent = above.parentId;
    }
    return '';
  }

  final List<CommentView> roots = <CommentView>[];
  final Map<String, List<CommentView>> replies = <String, List<CommentView>>{};
  for (final CommentView comment in approved) {
    final String root = comment.parentId.isEmpty ? '' : rootOf(comment);
    if (root.isEmpty) {
      roots.add(comment.isReply ? comment.under('') : comment);
    } else {
      (replies[root] ??= <CommentView>[]).add(comment.under(root));
    }
  }
  return <CommentView>[
    for (final CommentView root in roots) ...<CommentView>[root, ...?replies[root.id]],
    if (viewerId.isNotEmpty)
      ...all.where((CommentView c) => c.thread == thread && c.status == 'pending' && c.userId == viewerId),
  ];
}

const List<String> _months = <String>[
  'January', 'February', 'March', 'April', 'May', 'June', 'July',
  'August', 'September', 'October', 'November', 'December',
];

/// `28 December 2026`.
String commentDateLabel(DateTime date) => '${date.day} ${_months[date.month - 1]} ${date.year}';
