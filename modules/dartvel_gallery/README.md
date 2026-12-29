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
| `position` | Order on the album list, lowest first. |

## Add a photo

Upload the picture in Studio's **Media** screen (or use any https address),
then **Data → GalleryPhoto → New record**:

| Field | What it does |
|---|---|
| `galleryAlbumId` | The album it belongs to. |
| `image` | The picture's address. **Choose from Media** fills it with the uploaded file's (`/_dartvel/media/<key>`). |
| `alt` | What the picture shows, for screen readers and search. With none, the caption names it, else its place ("Photo 3 of Holiday"). |
| `caption` | Shown under the photo. |
| `width`, `height` | The picture's size in pixels, so its space is kept while it loads. |
| `position` | Order in the album, lowest first. |

## Pages

| Address | What it shows |
|---|---|
| `/gallery` | Every published album: cover, name, photo count |
| `/gallery/albums/<slug>` | The album's photos in a grid: one column on a phone, two or three on a tablet, four on a desktop |
| `/gallery/albums/<slug>/<photo id>` | One photo, as large as the screen allows, its caption, "Photo 2 of 9", and Previous and Next |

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
- No resized copies or `srcset`: every screen downloads the picture you
  uploaded, so upload pictures sized for the web (about 2000 px on the long
  side). Width and height are typed in, not read from the file.
- A relative address (`/_dartvel/media/...`) shows on the web; the native apps
  need an absolute one.
- No arrow-key navigation between photos: Previous and Next are links, reached
  with Tab. No full-screen viewer, slideshow or zoom.
