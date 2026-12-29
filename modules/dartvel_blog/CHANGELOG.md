## 3.50.13 — unreleased

- Studio reviews a post: what it changes, a preview on its own page, a reviewer from the team, Request changes with a note, a date and time picker for Schedule, and Cancel schedule. `BlogPost.save()` in app code is refused like Studio's direct save.
- A post with no publish time is refused in Studio at every step, beside the buttons and under the field. A post that is not there (never published, withdrawn, or a record missing a field it cannot do without) says "There is no post at this address." with a 404, not that the reader's connection failed.
- First release: posts with categories, tags and authors, drafts and scheduled publishing, RSS 2.0 and Atom feeds, a live sitemap, a page per post, category, tag and author (server-rendered first, in the app theme), and the menu link. Posts are written in Studio's Data screen.
