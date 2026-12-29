# dartvel_gallery

Photo albums for any Dartvel app. Albums and photos are made in Studio; the
album list, every album and every photo have their own page, server-rendered
first (pictures included, sized so nothing jumps) and taken over by the app in
place, in the app's own theme (light and dark).

```sh
dartvel add gallery
```

That adds the package and mounts the gallery at `/gallery`:

```yaml
dartvel:
  modules:
    gallery:
      package: dartvel_gallery
      mount: /gallery
```

Change `mount` to serve it anywhere else; the module never assumes where it is.

## Make an album

Studio → **Data → GalleryAlbum → New record**:

| Field | What it does |
|---|---|
| `title` | The album's name and page heading. |
| `slug` | Its address: `/gallery/albums/<slug>`. Lowercase words joined by hyphens. |
| `description` | A line or two under the title. |
| `cover` | The picture on the album list. Empty uses the album's first photo. |
| `published` | Off keeps it hidden: its pages answer 404, exactly as an album that does not exist. |
| `position` | Order on the album list, lowest first. Drag the rows in the Data table to set it. |

## Add a photo

Upload the picture in Studio's **Media** screen (or use any https address),
then **Data → GalleryPhoto → New record**:

| Field | What it does |
|---|---|
| `galleryAlbumId` | The album it belongs to. |
| `image` | The picture's address. **Choose from Media** fills it with the uploaded file's (`/_dartvel/media/<key>`). |
| `alt` | What the picture shows, for screen readers and search. With none, the caption names it, else its place ("Photo 3 of Holiday"). |
| `caption` | Shown under the photo. |
| `width`, `height` | The picture's size in pixels, so its space is kept while it loads. **Choose from Media** fills them from the file. |
| `position` | Order in the album, lowest first. Filter the table by `galleryAlbumId` and drag the rows (or focus a row's handle and press the up and down arrow keys) to set it. |

## Pages

| Address | What it shows |
|---|---|
| `/gallery` | Every published album: cover, name, photo count |
| `/gallery/albums/<slug>` | The album's photos in a grid: one column on a phone, two or three on a tablet, four on a desktop |
| `/gallery/albums/<slug>/<photo id>` | One photo, full-screen over the app: as large as the screen allows, its caption, "Photo 2 of 9", Previous and Next, and Back to the album |

The photo page is the lightbox. The left and right arrow keys and a swipe go
to the previous and next photo, Escape goes back to the album, and each is a
navigation to that photo's own address, so Back, Forward and a pasted link
open the photo they name. While it is open, Tab goes round its own controls
and never behind it; when it closes, the album focuses the photo's tile again.
A screen reader hears "Photo 2 of 9 in Holiday" and nothing of the page
behind.

## Resized pictures

A picture uploaded in Studio's Media screen is resized by the server, with
nothing to set up: the server-rendered `<img>` lists copies from 256 pixels up
to the picture's own width in `srcset`, with `sizes` matching the grid (one
column on a phone up to four on a desktop), and the app asks for the width
each picture is drawn at. A phone downloads a small copy, not the original.
An https address is shown as it is, unless its host is in
`dartvel.images.remoteHosts`.

Each page's server-rendered document is written from the same values the app
draws, with the pictures as real `<img>` elements (alt text, width and height,
lazy loading). Album pages carry `ImageGallery` structured data, photo pages
`ImageObject`, and the first picture as their link-preview image. The site's
`/sitemap.xml` lists the album list, every published album and every photo
page, read on each request, so a new album needs no rebuild.

## Settings

Studio → **Modules → Gallery**: the gallery's title (`Gallery`) and a line
about what it shows. Switching the module off takes its pages and menu link
down; its albums stay. Removing it deletes them.

## Not yet

- **An upload does not survive a restart yet.** The server's `DV.FileStorage`
  keeps files in memory unless the application configures a store, so a
  picture uploaded in Studio's Media screen is gone after the server restarts
  (the Media list keeps its name; its address answers 404). Until a disk store
  under the data directory is the framework's default, configure one, or use
  https addresses.
- Resized copies are the source's own format: a JPEG stays a JPEG (a PNG
  becomes WebP for a browser that takes it). No AVIF.
- Width and height fill in from the file only when the picture is chosen
  from Media; a pasted https address needs them typed.
- A relative address (`/_dartvel/media/...`) shows on the web; the native apps
  need an absolute one.
- No slideshow or zoom in the lightbox.
- Reordering works a page of the Data table at a time (50 rows); to move a
  photo further, filter by its album first.
