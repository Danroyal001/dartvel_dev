/// The server-rendered text of a thread's comments, from the same list the
/// widget draws: what a reader without scripts, a crawler and Ctrl+F find.
library;

import 'package:dartvel_core/dartvel.dart' show DVDocumentBlock;

import 'rules.dart';
import 'views.dart';

List<DVDocumentBlock> commentsDocument(List<CommentView> shown) => <DVDocumentBlock>[
      DVDocumentBlock.heading(shown.isEmpty ? 'Comments' : 'Comments (${shown.length})'),
      if (shown.isEmpty) const DVDocumentBlock.paragraph('No comments yet.'),
      for (final CommentView comment in shown) ...<DVDocumentBlock>[
        // The line that starts the comment carries its anchor, so
        // `#comment-<id>` lands on it before Flutter has started too.
        DVDocumentBlock.paragraph('${comment.authorName}${comment.isReply ? ' replied' : ''} · ${commentDateLabel(comment.postedAt)}',
            anchor: comment.anchor),
        for (final String paragraph in comment.paragraphs) DVDocumentBlock.paragraph(paragraph),
      ],
    ];
