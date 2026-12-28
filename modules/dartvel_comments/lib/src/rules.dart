/// What a comment must be to be taken, and which comments a reader sees.
/// Pure, so the server, the widget and the tests share it.
library;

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
  /// [honeypot] is the field a person never sees: a bot fills it, and its
  /// comment is stored as spam (for Studio to show) and answered as accepted,
  /// so the bot learns nothing.
  CommentCheck check({
    required String name,
    required String body,
    required String thread,
    required bool signedIn,
    String honeypot = '',
  }) {
    if (!commentThreadIsValid(thread)) return const CommentCheck(refusal: 'Comments are not open here.');
    if (membersOnly && !signedIn) return const CommentCheck(refusal: 'Sign in to comment.');
    final Map<String, String> errors = <String, String>{
      if (name.trim().isEmpty) 'name': 'Enter your name.',
      if (name.trim().length > 80) 'name': 'Keep your name under 80 characters.',
      if (body.trim().isEmpty) 'body': 'Write your comment.',
      if (body.trim().length > maxLength) 'body': 'Keep it under $maxLength characters (this is ${body.trim().length}).',
    };
    if (errors.isNotEmpty) return CommentCheck(errors: errors);
    if (honeypot.trim().isNotEmpty) return const CommentCheck(status: 'spam');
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
