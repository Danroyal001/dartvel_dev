# The web-server binary loads only what a request needs

`dartvel build web-server` writes one file, `build/server`. Nothing is
deployed beside it; at run time it keeps only its data directory
(`dartvel_data`, moved by `DARTVEL_DATA_DIR`) and a cache it manages itself
(`dartvel_data/cache`, moved by `DARTVEL_CACHE_DIR`, safe to delete).

The data directory holds the SQLite database (`data.db`) and the files kept
through `DV.FileStorage` (`files/`), which is where Studio's Media uploads
go. Both survive a restart and a new release, as long as `DARTVEL_DATA_DIR`
is outside the releases folder. An application that sets another store in
its own boot (`DV.FileStorage.configure(S3FileStorageAdapter(...))`, Google
Cloud Storage, Azure) keeps it; the binary only replaces the in-memory
default. Back the data directory up as one folder. `dartvel dev` keeps
its files the same way, in `files/` under `DARTVEL_DATA_DIR` or the
project's `.dartvel` folder (ignored by git), so a development backend
restarted on a change keeps its uploads too (`dvKeepServerFilesIn`).

## Layout

`dart compile exe` output is the runtime, the AOT snapshot on a 64 KiB
boundary, and a trailer naming the snapshot. The build puts a payload
between the runtime and the snapshot (see
`packages/dartvel_core/lib/src/process/binary_payload.dart`):

| Section | What it is | How it is read |
|---|---|---|
| `native` | dartvel_shelf's Rust server library | copied a megabyte at a time into a memfd and `dlopen`ed; no copy stays in the Dart heap |
| `assets` | the indexed asset pack: `web/…` and, with Studio, `admin/…` (protected) | index read at start; each file read by a positioned read when a request asks for it |
| `admin.mount` | Studio's mount | read at start |
| `unit.<n>` | AOT loading unit *n*, 64 KiB-aligned | mapped with `Dart_LoadELF(exe, offset)` the first time code in it runs |

Older binaries wrote every web file into `dartvel_data/.web` and
`dartvel_data/.admin` at start; a new binary deletes those directories.

## Guarded pages

