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

Open Studio, then **Data → BlogPost → New**. A post has:

| Field | What it does |
|---|---|
| `title` | The page's title and heading. |
| `slug` | Its address: `/blog/posts/<slug>`. Lowercase words joined by hyphens. |
| `publishAt` | Its date. With `published` on, the post goes live at this moment: now or in the past is live at once, a future time is scheduled. |
| `published` | Off is a draft. A draft or a scheduled post answers 404, exactly as a post that does not exist. |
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
| `/_dartvel/blog/sitemap.xml` | Every live blog page, written on request |

The site's own `sitemap.xml` is made when the app is built, so it cannot list a
post written since. Submit `/_dartvel/blog/sitemap.xml` to search engines
beside it, or add it to `robots.txt`.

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
- The site's `sitemap.xml` and `robots.txt` do not name the blog's sitemap by
  themselves yet.
