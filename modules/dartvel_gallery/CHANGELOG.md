## 3.50.14 — 2026-12-30
- The photo page is a full-screen lightbox over the app: left and right arrow keys and a swipe for the previous and next photo, Escape (or Back to) for the album, each a navigation to that photo's own address. Focus stays inside and returns to the photo's tile in the album; a screen reader hears "Photo 2 of 9 in <album>" and nothing behind it.
- Pictures uploaded in Studio are served in resized copies: the server-rendered `<img>` has `srcset` and `sizes`, and the app fetches the width its slot needs. Width and height fill in from the file when the picture is chosen from Media.
- Albums and photos are put in order by dragging their rows in Studio's Data screen (`position` is `@DVModel.sortOrder()`).

- First release: photo albums and photos made in Studio, the album list, an album grid (1 to 4 columns by width) and a page per photo with Previous and Next, server-rendered first with sized `<img>` pictures, in the app theme, and the menu link.