A page behind a `_guard.dart`, a page policy or the account pages' session gate is answered by the
server, not only by the client, and never with the guarded screen's HTML. The build opens every guarded
route in its browser, which has no session, and records where the application's own guard sent it
(`signedOut` per route in `dartvel_routes.json`; a route with a parameter is opened with a stand-in the
server replaces with the request's value). A request with no live session then gets:

- a `302` (no-store) to that place, the client's own answer, when the guard sent the browser elsewhere;
- the screen the build captured there (200, no-store, `X-Robots-Tag: noindex, nofollow`) when the guard
  let the browser stay, such as an account page that shows a sign-in form in place. A signed-in reader is
  never sent that screen;
- otherwise (a guard waiting on a server the build does not run, a build with no browser) a `302` to the
  declared sign-in page (`dvSignInRoute`) carrying `from=<path and query>`;
- and with no sign-in page either, `401` with the bare shell. The build lists the routes that end here.

A request with a live session gets the page it will see, as a real document. The build opens each guarded
route a second time, signed in as a stand-in session: the project's own `GET <api>/auth/session` answer in
`capture/answers.json` (its fixture user), or the framework's (`Sample Person`, `dvStandInSession`). The
page is captured as the app draws it for somebody signed in: its navigation, links, headings, text and
theme, laid out SSR-first like every other page. Every word the stand-in's session and the project's
capture answers say is marked as sample data and is never sent as it is. For each request the server reads
the session and those answers again through the application, as that visitor (their cookies,
authorization and host), and says that visitor's values in their place. When an answer fails, is slow or
has no such field, the value is left out. The answer is `Cache-Control: private, no-store`, so no shared
cache keeps one person's page and no browser stores it; the rendered-page cache never keeps a guarded
route. A public page is never lined up with the session: `captureSession` in the manifest is read only for
a guarded route.

A capture is kept only when the page stayed on its route and every data call it made was answered (the
framework's own calls, such as the session check, `/_dartvel/...` and `.../_dv/...`, do not count). A
guard that still refuses the stand-in (a role, a policy) sends it somewhere else, and a page drawn while
its data went unanswered would say "loading" or "could not be loaded" to a reader whose data is there; the
build names those calls, to answer in `capture/answers.json`. Only words an answer says are swapped per visitor: text a page works out from an answer (a formatted date, a word picked from a status or a flag) is sent as captured, so leave such fields out of a signed-in page's answers and have the page draw nothing while one is missing. Such a route, a guard that keeps signed-out
visitors in place (its captured slot is their sign-in screen), and every guarded route of a static `web`
build (one file serves everybody) get the app shell instead: the signed-in pages as links in a `Pages`
navigation landmark, the route's declared title as its heading and its declared description, in the app's
theme. Neither ever carries text scraped from the source; the manifest writes no `text` for a guarded
route. The public capture never signs in, even when `capture/answers.json` answers the session. On any
route a tooltip never removes a link's `<a href>` (`tooltip_around_link_semantics_test.dart` in
dartvel_flutter).

`dartvel dev --release` behaves the same: it answers every page through the binary's own pipeline
(`dvServePage` in dartvel_shelf), so a page, a redirect, a refusal and the not-found page are the bytes the
binary sends. Only Studio, the published pages, the data API and the site's files are answered by the preview
itself. Every HTML response it sends also gets the page Content-Security-Policy (`dartvel.security.pageCsp`)
through the same step the binary's `serve()` runs (`dvPagePolicy`), with the same per-page script hashes.

## Redirects

`dartvel.redirects` in pubspec.yaml sends an address somewhere else before routing, the sign-in guard or
the not-found page see it:

```yaml
dartvel:
  redirects:
    /downloads: /downloads/          # 301 by default
    /botm:
      to: /book-of-the-month
      status: 302                    # 301, 302, 307 or 308
    /old-blog: https://blog.example.com/
```

The source is matched exactly as requested, trailing slash included, so `/downloads` → `/downloads/` never
answers its own target. A query string is carried over. When the target has one of its own, its parameters are defaults: a parameter the request also names takes the request's value, and the request's others are added, so a tagged short link (`/w/store: /product/store?utm_source=whatsapp`) keeps an ad's own `utm_*` and `fbclid`. An entry that is not a
path, points at itself or names another status is reported by the build and left out. `dartvel dev
--release` answers them the same way.

### Redirects kept in Studio

Studio's **Redirects** screen (`<mount>/redirects`) adds redirects without a rebuild. They are stored in
the application's database (collection `dartvel_redirects`) and layered over `dartvel.redirects`:

- **Which wins.** When a redirect kept in Studio and one in `dartvel.redirects` name the same address,
  the one kept in Studio wins. Studio lists the compiled ones read-only, as "from the project's
  settings", and marks the ones it replaces.
- **One model.** A stored redirect is the same entry as one in `dartvel.redirects` (`to`, `status`),
  laid over the compiled ones in one map and matched by the same rule; nothing about a redirect works
  differently because of where it was declared.
- **Kinds.** Moved for good (301), moved for now (302), the form-keeping 307 and 308, and Gone (410):
  a gone address is answered 410 with the application's not-found page, even where a route used to be.
- **No rebuild, no database read per request.** The server reads the stored redirects once and keeps
  them for 30 seconds (another process's change is answered within that); a save in Studio clears
  them in the process that took it, along with any page kept for that address. Visits are counted in
  memory and written once per redirect every 30 seconds, never once per visit.
- **Checks on save.** An address under Studio's mount, the API (`/api`) or `/_dartvel` is refused; so
  is a redirect whose new address leads back to its old one through stored and compiled redirects
  alike. A chain longer than one hop is saved with a warning naming the shorter target.
- The query string is carried over by the same rule as above. "Where does this address end up?"
  follows an address through every redirect, and the list imports and exports as CSV
  (`from,to,status,note`; `<mount>/api/redirects/export`).
- A build without Studio (`dartvel.admin.enabled: false`) stores and reads none.

## Hosts

`dartvel.hosts` lets one binary answer several hostnames, each showing a part of the application's one
route tree:

```yaml
dartvel:
  seo:
    siteUrl: https://example.com
  hosts:
    example.com:                     # no mount (or mount: /): the primary host
      siteUrl: https://example.com   # optional here; defaults to dartvel.seo.siteUrl
    docs.example.com:
      mount: /docs                   # docs.example.com/x  <->  route /docs/x
      siteUrl: https://docs.example.com
      name: Example Docs             # optional: the site name on this host
      description: Reference for Example.  # optional: see below
    '*.apps.example.com':            # one leftmost-label wildcard
      mount: /apps/{label}           # foo.apps.example.com/x  <->  route /apps/foo/x
      siteUrl: https://{label}.apps.example.com
```

A host can also only redirect: a domain kept for the links people have to it, whose content now lives
elsewhere. It serves no pages, so it has no `mount` or `siteUrl`:

```yaml
    old-example.net:
      redirect: https://example.com/about      # every path, with a 301
      redirects:                               # optional: exact paths sent elsewhere
        /tools: https://tools.example.com/
```

The server answers it before anything else, keeping the query string, and nothing else hosts do (mounts,
canonical URLs, sitemaps) sees it. With only `redirects`, an unnamed path on that host is not redirected.
A redirect target is a full `http(s)` address; a `redirects` target may also be a path.

`keepPath: true` sends every path to the same path on the target, which is then an address with no path
of its own: the `www` name of a site.

```yaml
    www.example.com:
      redirect: https://example.com
      keepPath: true                           # www.example.com/about -> https://example.com/about
```

A path the site itself redirects (`dartvel.redirects`) is answered in the same hop, with that redirect's
status: with `/build: /pricing`, `www.example.com/build?fbclid=...` is one `301` to
`https://example.com/pricing?fbclid=...` rather than one to `example.com/build` and another from there,
which is a round trip less before an ad visitor's page starts loading. Point the proxy's `www` name at the
binary rather than redirecting it in the proxy, or the proxy's own hop comes first.

The build refuses the configuration, naming each problem, when there is not exactly one primary host, a
wildcard is anything but `*.` followed by a hostname, `{label}` appears in an entry that is not a
wildcard (or is not a whole path segment of the mount, once), a mount does not start with `/`, two hosts
share a mount, a hostname is not ASCII (write an internationalised name in its `xn--` form), or a
`siteUrl` is not an `http(s)` origin with no path. A label is a lowercase DNS label: letters, digits and
inner hyphens, at most 63 characters. Without `dartvel.hosts` nothing below happens and every response is
what it was.

How a request is answered:

1. **Which host.** The `Host` header, lowercased, without its port or a trailing dot (`[::1]:8080` is
   `::1`). `X-Forwarded-Host` is used instead only when the connection's peer is a proxy the application
   already trusts through `dartvel.server.trustedProxies` (and `DARTVEL_TRUSTED_PROXIES`), the same list
   the client address and rate limits use; of several comma-separated values the last, the one that proxy
   wrote, is read. A header from anybody else is ignored. An exact hostname wins over a wildcard. A host
   that matches no entry -- a health check, a bare IP, a name you did not declare -- is served as the
   primary host, and canonical URLs never echo the request's `Host`.
2. **Which route.** The path is mapped through the host's mount: on `docs.example.com`, `/` is the route
   `/docs` and `/x` is `/docs/x`. `dartvel.redirects` is answered first, on the path as requested.
3. **Old locations.** Every route belongs to the host whose mount is the longest one containing it
   (`/apps/<label>` and below for a valid label; anything else is the primary's). When the route asked for
   belongs to another host the answer is a `301` to its public URL, query kept: `example.com/docs/x` goes
   to `https://docs.example.com/x` and `example.com/apps/foo` to `https://foo.apps.example.com`. A path
   that is no route is not redirected; it is a `404` where it was asked.
4. **The page** is rendered as before, at its path on its own host: the canonical link and `og:url` are
   its public URL. A host's root is written as its origin with no trailing slash
   (`https://docs.example.com`), as every canonical and sitemap URL Dartvel writes is. A host's `name` is
   the site name there; its `description` is used only where `dartvel.seo.description` would have been,
   for a page that declares no description of its own. A page's own title and description always win.
5. **Links.** The build reads each page once, on the primary host, so the document it captured links a
   primary route by its path. Before a page is sent, every `<a href>` that is the path of a route is
   written for the host asked (`DVHosts.linkFrom`, through `DVHostedRequest.withLinks`): a path without
   the mount when that host owns the route, the route's public URL otherwise. On
   `docs.example.com` a link to `/pricing` is `https://example.com/pricing` and a link to `/docs/x` is
   `/x`; on `example.com` a link to `/docs/x` is `https://docs.example.com/x`, so it is followed without
   the redirect in step 3. A mounted host therefore never serves a relative link to a route outside its
   mount, which would be a `404` there. A path that is no route (a file, a download) is left as written,
   and so is anything that is already a URL.
6. **Kept pages.** The rendered-page cache keys each document by the effective host's origin as well as
   by the request, so two hosts, or one `Host` header reached directly and through a trusted proxy, never
   share a document.
7. **Guarded pages.** A signed-out reader is sent to the sign-in page's public URL
   (`https://example.com/sign-in?from=%2Fdocs%2Fprivate` from `docs.example.com/private`); `from` is the route.
8. **robots.txt and sitemap.xml.** The build writes one sitemap listing every page at its public URL. Each
   host is answered with the entries on its own origin and a robots.txt whose `Sitemap:` line is its own.
   A wildcard host (`*.tools.example.com`) is a family nobody can submit one by one, so its pages are also
   listed by the declared host whose mount contains its mount (`tools.example.com` for `/tools/{label}`, the
   primary when none does), and its robots.txt names that sitemap as well as its own: the sitemaps.org
   cross-submission that lets a sitemap list another host's URLs, and what Google accepts without verifying
   each host in Search Console.
   A host with no route under its mount -- a wildcard label nothing is published for -- answers `404` to
   both. Which host serves what is read from the hosts in the manifest, not from the files.

The site's files (scripts, images, the app's assets) are served on every host at the same paths.

On the client, the generated router installs the same table (`const DVHosts dartvelHosts`, with
`dvUseHosts(dartvelHosts)` in its set-up) and routes by `Uri.base.host`. On a mounted host a location the
browser reports outside the mount is mapped into it, so `foo.apps.example.com/` hydrates and reloads into
the `/apps/foo` page, and the address bar shows a route under the mount without it. `DVNavLink`'s address
is `dvPublicLocation(route)`: the path without the mount on its own host, or an absolute URL on the host
that owns the route, which is followed in the same tab rather than routed -- the same rule, from the same
function, as the links in the served document. `DV.Navigation.navigate` and `push`, and
`context.navigateToPage`, follow it too: a route another host owns is opened at its public URL in this
tab, a real navigation, because this host has no page there to show (`push` then completes with null).
On a mounted host a redirect or a guard that sends the router outside the mount, to a sign-in page on the
primary host for one, leaves for that page the same way and the router stays where it was, so the
address bar never names a page the host does not serve. The client writes the same
canonical URL as the server. On the primary host the router and the address bar are unchanged; only links
and navigation to another host's routes differ. Off the web no host served the app, and the table is not used.

`dartvel dev --release` serves hosts through the binary's own page pipeline (`dvServePage` and
`dvSiteFrontResponse` in dartvel_shelf). It does not install `dartvel.server.trustedProxies`, so it always reads `Host`; set the
`Host` header (or an `/etc/hosts` entry) to try a host locally. `dartvel build web` (static files) cannot
see the host a request was made for: it warns, and serves every page on every host with canonical URLs on
`dartvel.seo.siteUrl`.

Limits: a path on a mounted host that itself begins with the mount (`docs.example.com/docs/x`) is the route
`/docs/docs/x` on the server, while the client, which cannot tell it from an in-app location, leaves it as
`/docs/x`. Code that calls `DV.Navigation` or `GoRouter.go` with a route of another host routes there in the
app on the current host; use `DVNavLink`, or `dvPublicLocation`, to leave for the host that owns it.

## Request timeout and body size

One request may take 60 seconds to arrive and be answered (its headers, its body and
the handler); past that the server answers 408 or 504 and closes the connection.
A route that takes large uploads from slow connections needs longer, and a proxy in
front of the binary has its own limit to match (nginx `client_body_timeout` and
`proxy_read_timeout`):

```yaml
dartvel:
  server:
    requestTimeoutSeconds: 600   # whole seconds, applies to every request
    maxBodyBytes: 1048576        # for a route that declares no limit of its own
```

A value that is not a positive whole number stops the build. Dartvel Cloud sets 600 for
its worker uploads: a 40 MB macOS framework from a Mac build machine took longer than
60 seconds and was answered 408.

## Assets

Each file is kept the smallest way the build finds it
(`packages/dartvel_cli/lib/src/build/server_assets.dart`): brotli 11 from the
native library the binary embeds, skipping formats that are compressed
already (PNG, JPEG, WebP, woff2, archives, media). Identical files are stored
once, which matters because Studio carries the same engine files as the site.
Encodings are cached in `.dart_tool/dartvel/asset_encodings` by content hash,
so a rebuild encodes only what changed.

On dartvel.dev's 43 MB of web files (Studio excluded; `.symbols` are never
carried), measured with the codec in the native library:

