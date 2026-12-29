# dartvel_blog

A blog for any Dartvel app. Posts are written in Studio; every post, category,
tag and author has its own page, server-rendered first and taken over by the
app in place, in the app's own theme (light and dark).

```sh
dartvel add blog
```

That adds the package and mounts the blog at `/blog`:

```yaml
dartvel:
  modules:
    blog:
      package: dartvel_blog
      mount: /blog
```

Mount it anywhere else by changing `mount`. The module never assumes where it is.

## Write a post

Open Studio, then **Data → BlogPost → New**. A post goes through the content
workflow: **Save draft**, **Submit for review** to someone on the team you pick
(they are notified), who reads what changed, opens **Preview** (the post's own
page with the draft in it, only for them) and **Approves** it (nobody approves
their own) or **Requests changes** with a note you read on the post. Then
**Publish** now or **Schedule** a date and time from the picker (**Cancel
schedule** takes it back). **Withdraw** takes it down. A preview shows the post
even before it is live: scheduled for later, or with `published` off. Until it is published the post is only a
version in Studio, and a direct save of a BlogPost record is refused. Each step
is kept in the record's version history. A post has:

| Field | What it does |
|---|---|
| `title` | The page's title and heading. |
| `slug` | Its address: `/blog/posts/<slug>`. Lowercase words joined by hyphens; a save without one, or with spaces or capitals, is refused with what to type. |
| `publishAt` | Its date. With `published` on, the post goes live at this moment: now or in the past is live at once, a future time is scheduled. |
| `published` | Off keeps a published version hidden, answering 404 as a post that does not exist; on, it is live from `publishAt`. Drafts and reviews are workflow steps, never live. |
| `summary` | The line under the title in lists, feeds and link previews. Empty uses the first paragraph. |
| `body` | The text. A blank line starts a new paragraph. |
| `cover` | The picture at the top and in link previews. |
| `category` | One category. Each has its own page, `/blog/category/<name>`. |
| `tags` | Comma-separated. Each tag has its own page, `/blog/tag/<name>`. |
| `author` | The author's name. Each author has a page, `/blog/author/<name>`. |

## Pages

| Address | What it shows |
|---|---|
| `/blog` | Every live post, newest first, with paging (`?page=2`), categories and tags |
| `/blog/posts/<slug>` | One post |
| `/blog/category/<name>`, `/blog/tag/<name>`, `/blog/author/<name>` | The posts in it |

Each page's server-rendered document is written from the same listing the app
draws, so a reader without scripts, a crawler, Ctrl+F and a screen reader get
the same words before the app starts. Post pages carry `BlogPosting`
structured data and the cover as their link-preview image.

## Feeds and sitemap

| Address | What it is |
|---|---|
| `/_dartvel/blog/rss.xml` | RSS 2.0, the newest 20 posts |
| `/_dartvel/blog/atom.xml` | Atom (RFC 4287) |

The site's own `/sitemap.xml` lists every live blog page -- the list, each
post with its date, each category, tag and author page -- at the moment it is
asked for, beside the pages the build listed. The blog adds them through its
`lib/backend/page_data/index.dart` (`dartvelSitemapEntries`); nothing needs
submitting separately. Feeds use the address the request was made for, as the
framework decides it (`X-Forwarded-Host` only from a trusted proxy).

Which posts are live, their order and their pages are worked out in the
database: a post is live once **Published** is on and its **Publish at** time has
passed. Category, tag and author pages are at the name as written
(`/blog/category/Product%20news`).

## Settings

Studio → **Modules → Blog**:

| Setting | Default |
|---|---|
| Blog title | `Blog` |
| What the blog is about | empty |
| Posts per page | `10` |

Switching the module off takes its pages, feeds and menu link down; its posts
stay. Removing it deletes them.

## Not yet

- No comments here: add the comments module beside it.
- A cover stored in the app's own file storage shows in the app; link previews
  need a cover at an address (`network`).
- The draft's changes are shown against the published post, not between two
  older versions.
