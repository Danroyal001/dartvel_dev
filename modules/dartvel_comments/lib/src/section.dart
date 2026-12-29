/// The comments under a record: the thread, then the form. Drawn in the
/// application's theme, light or dark, with nothing of its own.
library;

import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme, ColorScheme;

import '../dartvel_client/dartvel_client.dart';
import 'rules.dart';
import 'thread.dart';
import 'views.dart';

/// What the form holds between keystrokes.
class const CommentDraft({
  final String name = '',
  final String text = '',
  final String replyTo = '',
  final String replyToName = '',
  final bool busy = false,
  final Map<String, String> errors = const <String, String>{},
  final String notice = '',
  final int generation = 0,
});

/// The thread as last loaded, with the key it was loaded for.
class const CommentsLoaded({final CommentThread? thread, final Object? error, final String key = '', final int round = 0});


/// Every approved comment on [thread] (a record's key: `blog/posts/rain`),
/// replies under the comment they answer, and a form to add one. Put it
/// under any record's page; DVRecordSections does that by itself while the
/// comments module is on.
@DVFunctionalWidget()
Widget _commentsSection(BuildContext context, {required String thread}) {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  final DVSignal<CommentsLoaded> loaded = context.signal(const CommentsLoaded());
  final DVSignal<CommentDraft> draft = context.signal(const CommentDraft());
  // The comment whose link was just copied, to say so beside it.
  final DVSignal<String> copied = context.signal('');
  // The same spam proof as every Dartvel form (dartvel.forms): a signed stamp
  // of when the form was drawn, the document's honeypot, and the captcha
  // when the project names one. The post function requires it.
  final DVFormSpamGuard spam = context.signal(DVFormSpamGuard(action: 'comment')).value..start(context);

  void load(int round) {
    scheduleMicrotask(() async {
      try {
        final CommentThread value = await commentsThread(
          thread: thread,
          fromJson: (Object? json) => CommentThread.fromJson((json as Map).cast<String, Object?>()),
        );
        loaded.value = CommentsLoaded(thread: value, key: thread, round: round);
      } catch (error) {
        loaded.value = CommentsLoaded(error: error, key: thread, round: round);
      }
    });
  }

  if (loaded.value.key != thread) {
    loaded.value = CommentsLoaded(key: thread);
    load(0);
  }

  Future<void> submit() async {
    final CommentDraft filled = draft.read();
    if (filled.busy) return;
    draft.value = CommentDraft(name: filled.name, text: filled.text, replyTo: filled.replyTo, replyToName: filled.replyToName, busy: true, generation: filled.generation);
    try {
      final CommentPosted posted = await spam.submit(() => commentsPost(
            thread: thread,
            name: filled.name,
            text: filled.text,
            parentId: filled.replyTo,
            fromJson: (Object? json) => CommentPosted.fromJson((json as Map).cast<String, Object?>()),
          ));
      if (!posted.accepted) {
        draft.value = CommentDraft(
          name: filled.name,
          text: filled.text,
          replyTo: filled.replyTo,
          replyToName: filled.replyToName,
          errors: posted.errors,
          notice: posted.refusal ?? '',
          generation: filled.generation,
        );
        return;
      }
      draft.value = CommentDraft(
        name: filled.name,
        generation: filled.generation + 1,
        notice: posted.status == 'approved' ? 'Your comment is posted.' : 'Thank you. Your comment will show once a moderator approves it.',
      );
      load(loaded.read().round + 1);
    } on DVFormRefused catch (refusal) {
      draft.value = CommentDraft(
        name: filled.name,
        text: filled.text,
        replyTo: filled.replyTo,
        replyToName: filled.replyToName,
        notice: refusal.message,
        generation: filled.generation,
      );
    } catch (error) {
      draft.value = CommentDraft(
        name: filled.name,
        text: filled.text,
        replyTo: filled.replyTo,
        replyToName: filled.replyToName,
        notice: 'Your comment could not be sent. Check your connection and try again.',
        generation: filled.generation,
      );
    }
  }

  final CommentThread? current = loaded.value.thread;
  final CommentDraft state = draft.value;
  final List<CommentView> comments = current?.comments ?? const <CommentView>[];
  final int approvedCount = comments.where((CommentView comment) => comment.status == 'approved').length;

  Widget commentTile(CommentView comment) => DVBox.list(<Widget>[
        DVBox.wrap(<Widget>[
          DVText(comment.authorName).modifier(const DVModifier().fontSize(15).fontWeight(.w700).color(scheme.onSurface)),
          DVText(commentDateLabel(comment.postedAt)).modifier(const DVModifier().fontSize(14).color(scheme.onSurfaceVariant)),
          if (comment.status == 'pending')
            const DVText('Waiting for approval').modifier(const DVModifier()
                .fontSize(13)
                .fontWeight(.w600)
                .color(scheme.onTertiaryContainer)
                .backgroundColor(scheme.tertiaryContainer)
                .paddingSymmetric(horizontal: 8, vertical: 2)
                .rounded(999)),
        ], spacing: 12, crossAlign: .center),
        for (final String paragraph in comment.paragraphs)
          DVText(paragraph).modifier(const DVModifier().fontSize(16).lineHeight(1.5).color(scheme.onSurface)),
        if (comment.status == 'approved')
          DVBox.wrap(<Widget>[
            if (current?.open ?? false)
              const DVText('Reply').modifier(const DVModifier()
                  .fontSize(14)
                  .fontWeight(.w600)
                  .color(scheme.primary)
                  .minimumTapTarget(width: 48, height: 44)
                  .semanticButton()
                  .semanticLabel('Reply to ${comment.authorName}')
                  .tooltip('Reply to ${comment.authorName}')
                  .onTap(() {
                    final CommentDraft d = draft.read();
                    draft.value = CommentDraft(name: d.name, text: d.text, replyTo: comment.parentId.isEmpty ? comment.id : comment.parentId, replyToName: comment.authorName, generation: d.generation);
                  })),
            // The comment's own address, to share: the page at its anchor.
            const DVText('Link').modifier(const DVModifier()
                .fontSize(14)
                .fontWeight(.w600)
                .color(scheme.primary)
                .minimumTapTarget(width: 48, height: 44)
                .semanticButton()
                .semanticLabel('Copy the link to ${comment.authorName}\'s comment')
                .tooltip('Copy the link to ${comment.authorName}\'s comment')
                .onTap(() async {
                  await Clipboard.setData(ClipboardData(text: commentLink(Uri.base, comment).toString()));
                  copied.value = comment.id;
                })),
            if (copied.value == comment.id)
              const DVText('Link copied').modifier(const DVModifier()
                  .fontSize(14)
                  .color(scheme.onSurfaceVariant)
                  .semanticLabel('Link copied')),
          ], spacing: 16, crossAlign: .center),
      ], spacing: 4).modifier(const DVModifier().anchor(comment.anchor).paddingOnly(left: comment.isReply ? 24 : 0));

  Widget form() {
    if (current == null) return const SizedBox.shrink();
    if (!current.open) {
      return const DVText('Sign in to comment.').modifier(const DVModifier().fontSize(16).color(scheme.onSurfaceVariant));
    }
    return DVBox.list(<Widget>[
      DVText(state.replyTo.isEmpty ? 'Add a comment' : 'Reply to ${state.replyToName}')
          .modifier(const DVModifier().semanticHeading(3).fontSize(18).fontWeight(.w700).color(scheme.onSurface)),
      if (state.replyTo.isNotEmpty)
        const DVText('Cancel reply').modifier(const DVModifier()
            .fontSize(14)
            .color(scheme.primary)
            .minimumTapTarget(width: 48, height: 44)
            .semanticButton()
            .tooltip('Cancel the reply and comment on the post')
            .onTap(() {
              final CommentDraft d = draft.read();
              draft.value = CommentDraft(name: d.name, text: d.text, generation: d.generation);
            })),
      KeyedSubtree(
        key: ValueKey<String>('name#${state.generation}'),
        child: DVText(state.name).modifier(const DVModifier().input(
          label: 'Your name',
          error: state.errors['name'],
          onChanged: (String typed) {
            final CommentDraft d = draft.read();
            draft.value = CommentDraft(name: typed, text: d.text, replyTo: d.replyTo, replyToName: d.replyToName, errors: d.errors, generation: d.generation);
          },
        )),
      ),
      KeyedSubtree(
        key: ValueKey<String>('text#${state.generation}'),
        child: DVText(state.text).modifier(const DVModifier().input(
          label: 'Comment',
          helper: 'Up to ${current.maxLength} characters. A blank line starts a new paragraph.',
          multiline: true,
          error: state.errors['body'],
          onChanged: (String typed) {
            final CommentDraft d = draft.read();
            draft.value = CommentDraft(name: d.name, text: typed, replyTo: d.replyTo, replyToName: d.replyToName, errors: d.errors, generation: d.generation);
          },
        )),
      ),
      spam.challenge(),
      if (state.notice.isNotEmpty)
        DVText(state.notice).modifier(const DVModifier().fontSize(15).lineHeight(1.4).color(scheme.onSurface).semanticLabel(state.notice)),
      DVBox(DVText(state.busy ? 'Posting…' : (state.replyTo.isEmpty ? 'Post comment' : 'Post reply')).modifier(const DVModifier()
          .fontSize(16)
          .fontWeight(.w700)
          .color(scheme.onPrimary)
          .backgroundColor(scheme.primary)
          .paddingSymmetric(horizontal: 24, vertical: 12)
          .rounded(999)
          .minimumTapTarget(width: 48, height: 48)
          .semanticButton()
          .tooltip(state.replyTo.isEmpty ? 'Post your comment' : 'Post your reply')
          .onTap(submit)), const DVModifier().align(.centerLeft)),
    ], spacing: 16);
  }

  return DVBox.list(<Widget>[
    DVText(approvedCount == 0 ? 'Comments' : 'Comments ($approvedCount)')
        .modifier(const DVModifier().semanticHeading(2).fontSize(24).fontWeight(.w800).color(scheme.onSurface)),
    if (current == null)
      DVText(loaded.value.error == null ? 'Loading comments…' : 'Comments could not be loaded.')
          .modifier(const DVModifier().fontSize(15).color(scheme.onSurfaceVariant)),
    if (current != null && comments.isEmpty)
      const DVText('No comments yet.').modifier(const DVModifier().fontSize(15).color(scheme.onSurfaceVariant)),
    for (final CommentView comment in comments) commentTile(comment),
    form(),
  ], spacing: 20);
}