| Type | Raw | gzip -9 | brotli 11 | zstd 19 (LDM, 8 MiB window) |
|---|---:|---:|---:|---:|
| wasm | 28.8 MB | 11.8 MB | **9.1 MB** | 9.7 MB |
| js | 4.1 MB | 1.31 MB | **1.04 MB** | 1.12 MB |
| NOTICES | 1.38 MB | 109 KB | **45 KB** | 53 KB |
| json | 1.16 MB | 188 KB | **135 KB** | 154 KB |
| ttf/otf | 375 KB | 173 KB | **150 KB** | 162 KB |
| png | 7.4 MB | 7.1 MB | 7.1 MB | 7.0 MB (kept as is) |
| **total** | 43.4 MB | 20.7 MB | **17.5 MB** | 18.2 MB |

Brotli is smaller for every text type and every browser accepts it
(zstd is not accepted by Safari), so it is the default;
`dartvel.web.server.compression: zstd | gzip | none` picks another. zstd
streams are limited to the 8 MiB window RFC 8878 requires browsers to accept.

A client that accepts the kept encoding is sent those bytes untouched: no
compression per request. One that does not gets the file decoded once; the
result is kept in a memory LRU (small files) or on disk under the build id
(large ones), so a new deploy never serves an old file. Protected (Studio)
files are never kept by either.

