## 3.50.13 — unreleased

- Reply and Link sit in the middle of their tap targets, not in the top-left corner (a framework fix to `minimumTapTarget`).
- Studio: `status` is a `@DVModel.statusField`, so held comments are counted, filtered and approved or rejected with one click.
- Each comment has its own link (`#comment-<id>`), with a Link action that copies it.
- First release: comments under any record (`CommentsSection(thread:)`, and under every blog post by itself), one level of replies, members-only commenting, hold-all / guests-only / no moderation, a length limit, approved comments in the server-rendered page, and Studio's Data screen as the moderation queue.
