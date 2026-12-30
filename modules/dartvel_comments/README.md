# dartvel_comments

Comments under any record of a Dartvel app: a blog post, a product, a
photo. Replies, members-only commenting, and a moderation queue in Studio.

```sh
dartvel add comments
```

## Where comments show

- **Under every blog post**, by themselves, when the blog module is mounted
  too. A page about one record lists the modules' sections with
  `DVRecordSections(record: '<key>')`; the comments module adds its section
  there, and the blog adds it under each post. Neither module depends on the
  other.
- **Anywhere else**, with the widget:

  ```dart
  import 'package:dartvel_comments/widgets.dart';

  CommentsSection(thread: 'Product:${product.id}')
  ```

  `thread` is any key for the record: letters, digits and `: / _ . -`.

The server-rendered page carries the approved comments as text (for a reader
without scripts, a crawler, Ctrl+F) on any page that asks
`dvRecordDocumentBlocks('<key>')` in its page data; the blog's post pages do.

## Moderation

Every comment is a `Comment` record. Readers only ever see approved ones (and
a signed-in member their own, marked "Waiting for approval"); only the team
reads the rest. Studio → **Data → Comment** is the queue. `status` is the
model's `@DVModel.statusField`, so Studio counts the comments waiting beside
Comment, **Waiting** lists only them, and **Approve** and **Reject** are one
click on each row (or on every ticked one). `approved` shows a comment;
`rejected` or `spam` keeps it hidden.

## Links to a comment

Every comment has its own address: the page it is on, ending in
`#comment-<id>`. Opening it scrolls to the comment and marks it, in the
server-rendered page (the comment's first line carries the id) and once the
app has taken over. An approved comment's **Link** action copies the address.

## Settings

Studio → **Modules → Comments**:

| Setting | Default | What it does |
|---|---|---|
| Only signed-in members may comment | off | Guests see "Sign in to comment." and the server refuses theirs |
| Which comments wait for approval | `hold` | `hold`: all; `members`: guests' only; `none`: nothing waits |
| Longest comment in characters | 2000 | Longer ones are refused with the reason, next to the field (Dartvel's validator, `DVRule.max`) |

## Spam

The module adds no spam check of its own; it uses Dartvel's form protection
(`dartvel.forms`). The comment form carries the same proof as every Dartvel
form: a signed stamp of when it was drawn, the server-rendered document's
honeypot, and the app's Turnstile, hCaptcha or reCAPTCHA when one is
configured. The post function requires that proof
(`formProof: DVFormCheck.required`), so a script cannot post a comment
directly. Moderation still holds every comment by default.

## Not yet

- No per-person rate limit beyond the form protection.
- No email to the team when a comment waits; watch Studio's Data screen.
- Replies are one level deep: a reply to a reply is shown under the first
  comment.
- The queue is the Data screen's records table, with the count, the
  Waiting filter and the one-click actions; there is no screen of its own
  showing each comment with the post it is on.