## HTTP caching

Declared under `dartvel.web.server.http` in pubspec.yaml and carried in the
manifest:

```yaml
dartvel:
  web:
    server:
      compression: brotli        # zstd | gzip | none
      http:
        maxAge: 0                # seconds for files whose name is not hashed
        sMaxAge: 3600            # CDN seconds
        staleWhileRevalidate: 60
        immutable: [canvaskit/**]
        documents: no-cache
        memoryCacheMB: 16
        diskCache: true
```

Defaults, right with nothing declared:

- a file whose name carries a content hash (`app.3f2a9c1b.js`):
  `public, max-age=31536000, immutable`;
- every other file: `public, no-cache` with an ETag. Flutter's output keeps
  its names across builds, so a browser keeping `main.dart.js` for a fixed
  time would pair it with the next build's parts;
- documents: `no-cache`;
- Studio and anything protected: `private, no-store`, whatever is declared.

Every file has a strong ETag per encoding (`"<hash>-br"`), a weak one when the
server's transport may gzip the body on the way out, `If-None-Match` 304 across
encodings, single byte ranges of the decoded file with `If-Range` and 416, and
`Vary: Accept-Encoding` wherever the answer depends on it (said once: the
transport adds its own only when it compresses).

## Code: loading units

Verified on Dart 3.13.4 (linux-x64):

