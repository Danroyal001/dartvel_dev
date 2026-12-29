/// A comment as the widget, the server-rendered document and the backend
/// functions read it. The client's and the server's generated `Comment` are
/// two classes, so both are read into this through `toJson`.
library;

class const CommentView({
  required final String id,
  required final String thread,
  required final String authorName,
  required final String body,
  required final DateTime postedAt,
  final String userId = '',
  final String status = 'pending',
  final String parentId = '',
}) {
  factory CommentView.fromJson(Map<String, Object?> json) {
    final Object? at = json['postedAt'];
    return CommentView(
      id: '${json['id'] ?? ''}',
      thread: '${json['thread'] ?? ''}',
      authorName: '${json['authorName'] ?? ''}',
      body: '${json['body'] ?? ''}',
      postedAt: at is DateTime ? at : (DateTime.tryParse('${at ?? ''}') ?? DateTime.utc(1970)),
      userId: '${json['userId'] ?? ''}',
      status: '${json['status'] ?? 'pending'}',
      parentId: '${json['parentId'] ?? ''}',
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'thread': thread,
        'authorName': authorName,
        'body': body,
        'postedAt': postedAt.toUtc().toIso8601String(),
        'userId': userId,
        'status': status,
        'parentId': parentId,
      };

  /// The id of the comment's place on the page, for a link straight to it.
  String get anchor => 'comment-$id';

  bool get isReply => parentId.isNotEmpty;


  CommentView under(String parent) => CommentView(
        id: id,
        thread: thread,
        authorName: authorName,
        body: body,
        postedAt: postedAt,
        userId: userId,
        status: status,
        parentId: parent,
      );

  /// The comment as [viewerId] may see it: who wrote it is the reader's own
  /// business only, so every other comment goes out with no account id.
  CommentView forReader(String viewerId) => viewerId.isNotEmpty && viewerId == userId
      ? this
      : CommentView(
          id: id,
          thread: thread,
          authorName: authorName,
          body: body,
          postedAt: postedAt,
          status: status,
          parentId: parentId,
        );

  /// The body's paragraphs: blank lines separate them.
  List<String> get paragraphs => body
      .split(RegExp(r'\n\s*\n'))
      .map((String part) => part.trim())
      .where((String part) => part.isNotEmpty)
      .toList();
}

/// The address of [comment] on [page]: the page with the comment's anchor
/// after `#`, which opens the page scrolled to it. Shareable.
Uri commentLink(Uri page, CommentView comment) => page.replace(fragment: comment.anchor);
