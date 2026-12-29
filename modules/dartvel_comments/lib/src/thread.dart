/// What the comment functions send back.
library;

import 'views.dart';

/// A thread as a reader sees it.
class const CommentThread({
  required final String thread,
  final List<CommentView> comments = const <CommentView>[],
  final bool signedIn = false,
  final bool membersOnly = false,
  final int maxLength = 2000,
}) {
  factory CommentThread.fromJson(Map<String, Object?> json) => CommentThread(
        thread: '${json['thread'] ?? ''}',
        comments: <CommentView>[
          for (final Object? c in (json['comments'] as List<Object?>? ?? const <Object?>[]))
            if (c is Map) CommentView.fromJson(c.cast<String, Object?>()),
        ],
        signedIn: json['signedIn'] == true,
        membersOnly: json['membersOnly'] == true,
        maxLength: (json['maxLength'] as num?)?.toInt() ?? 2000,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'thread': thread,
        'comments': <Object?>[for (final CommentView c in comments) c.toJson()],
        'signedIn': signedIn,
        'membersOnly': membersOnly,
        'maxLength': maxLength,
      };

  /// Whether this reader may post: anybody, or a member when members only.
  bool get open => !membersOnly || signedIn;
}

/// The answer to a posted comment: its status (`approved` or `pending`),
/// the comment when it is shown at once, the errors by field, or why it was
/// refused.
class const CommentPosted({
  final String status = '',
  final CommentView? comment,
  final Map<String, String> errors = const <String, String>{},
  final String? refusal,
}) {
  factory CommentPosted.fromJson(Map<String, Object?> json) => CommentPosted(
        status: '${json['status'] ?? ''}',
        comment: json['comment'] is Map ? CommentView.fromJson((json['comment'] as Map).cast<String, Object?>()) : null,
        errors: <String, String>{
          for (final MapEntry<Object?, Object?> e in ((json['errors'] as Map?) ?? const <Object?, Object?>{}).entries) '${e.key}': '${e.value}',
        },
        refusal: json['refusal'] as String?,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'status': status,
        if (comment != null) 'comment': comment!.toJson(),
        'errors': errors,
        if (refusal != null) 'refusal': refusal,
      };

  bool get accepted => refusal == null && errors.isEmpty && status.isNotEmpty;
}