```
$ gen_snapshot --snapshot_kind=app-aot-elf --elf=main.aot --loading_unit_manifest=units.json main.dill
$ ls
main.aot  main.aot-2.part.so  units.json
$ dartaotruntime main.aot go         # with main.aot-2.part.so beside it
deferred-work-0-0,deferred-work-1-7,deferred-work-2-14
$ dartaotruntime main.aot go         # without it
DeferredLoadException: 'Failed to load main.aot-2.part.so'
$ strings dartaotruntime | grep part.so
%s-%ld.part.so
$ nm -D --defined-only dartaotruntime | grep -E 'Dart_(SetDeferredLoadHandler|LoadELF|DeferredLoadComplete)'
T Dart_DeferredLoadComplete
T Dart_DeferredLoadCompleteError
T Dart_LoadELF
T Dart_LoadELF_Fd
T Dart_LoadELF_Memory
T Dart_SetDeferredLoadHandler
```

So the SDK can split an AOT program into units and the standalone runtime can
load them; what `dart compile exe` does not do is pass
`--loading_unit_manifest`, and the runtime's own handler only looks for
`<program>-N.part.so` files beside the program. No SDK capability is missing:
the build runs the two steps `dart compile exe` runs (`gen_kernel --aot` on
the product platform, then `gen_snapshot`) with the manifest flag, assembles
the executable byte for byte as `dart compile exe` does, and carries each unit
as a 64 KiB-aligned payload section. The native server library installs a
deferred-load handler (`aw_units_load` in `dartvel_shelf/rust/src/units.rs`)
that maps the unit straight from the executable with the runtime's
`Dart_LoadELF(path, offset)` and completes it with `Dart_DeferredLoadComplete`.
It is native, not a Dart callback, because the VM calls it on whichever isolate
asked and a Dart callback aborts when called from another isolate; a second
isolate asking for a unit its group already has is completed through its own
`dart:core` `_completeLoads`, since the VM refuses a unit twice.

Units are built on Linux hosts. On macOS and Windows `dart compile exe` puts
the snapshot in a Mach-O or PE image the ELF loader does not map, so the build
there compiles one unit, as before, and `deferred` imports load at once.

What is split today: `package:image` (the image endpoint's resizer, a third of
the site's compiled code). Studio's server code is not yet a unit of its own:
`package:dartvel_core/dartvel.dart` re-exports it, and a library reachable
through any non-deferred import lands in the root unit. Moving it out of that
barrel is the next step, and waits for the Studio-as-app-routes work to land.

## Disabled modules are not compiled in

The generated backend puts every Studio reference behind

```dart
const bool dartvelStudio = bool.fromEnvironment('dartvel.studio', defaultValue: true);
```

and the release build passes `-Ddartvel.studio=false` when it resolved no
Studio mount, so AOT drops the dashboard, its API, its grants, published pages
and the models' data API. With `dartvel.admin.enabled: false` the generator
emits none of it. Dart's conditional imports (`if (dart.library.io)`) test
platform libraries only, not custom flags, so they are not used for this.
`server_binary_build_test.dart` builds a real binary both ways: the Studio
build carries `DVAdminServer`, `DVStudioApi`, `DVStudioGrants` and Studio's
messages; the other carries none of them nor any Studio file, is smaller, and
answers `/__studio` exactly as a path nobody serves.

## Rendered public page cache

Known public GET routes with compiled content keep their rendered UTF-8 HTML
and headers after the first render, in a process-local LRU cache (256 entries,
32 MiB). The existing shared renderer still produces the document; cache hits
send those same bytes, including the semantic content and Flutter bootstrap.
Path, host and the headers a page can depend on partition entries: theme,
locale, Global Privacy Control, and Accept-Language as the language it asks for
first (`en-NG,en;q=0.9` and `en-US` are one entry, `fr` another). The query
does not: a page the cache may keep runs no data resolver, so its server render
reads no query, and `?fbclid=...`, `?utm_source=...` or a made-up `?x=1` is
served the kept page instead of a render per request. Client code still sees
the whole URL, so analytics attribution is unchanged. The directory server also
keys by shell, manifest and preload content hashes.

Tracking parameters (`dvTrackingQueryParameters`: `fbclid`, `gclid`,
`gbraid`, `wbraid`, `msclkid`, `ttclid`, `twclid`, `li_fat_id`, `igshid`,
`mc_cid`, `mc_eid`, `_ga`, `_gl` and others, plus every `utm_*`) are never
handed to a page data resolver either, and so never split the page-data cache:
an ad's click id is unique per click and is for the page's client code. A
redirect still carries the whole query, click ids included.

Requests with cookies or authorization bypass this cache. Guarded routes
(including Studio), unknown routes, redirects, responses other than 200 and
responses with Set-Cookie are never stored. Runtime data resolvers also bypass:
only the framework's generated model resolver can prove that a route uses no
model data. A public data model's page still follows the configured page-data
cache policy, independently of this document cache.

Use `cache: false` on a `DVRoute` in the route config to opt a page out. The
CLI carries that option into the server manifest; no per-app setup is needed
for ordinary public pages. Rebuild after changing route configuration.

Studio page saves/deletes and content publishes/withdrawals, and successful OTA
apply/rollback, call one internal purge hook. Every new binary process starts
empty. Purging also prevents an older in-flight render from filling the cache.
The cache is local to one process: multi-process deployments must deliver
content changes to each process (or restart them together).

Cached pages send a SHA-256 ETag and `Cache-Control: public, no-cache,
must-revalidate`. A matching If-None-Match gets a bodyless 304; the browser or
CDN reuses its bytes after validation, so a publish does not leave a fresh
external copy serving old content. Cookie, authorization, language and theme
variants are named in Vary. Bypassed pages retain `no-store`.
