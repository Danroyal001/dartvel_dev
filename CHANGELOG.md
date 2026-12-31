## Unreleased
- **Fix: a page the build reads short under load is read again before the accessibility gate fails the build.** On a loaded server sigmadev.digital's build read 282 routes and one, `/sigmaone/logistics`, came back as its header and footer with no h1, while its sibling pages were whole; the gate failed the 75-minute build on it. A read that drew nothing, or no level 1 heading anywhere (`dvCaptureLooksIncomplete`; an h1 there with no text is data, not a short read), is now read again up to twice (`dvCaptureWithRetries`), each time in a fresh window that boots the app, waiting two then three times as long for the tree to hold still and also for the app's capture hook to report `idle()`. Each retry is logged with the route. A route still short after the retries is judged as before: the capture count and the gate still fail the build on it. The real cause of the repeated failure was the build cache: it stored that one bad read and replayed it on every rebuild as "all 282 routes unchanged, reused". A short capture is now never stored (`dvCaptureOutputsCacheable`), and a stored entry with no page body is a cache miss, read again and logged.
- **Fix: a picture the app chooses by theme is the dark one in dark mode before Flutter takes over, and every screen gets a copy as large as it draws it.** On Tell Reels' landing (3.50.13) each screenshot is picked by the theme's brightness: in dark mode the server-rendered page swapped it with a CSS `content:url(...)` rule on the `<img>`, which still made the browser fetch the light picture first, so the light screenshot could show until the app took over. The page also always wrote the copy drawn at the narrowest captured width, so a 566 px wide screenshot on a desktop, or a phone with three device pixels to the pixel, got the 384 px copy. The first paint now writes such a picture as `<picture>` with a `<source media="(prefers-color-scheme:dark)">` for the dark one, so the browser fetches and shows only the picture for its scheme. Each picture drawn from a variant lists its copies as `srcset`, from the one the narrowest screen needs to the one a three-times-dense screen needs at the widest box, with a `sizes` that says how wide the stylesheet draws it at every screen width, so the browser picks the same file the app asks for at the handover. The box is unchanged (the `<picture>` takes no box; the image keeps its id and its placement), so nothing moves. The paint snapshot now records each variant picture's copies (`set`), and `DVImageVariants.copies` and `dvImageVariantOf` are the one place they are worked out. A picture with no copies and the same picture in both schemes are written as before, and a row's picture (filled per request) stays one plain image. Needs a rebuild: the document is written at build time.
- **New: control how much an AI model thinks, and send provider fields Dartvel does not model yet.** `DVAIReasoning.off()`, `.effort(DVAIReasoningEffort.low | medium | high)` and `.maxTokens(n)` can be set on any HTTP AI adapter (`reasoning:`) and overridden on one call (`chat(..., reasoning:)`, `structuredOutput(..., reasoning:)`, `DVAIAgentRequest(reasoning:)`, and through `DV.AI.chat`/`structuredOutput`). Each maps to the provider's own field: OpenRouter `reasoning: {enabled: false}` / `{effort}` / `{max_tokens}`, OpenAI `reasoning_effort` (`none` for off; no budget field, so `maxTokens` is not sent), Anthropic `thinking: {type: disabled}` / `output_config.effort` / `thinking.budget_tokens`, Gemini `thinkingConfig.thinkingBudget` (0 for off) / `thinkingLevel`, Ollama `think` (no budget field). This can cut the bill several times over for plain text work: on `deepseek/deepseek-v4.1-flash` through OpenRouter default reasoning used 2,537 of 2,765 output tokens for one translation, and `off()` made the same call 6 to 10 times cheaper with the same quality. The default is unchanged: with no setting nothing is sent and the model's own default applies. `extraBody:` (a typed `DVJsonObject`, on the adapter or one call) adds request fields without ever replacing one the adapter sets (`model`, `messages`, the token limit, `tools`, the structured-output format, the typed reasoning field); it merges into nested objects such as Gemini's `generationConfig`, and a call's value wins over the adapter's.
- **Fix: a picture's alt text reaches screen readers and the server-rendered page again.** `DVBox.image(..., alt:)` put its alt text on a semantics node that merged into whatever held the picture. On Dartvel Cloud's landing each screenshot sat under an address line, so a screen reader heard "cloud.dartvel.dev, A finished Linux build..." as one thing and the build's capture found no picture at all: the server-rendered page had no description for any screenshot, only the `alt=""` copy in the hidden paint layer. A labelled picture is now a node of its own (as `Image(semanticLabel:)` is), so the page carries `<figure role="img" aria-label="...">` with its caption again. Pictures with no alt stay silent. Needs a rebuild: the document is written at build time.
- **New: the footer copyright line comes from `dartvel.copyright` and is a real link.** `DVCopyrightLink` draws "© <year> <holder>" as a `DVNavLink`: an anchor in the server-rendered page that Tab reaches, with a tooltip and a screen reader name. `dartvel.copyright` in pubspec.yaml (`holder`, `url`, `label`, also `DartvelConfig.copyright`) becomes `DartvelConfig.copyrightHolder`, `copyrightUrl` and `copyrightLabel`; with no block it names the app and links to its home page. The `dartvel create --template site` footer uses it instead of a plain line typed into the layout.
- **Fix: a link to another site that asks for this tab stays in this tab before Flutter takes over.** `DVNavLink.external(..., target: DVLinkTarget.sameTab)` was written into the server-rendered page with `target="_blank"`, so a click in the first second opened a new tab while the running app would not. Its node now says `dartvel:same-tab` and the page writes it with no target.
- **Fix: a key pressed before an SSR-first page hands over is no longer lost.** On a fresh deep link to a gallery photo, an arrow key or Escape pressed while the server-rendered page was up did nothing. The handover now holds such keys back from the app and presses them in it, in order, once it has taken over, as it already did for early clicks. Typing in a field, Tab, Enter or Space on a link or a button, and a key that scrolled the page are left to the page and not pressed twice.
- **Fix: several modules switched off at once no longer make the page jump.** Each module off was read on its own and their moves were added, so with Blog and Gallery both off a fresh site's Contact link sat 59 px from where the app drew it at 390. The layout capture now also reads the page with each set of its modules off together (every set up to four modules, then each pair), and the server-rendered page puts each piece where the app draws it with exactly those modules off.

## 3.50.14 — 2026-12-30

- **Fix: a Studio screen is in the app's look before Flutter takes over.** With SSR-first a Studio screen's server-rendered document is shown from the first paint, but it was the plain reading column in the system font with browser-default fields and buttons, then the app's look at the handover. Studio has no document or theme of its own, so its screens now go through the same `dvInSsrFirstTheme` the route-page path uses for a data page the build could not capture: the app's fonts, sizes, colours (light and dark) and column. The theme (`dvSsrFirstTheme`) also makes the app's paragraph type the whole document's body text and gives fields, buttons, tables, definition lists and navigation that type and colour, which data documents (forms, tables) get as well. Needs a rebuild: the theme is written into the shell at build time.

- **Fix: Studio works under `dartvel dev` with no database set up.** The development backend opened no database unless `DATABASE_URL` was set, so Studio's Data, Media, Redirects and Activity screens answered "This process has no database" in a fresh project. It now falls back to the project's SQLite file (`dartvel.database.path`, `dartvel.db` by default), the one `dartvel db migrate` and `dartvel dev --release` use; `DATABASE_URL` still wins, and a project on a server database gets no fallback.

- **Fix: `dartvel dev` keeps uploaded files on disk.** The development backend kept `DV.FileStorage` in memory, so every restart -- and it restarts on each change -- lost every Studio Media upload. It now keeps them as a web-server binary does: `files/` in `DARTVEL_DATA_DIR`, else in the project's `.dartvel` folder (already ignored by git). Both call the one `dvKeepServerFilesIn`, which leaves a store the application configured alone.
- **Fix: Studio names a field the way its form does when it refuses a value.** A refusal said `publishAt cannot be empty.`, the field's name in code. Every refusal of a value (empty, the wrong kind, not one of the choices, not valid JSON, not a record of the related model, too short or too long, too small or too large) now uses the label the form shows above the field: `Publish at cannot be empty.` The same words come from a model's own `save()` (`DVModelRuleError`), and a `.validate` rule with no `label` of its own now calls the field the same way (`Publish at is required.`); a label the model gives is kept. `dvStudioFieldLabel` is the one place that turns a field name into its label, for the form, the table and the refusals.
- **Fix: a list's totals match what it shows.** A record lacking a field its data model cannot do without was left out of what a query showed but still counted, so the blog said there was a second page that was empty, a page of ten showed nine, and a gallery album counted a photo it would not show. A generated model's query now leaves such a record out in the database (`DVQuerySource.required` lists the fields that are not nullable and have no default), so `count`, `sum`, `exists`, `paginate`, `simplePaginate` and `cursorPaginate` agree with `all`.

- **Fix: Studio's Media screen names who uploaded a file by address, not account id.** A file's page (in the app and server-rendered) said "Uploaded by acct_..." where Redirects and Activity name people by their email. An upload is now recorded with the uploader's address (the same `_who` Redirects use), and a file catalogued under an account id before is shown by the address the accounts give for it.

- **Fix: a project made with `dartvel create` serves Studio in its release build.** Studio is part of every Dartvel app as guarded routes, but the `app` and `blank` templates left `dartvel.admin` out, so their release builds and web-server binaries had no Studio at all until someone found the setting. The scaffold's pubspec now writes `admin: enabled: true` with a note on what it does (the `site` template already did). A project that never says keeps Studio off in a release build, on purpose: an app nobody configured must not gain an admin endpoint. Development builds serve it as before.

- **Fix: switching a module off no longer makes the page jump when the app takes over.** The server left a switched-off module's card out, but the cards after it kept the place they had with every module on, so the page showed a gap where the card was and then moved when the app took over (about 60 px at 390 wide). The build's capture now reads each page again with each module on it switched off, one at a time, and the SSR-first layout moves every piece to where the app draws it then. The server marks the page with the modules that are off (`data-dv-off="blog"` on `<html>`), so the moves apply only while they are off. Two modules off at once add their moves, which is exact for a column or a row of cards of the same size. A project needs a rebuild for its pages to carry the moves. The capture takes one more read per width for each module a page shows.
- **Fix: with JavaScript off, form fields and buttons look like the app's.** The contact form and the blog's search showed the browser's own grey boxes in the reading column. The SSR-first theme in the shell now gives fields and buttons the fill, border, corners, font and colours the app paints for them on the captured pages, light and dark, only for a browser with scripting off. A site with no capture gets the reading column's own colours. Hidden fields, checkboxes, the honeypot and a password's eye keep their own rules. The CSS minifier also kept the space in a rule like `.dv-fallback :is(input)` inside `@media`: it read every rule inside a brace as declarations and joined the selector, so the rule matched nothing.
- **Fix: a control smaller than its `minimumTapTarget` sits in the middle of it.** The minimum reached the content too, so a text control's words were stretched to the whole target and painted in its top-left corner: the comments module's Reply and Link sat high and to the left of the box a click and the focus ring take. The box keeps the target's size, fill and border, and what it holds is centred in it; a control already larger than its target is laid out as before.
- **Fix: Studio's records table shows a reference by the title of the record it points at.** A field that refers to another data model (`Order.userSlug`, `gallery.GalleryPhoto.album`) showed the bare key in the table (`ada`) while the record form showed the title (`Ada`). The table, and a workflow model's list and its search, now read the related model's titles the same way the relation picker does; a key with no record behind it still shows the key. Generic for every model.

- **Fix: a workflow record can no longer be published without a field its data model cannot do without, and a record lacking one no longer breaks its page.** A blog post drafted in Studio with no publish time could be approved, scheduled and published, and its public page then failed with `BlogPost.publishAt is missing or null`. Studio now holds every `@DVModel(workflow: true)` version to the fields that are neither nullable nor given a default, together with the model's `@DVModel.validate` rules, when a draft is saved or edited and at submit, approve, schedule and publish: every problem is named at once, beside the buttons and under its field, and nothing is kept. A version stored before the field was required cannot move on until it is filled in, and one scheduled without it is not put live at its slot (it goes back to approved with the reason as its note; `DVContentWorkflow(publishable:)`, `DVContentScheduleOutcome.incomplete`). The generator now marks each non-nullable field that has a default (`hasDefault` in the Studio spec), so a compiled model's mandatory fields are known as a Studio-designed model's are. A stored record that still lacks such a field throws `DVIncompleteRecordError` when built, and a query, `find` and `all` pass it over and log it once: its page answers 404 and every other record still shows. A blank date or number sent to Studio is now no value rather than a wrong one, and every refusal of one value names its field.

- **New: pictures uploaded in Studio are resized for each screen.** Every web-server build answers `/_dartvel/image?src=_dartvel/media/<key>&w=` from Studio's Media library (`DVImageVariants.media`, on with nothing to configure), so `DVBox.image` of a `/_dartvel/media/...` address fetches the width its slot needs, and a server-rendered `DVDocumentBlock.image` lists the same addresses as `srcset` with its new `sizes` (`DVImageVariants.srcset`). Only a catalogued public upload is read; the application's other images are not routed through the server by it. Choosing a picture from Media for a record fills its `width`/`height` (or `<field>Width`/`<field>Height`) from the file.

- **Studio's records list asks the database for its page, filters say how they compare, and views can be saved.** The list read every record of the table into the server process and searched, filtered and sorted them there. The search, each filter, the order and the page now go to the database as one query and one count, through the record layer every engine answers. A filter is `field:value` (is) or `field.op:value` with `ne` (is not, a record with no value included), `lt`, `gt`, `contains` or `in` (is one of, comma separated); several filters all apply. In the table each filter is made from a field, how it compares (offered by the field's type: numbers compare by value, a yes-or-no is only is or is not) and a value, shows as words ("Tier is not paid") with its own Remove button, and "Saved views" keeps the list's address under a name for the signed-in account, in the same Studio settings record as its hidden columns. A number field compares and sorts by its value although a designed field is kept as text (`DVSort(numeric: true)`, `DVFilter.compare(numeric: true)`, cast in SQL on every dialect). Sorting text is now the database's order, which is case-sensitive on SQLite.

- **The server-rendered page of a data model in Studio carries its records.** `<mount>/models/<Model>` showed the model and its fields and then "Loading" until the app booted. The page now carries the page of records its address names (`q`, `filter`, `sort`, `order`, `page`), read through the same list the API answers, as a table with where it is in the whole and a link to every other page; `<mount>/models/<Model>/<key>` carries that record's values too. Sensitive values never reach the page. The app takes over on the same page.

- **The data API compares and sorts number fields, pages by cursor, and keys can expire.** `filter[books][gt]=7` and `sort=-books` were refused for a number field (400); they now compare by value. `cursor` pages by the last record's place in the order (`meta.nextCursor`, `links.next`), so a record added before it does not shift the next page. A key made on the API screen can be made to expire after 30 days, 90 days or a year (`expiresInDays` from 1 to 3650); the screen shows when, and an expired key as Expired.

- **Studio's sign-in is protected like the application's own, and spam protection has a Forms screen.** `<mount>/api/auth/sign-in` now refuses a filled honeypot or a forged stamp before a password is tried, and Studio's sign-in screen sends its stamp and honeypot (and draws the captcha when there is one). `<mount>/forms` changes `dartvel.forms` without a rebuild: protection on or off, the least time a person takes, and a captcha by its provider, site key and the name of the environment variable holding its secret (never the secret). Kept as one record of Studio's settings, checked by the same reader as pubspec.yaml, put in place at once and again when the server starts; "Use pubspec.yaml again" removes it.



- **New: capture answers, so a page that draws from its data is captured as readers see it.** The build captures every page with no backend, so a page whose words come from the API (a hotel's name, rooms and house rules; a school's name) was captured in its loading state: its SSR-first layout had none of the rows the app draws, the server sent a plain reading column, and the app's first frame moved everything (hotel-dv's home page: 12-22% of the screen changed at the handover). A project now puts sample answers for those calls in `capture/answers.json` (`"GET /api/core/site": {"body": {...}}`, `{"file": "room.jpg"}` for a picture) and the page is captured with its rows. What the page draws from the sample is marked (`data-dv-data`) and the one render path serves it only where the request's own `DVPageData` says the same words, so a sample never reaches a reader as fact: another tenant, a changed price or a page with no page data gets none of it. A web-server build also carries the GET answers, and the server reads the same endpoints again for each visitor through the application itself, with that visitor's host (so their tenant) and cookies (so their session), never as an administrator or the build. Each value the sample said is lined up with the field it came from and replaced by the request's own value; a list is laid out with one row per item, rows added or removed and what follows moved up or down, the way the app lays them out (a hotel with three house rules and one room where the sample had two and two). Only a recorded GET is ever made, an answer is kept as long as its own Cache-Control says (no-store and no-cache: never), and the reads are time-boxed (1.5 s together): a slow, failing or non-JSON answer, or a list it cannot lay out, leaves that page as it was before (the sample left out); a single value the request does not say the same way (a sentence worked out from the whole list, such as "every room has air conditioning") is left out on its own. A value the request leaves empty is left out the same way. A picture whose address carries a sample id (a room photo) is the request's own picture from the same field, or none: never the sample's. A sample value is never served. A list can also be declared: `.pageRow('name')` on each row, or `.pageRows('name')` on the list, marks its rows, and `DVPageData.rows({'name': [...]})` gives a page's rows from page data; a module slot's cards and record sections are rows of the slot without anything written. A row's picture (`@src`) is the request's, never the sample's.
- **Fix: a link or button that paints more than its name carries the rest as its own text.** A room card whose name is "Standard Room, ₦35,000 a night" painted its summary and facts as well, and those words were drawn as decoration: Ctrl+F did not find them and they could not be selected. They are now the link's own text (aria-hidden, so a screen reader still hears the name once), as the words of a link whose name differs from what it paints already were.
- **Fix: `dartvel build android --arch` packs native libraries for that ABI only.** `--arch arm` built `libflutter.so` and `libapp.so` for `armeabi-v7a` alone, but every plugin's prebuilt library (`libdartjni.so` in every app) was still packed for `arm64-v8a` and `x86_64`, so the APK claimed three ABIs; a 64-bit phone installed it as arm64, found no `libflutter.so` and crashed on start. The build now writes a `packaging.jniLibs.excludes` block (between `// dartvel.abi: start` and `end`) into `android/app/build.gradle(.kts)` that keeps every other ABI's `.so` out of the APK or bundle, for every plugin; a build without `--arch` removes it and packs every ABI as before.

- **Fix: files kept through `DV.FileStorage` on a web-server binary, Studio's Media uploads among them, survive a restart.** The server default was a store in memory, so every restart or new release lost every upload. The binary now keeps them on disk in its data folder (`DARTVEL_DATA_DIR/files`, or `dartvel_data/files` beside the binary), next to the database and outside any release. An app that configures S3, Google Cloud Storage or Azure in its own boot still uses that.

- **New: drag records into order in Studio.** `@DVModel.sortOrder()` marks the number a data model's records are ordered by. The Data table lists them in that order and each row gets a handle: drag it, or focus it and press the up and down arrow keys, or use a screen reader's Move up/Move down (`DVDataReorder`, `dvReorderPositions`). Only the records whose number changed are written.

- **Fix: a picture in the no-JS page fits the column.** A server-rendered `<img>` keeps its real `width` so its space is held while it loads; with no scripting, the browser drew it at that width, off the side of the reading column and of a phone. The document now limits pictures to the column at their own shape (`dvFallbackCss`).

- **Gallery: a full-screen lightbox, resized pictures and drag-to-order.** Each photo's own page is a lightbox over the whole app: arrow keys and a swipe for the previous and next photo, Escape for the album, every move a navigation to that photo's address. Focus stays inside and returns to the photo's tile; screen readers hear "Photo 2 of 9 in <album>". Album and photo `position` is the sort order Studio drags; pictures carry `sizes` for the server's `srcset`.

- **Fix: Studio tables show a time whole on a phone.** A Studio table can size a column to its widest cell (heading included, at the reader's text size), and the other columns share what is left, scrolling sideways below 112 px a column as before. Backups' Taken, the queue's Queued, Admins' Granted and API keys' Made use it, so at 390 px a time reads `2026-12-29 02:00 UTC`, never `2026-12-29 0…`. A panel heading keeps its title and cuts the line beside it at its end, rather than overflowing, when a narrow pane has no room. Size (Backups) and Attempts (queue) fit their content too, and when a table still has to scroll sideways its bar sits under the rows instead of over the last one. The Activity screen writes its times with the one Studio formatter.
- **Fix: a module switched off in Studio leaves the server-rendered page too.** Its pages already answered 404 and the app dropped its menu link and card once it ran, but the page the server sent -- captured at build time with every module on -- still had the "Blog" link and the home page card: a dead link for a reader without scripts and for a crawler, and a visible change when the app took the page over. `DV.Modules.watch` now marks what a module contributed (a `DVModuleLink`'s route, a `DVModuleCard`, a `DVModuleRecordSection`) with the semantics identifier `dartvel:module|<id>`; the build's capture writes it as `data-dv-module="<id>"` on the link or around the card, and the SSR-first layout marks every painted piece inside it. `dvRenderRoutePage`, the one render path of the web-server and `dartvel dev --release`, leaves out whatever a registered module that is off (for the request's tenant) marked, so the link, the card's words and its surface all go, and come back when the module is switched on. The static `web` build registers no modules and is unchanged. A project built before this release needs a rebuild for its pages to carry the marks.
- **Fix: Studio's rail no longer draws a scroll bar over the section names.** With the Media, Redirects, Translations, Activity, Backups and API keys screens the rail scrolls in a 900-point window, and on a desktop the scroll bar covered the right edge of every name ("Componen", "Translatio"). The rail still scrolls by wheel, drag and Tab.
- **New: claim Studio on a fresh deployment with a one-time setup code.** A web-server binary used to start with nobody allowed into Studio until somebody ran `dartvel admin grant` on the server. Now, on a start with no Studio owner, it prints a setup code to its log (28 characters, 140 bits from a secure random) and keeps only its SHA-256 hash. Open `<mount>/setup` (`/__studio/setup`), type the code, and sign in or create the account that will own Studio: that account is granted Studio and the code is spent. After that the page says Studio already has an owner, and no code is printed or accepted while anybody holds a grant, restarts included. The code is compared in constant time, a client may try five times in 15 minutes, the claim needs the CSRF header Studio's page sends and refuses a request another site sent (`Sec-Fetch-Site`), and the code is never in a page or a response. `dartvel admin setup-code --database dartvel_data/data.db` prints a new code when the log is lost; `dartvel admin grant` is unchanged. New: `DVStudioClaim`, `DVAdminServer.announceSetupCode()`, `POST <mount>/api/claim`, `GET <mount>/api/setup`.

- **New: `@DVModel.statusField`, and a moderation queue in Studio for every model that declares one.** `@DVModel.statusField(waiting: 'pending', actions: {'Approve': 'approved', 'Reject': 'rejected'})` on a field makes Studio's Data screen count the records waiting beside the model ("2 waiting"), offer a Waiting filter with the count, and put each action on every row as one click (and on ticked records). The comments module declares it, so held comments are approved or rejected with one click. The records table's rows are now named for a screen reader ("Open <title>", a Tab stop Enter opens), and each row's box says which record it chooses.

- **New: a permalink for every comment, and anchors for any box.** `DVModifier.anchor('comment-42')` gives a box an id: the page shell scrolls to it when the address ends in `#comment-42` (and keeps looking while the content loads), and `DVDocumentBlock.paragraph(..., anchor:)` writes the same id into the server-rendered document. Every comment has one, and approved comments have a Link action that copies the address.

- **Fix: under `dartvel.security.pageCsp`, a repeat visit no longer refuses the page's own scripts.** A `304 Not Modified` was given a policy worked out from its empty body (only the shell's script hashes), and the browser replaces a stored page's policy with the one a 304 carries, so every revalidated visit -- every navigation through the PWA service worker -- blocked the page's inline scripts (in a fresh app: the device script and the SSR-first script). A 304 now carries no policy and the one sent with the page stays. Found in the browser check of texted codes.

- **New: texted one-time codes fill themselves in.** A field of the new kind `.input(kind: .smsCode)`, and `DV.Auth.askForCode(sentBy: .sms)` / `AskForCodePage(sentBy: .sms)`, ask the platform for the code when they appear, fill it in as typing does and go on as Enter does (the next field, or the submit), and cancel the request when they go. Web: WebOTP (`navigator.credentials.get({otp: {transport: ['sms']}})`) where the browser has it (`'OTPCredential' in window`: Chrome and Edge on Android), in the server-rendered page before Flutter takes over as well as after: the field is written as a `one-time-code` input with one constant script the page policy lists by hash (`dvWebOtpScript`), what it fills is carried into the app's field, and the app takes the page's request over (`window.__dvWebOtp`) instead of asking again. Android app: the SMS User Consent API (Google Play services), no SMS permission; `dartvel build android` writes the `DartvelSmsCode` bridge, its consent Activity and `play-services-auth-api-phone` only for code that asks for a texted code, and launches the consent sheet only when it resolves to Play services. iOS and Safari: the QuickType "From Messages" suggestion every one-time-code field already gets. Server: a `DVNotificationMessage` carrying `oneTimeCode:` is sent by SMS with `@<host> #<code>` as its last line, for the site's address or the tenant's (`DVSiteAddress`, never the request's Host), so Chrome and Safari offer it on that site only; `DVSmsCode.text` writes it. `dartvel.smsCode` (and `DartvelConfig.smsCode`): `bindToSite: false` leaves the line out, `androidAppHash` adds the SMS Retriever hash, `androidConsent: false` leaves the Android reader out. Not verified on a phone yet: the Android bridge is compiled against Play services in the tests, not run on a device.

- **Fix: Studio's relation picker lists records by their title, not their id.** In the Data screen's record form, a field that refers to another data model (`gallery.GalleryPhoto` → `album`, `Order` → `userSlug`) listed bare keys. It now shows each related record by the related model's `@DVModel.pageTitle()` field, or else the field its page takes its title from (then its first text field), with the key as the secondary line, in a list searched by title or key; the closed control says which record is chosen by its title. Each model's Studio spec carries the new `titleField`. Generic for every model.

- **Fix: `dartvel create` writes the project's real address, not `https://api.<name>.com`.** `dartvel.prodBackendHost` is now `https://<domain>` with `--domain` (or `domain:` in `~/.dartvel/config.yaml`), or the organisation read back with `--org` (`--org com.acme_works` is `https://acme-works.com`). `seo.siteUrl` falls back to it, so a fresh project's sitemap, canonical links and og:url were on a host nobody owned; a web-server binary serves the app and its API on one origin, so the domain is the address.

- **New: `dartvel create --template blank`, and create asks which template.** `blank` writes one page whose only content is its title (the project's name, as the page's heading; the build refuses a page with an empty body) and no sample text, page states or backend functions. With no `--template` on an interactive terminal, create lists `app`, `site` and `blank` and asks; with no terminal it uses `app`, as before.

- **New: a server-rendered form that sends with JavaScript off, and the contact form uses it.** A page's data can name a form posting to a backend function, `DVDocumentBlock.form(DVDocumentForm(action:, fields:, submit:, next:))`. The server writes a real `<form method="post">` drawn per request: a fresh form stamp and the honeypot in its own fields, and after a refused post what was typed and each problem next to its field (`aria-invalid`, `aria-describedby`), read from the request's session. With SSR-first, where the captured page draws the form (each field by its label, the button by its words), the capture is served and its fields are made that form for the request (`DVDocumentForm.inCapture`: named after the parameters, joined to a form element carrying the stamp, the button a real submit button with the same id), so the first frame is the app's and Flutter takes over in place; otherwise the form is written into the data's document. A link the capture writes as `/contact/` is the same address as `/contact` when deciding whether the capture says a page's words. The generated route takes such a post (form-encoded, carrying `_dv_back`) through the function's usual checks, reads the form proof from the fields, requires the browser's word that it came from this site (`Sec-Fetch-Site`, else `Origin`) in place of the CSRF header, and answers 303 (`DVFormPosts`): on to the form's next page when accepted, back to it when refused by the rules, the proof, a `DVRefusal` or a `DVFormAnswer` result. The contact module's page is such a form; `contactSend` now requires the form proof of every caller (`formProof: DVFormCheck.required`, the app's form sends it through `DVFormSpamGuard`), and an accepted send lands on a new thank-you page at `<mount>/sent`, with the app as with scripting off. `packages/dartvel_core/test/document_form_test.dart`, `packages/dartvel_core/test/document_form_capture_test.dart`, `packages/dartvel_shelf/test/ssr_document_form_test.dart`, `packages/dartvel_cli/test/form_post_backend_test.dart`, `modules/dartvel_contact/test/no_js_test.dart`, `modules/dartvel_contact/test/sent_after_send_test.dart`.

- **New: reviewing a workflow model's records in Studio: what changed, a preview, a reviewer, request changes, a schedule picker.** A draft or a version in review lists each field it changes from the published record, before and after. Preview opens the record's own public page with the draft in it, in a new tab, from a signed link that lasts an hour (`?dv_record_preview=`, then an HttpOnly cookie); only that visitor sees the draft, and the answer is `private, no-store` and `noindex`, with the page caches skipped. A hand-written page names the records it shows with `@DVPage(record: Article)`; a generated record page is found by itself. Submit for review picks a reviewer from the Studio team, who is notified; Request changes sends the version back to draft with a note the author reads on the record; Schedule is a date and time picker in the person's time zone, and Cancel schedule takes it back. The State column now comes first, so a phone shows it. New Studio actions `requestChanges` (with `note`), `cancelSchedule` and `preview`, and `reviewer` on `submit`.

- **Fix: Studio kept a workflow draft that broke the model's rules.** A blog post drafted with no slug, or the slug `Hello World`, was saved as a version and could be published with no page of its own. A workflow draft is now checked against the model's `@DVModel.validate` rules when it is saved, edited and published, and refused with the model's own words. Studio shows a refused save beside the buttons that were pressed (announced to a screen reader) and each refusal under its field; it was at the end of the form, out of sight. Generated rules now carry the name Studio lists a module's model under (`blog.BlogPost`), and the generated server registers each mounted module's models (their rules, codecs and probes) beside the application's; it never did, so a module model's rules held only in its own `save()`.

- **Fix: application code could write a workflow model around review.** `Article.save()` and `.destroy()` on a `@DVModel(workflow: true)` model now throw `DVWorkflowWriteRefused` (403, the same message Studio gives); the workflow's publish still writes the record.

- **New: Studio's records list is one shared table, with numbered pages, a column picker and actions on several records at once.** The list is now `DVDataTable`: pages are numbered as well as stepped through, a Columns menu hides and shows columns and keeps the choice for the person who made it (on the server, per signed-in account, so it follows them to another device), and the ticked records can be deleted, downloaded as a spreadsheet (CSV; with nothing ticked, the whole list as searched and filtered), published or unpublished (a yes-or-no field named `published`), or have a yes-or-no or fixed-value field set on all of them. New Studio endpoints: `POST <mount>/api/models/<Model>/records/update`, `GET .../records/export` and `<mount>/api/preferences/<name>`. A downloaded cell that a spreadsheet would run as a formula is written with a `'` in front.

- **Studio's records list: a page at a time, sorted, searched, filtered, and several deleted at once.** Studio read every record of a model in one reply and searched them in the browser, with no sort, filter or paging and no way to delete more than one record. The Data screen now shows 50 records a page with where they are in the whole (`1–50 of 120`); each column header sorts by it and a screen reader is told which way; the search and a filter by a field's value are answered by the server; a box on each row and one in the header choose records, and Delete asks before deleting them. The list is in the address (`/__studio/data/User?sort=name&order=desc&filter=tier:paid&q=ada&page=2`), so a filtered list is a link and Back undoes a sort. The records API takes `q`, `filter`, `sort`/`order` and `offset`/`limit` (at most 500) and answers `total`; `POST .../records/delete` deletes several, each checked as one delete is. A sensitive field is never searched, sorted or filtered by.

- **New: one command provisions a fresh server, database included.** `dartvel infra provision` installs the database server when `DATABASE_URL` names the host itself: PostgreSQL for `database.adapter: postgres` (the default), MariaDB for `mysql` and `mariadb`, nothing for `sqlite`. It starts it and creates the application's role and database with the password in `DATABASE_URL`, which reaches the host on stdin and is never a process argument; a changed password is set again on the next run, a role dropped by hand is created again, and no run ever drops a database. `database.server: external` never installs one, and `server: install` with a `DATABASE_URL` elsewhere is refused. The server listens on the host only and the firewall keeps its port closed; the backend units start after it. `--local` (on `plan`, `provision` and `check`) acts on the machine the command runs on, without ssh, and the curl installer runs it: `curl -fsSL https://dl.dartvel.dev/install.sh | sh -s -- --provision production --project /srv/shop` installs the CLI for the machine's architecture (x86_64/amd64 or aarch64/arm64) and provisions it. The installer is now also attached to every GitHub release. The end-to-end check is `DARTVEL_INFRA_E2E=1 dart test test/infra_provision_container_test.dart` (a fresh Debian 12 container with systemd: over ssh with PostgreSQL, and locally with MariaDB). It has not passed yet, and nothing has run on Ubuntu or on an arm64 machine.

- **New: blog posts go through the content workflow.** `BlogPost` is `@DVModel(workflow: true)`, so Studio's Data screen drafts a post, sends it for review, has someone else approve it, and publishes or schedules it. Every version is kept, and a direct save is refused. The `published` switch and `publishAt` still decide what is live among published posts.

- **Fix: a blog post needs a slug an address can carry.** A post saved without a slug, or with one like `Hello World`, was listed and linked but had no page. `BlogPost` now holds `slug` (lowercase words joined by hyphens) and `title` to rules on every save, in Studio and through the data API, and says what to type (`dartvel_blog/lib/src/rules.dart`).

- **Fix: `dartvel dev --release` sends the page Content-Security-Policy the binary sends.** With `dartvel.security.pageCsp` declared, the preview now runs the binary's own page-policy step (`dvPagePolicy`, dartvel_shelf) over every HTML response, with the same per-page script hashes, so a script production refuses is refused in the preview too. It sent no policy before.

- **Studio: a Redirects screen, answered with no rebuild.** `<mount>/redirects` lists the redirects kept in the application's database and the ones from `dartvel.redirects` (read-only, "from the project's settings"); each stored one has its own address, `<mount>/redirects/<old address>`, with its form. Plain words: Old address, New address, Kind (Moved for good 301, Moved for now 302, Gone 410, and the form-keeping 307/308), a note, visit counts and who added it; a confirmation names where visitors go once one is removed; "Where does an address end up?" follows it through every redirect; CSV import and export (`<mount>/api/redirects/export`). The web server (and `dartvel dev --release`) answers them through a cache that a Studio write clears, read again every 30 seconds for other processes, so no request reads the database; visits are counted in memory and written once per redirect every 30 seconds. A stored redirect wins over `dartvel.redirects` for the same address; the query is carried over as for every redirect; a gone address answers 410 with the app's not-found page. On save a redirect that leads back to its own address (through stored and compiled ones) is refused, as is one under Studio's mount, `/api` or `/_dartvel`; a chain longer than one hop is saved with a warning. Not yet: wildcard or pattern redirects (Webflow has them).
- **Backups and restore, from the command line and from Studio.** `dartvel backup create | list | verify | restore | prune` (also `dartvel db backup` and `dartvel db restore`) back up the database and every file `DV.FileStorage` keeps into one folder with a SHA-256 manifest: SQLite through `VACUUM INTO` while the server keeps writing, PostgreSQL through `pg_dump`, MySQL and MariaDB through `mysqldump`. `verify` checks every byte and restores the database into a throwaway copy, and records the last verified restore that `dartvel infra check` reads for DV-INFRA-004. `restore` puts the copy back beside the live data, checks it there, then switches it in and keeps what was live as `before-restore`; a backup that does not match its manifest is refused. `dartvel.backup` in `pubspec.yaml` sets the schedule, how many are kept and the age limit; the generated server takes, verifies and prunes backups on that schedule in the process that ticks schedules. Studio has a Backups screen at `<mount>/backups`, one URL per backup: back up now, check one, put one back after a confirmation (staged and switched in when the server next starts, with a restart button under systemd), and change the schedule and the count. One engine and one scheduler: `dartvel infra provision` no longer installs a pg_dump service and timer of its own; the backend takes the backups into `/var/lib/<app>/backups`, and `dartvel infra check` reads the verified-restore record they write (DV-INFRA-004). `dartvel.infra.<env>.database.backup` keeps only `verifiedRestoreWithin`; a `schedule` and `retain` there are deprecated and read as `dartvel.backup` when that is not set. Studio keeps its backup settings in its existing settings record. `DVScheduler.register(after:)` and `DVScheduler.tickEvery` are the shared way a runtime ticks its schedules (privacy uses it too). Not yet: copying backups off the host, and encryption at rest.

- **New: `dartvel create --template site`.** A website to start from instead of one page: the content modules (the blog, and the others as they ship) added and mounted, a home page with a card for each section, a header menu built from what the mounted modules add to `DVModuleSlots.navigation` (switch one off in Studio and its link goes) plus Sign in or Profile, and a footer, all in the app theme. `--template app`, the one page, stays the default.

- **New: `dartvel deploy --provider server` rolls a failed release back by itself.** A production server deploy now runs under the release gates the core had and nothing used (`DVReleaseRollout`, `DVHealthComparisonGate`, `DVRollbackPlanner`). The live release is asked its health path, the routes in `dartvel.deploy.server.routes` and the routes the build says changed; the new release is started first on `trialPort` (default `port + 1`) and asked the same, and a page that worked and now answers 5xx, 404 or nothing refuses it there, before it takes a single request (the live process is not even restarted). Then `current` is switched, the address watched for `watch` (default 10s), and a regressed route, error rate or p95 latency switches back to the release it replaced. New `DVRouteStatusGate` in the core compares routes release against release. Each release records its commit, SHA-256 and who released it (`releases/<stamp>/release.json`), `history.json` records what served when, and `dartvel deploy --provider server --rollback [--to <stamp>]` goes back by it. `rollback: false` keeps the old behaviour (a failing release stays live, fix forward), which is still the default for `--dev`. Under a `restart:` command there is no trial (the service's credentials cannot be copied into one), only the watch after the switch; the switch is a restart, which the Caddy from `dartvel infra provision` bridges. Proven with a compiled server: `packages/dartvel_cli/test/server_deploy_rollback_test.dart`.

- **Fix: a line put above a form's fields no longer gives each field the next one's name.** DVBox's collections handed their children to Flutter with no keys, and Flutter matches unkeyed children to what was built before by position, top first. A line inserted above the fields ("Check the fields marked below." on a refused send) is a `DVText`, the same type as a text field, so it took the first field's element, the first field took the second's, and so on: each field's state, focus node and semantics node went to the field below. In Chrome's accessibility tree "Your name" was announced twice, "Subject" landed on the Message box, Message dropped out and Tab looped (the contact module's browser check). Keying the fields in the app did not help where DVBox wrapped them again: a field in a row went into an `Expanded`, and a list longer than 24 put every row in a `RepaintBoundary` or `DVNearScreen`, all without the key. Now every `DVBox` collection gives a field with no key one made from its label and a count for repeated labels (text fields, `DVSwitch`, `DVChoice`, also when wrapped in boxes), carries a key through the wrappers it adds (a global key is wrapped in a local one), and `DVBox.scrollableList` finds a keyed row again by its key (`findItemIndexCallback`). Inserting or removing a sibling now keeps every field's text, focus and semantics node. `test/sibling_insert_field_identity_test.dart` covers a list, boxed fields, a field added above, a row, a long list, a wrap, a scrollable list and an application's own key through the long-list wrappers. `DVBox.grid` and `DVBox.masonry`, which put each cell in a row or a column of its own, give every keyed cell a global key for as long as it is in the collection, so a field that moves to another row or column when a sibling is put before it keeps its element there too. A box round one field still takes the field's name, but a collection of fields no longer does: named after its first field, a grid or list of fields inside another list was renamed when a field was put first in it, and every field of it was built again with nothing typed (caught by the browser check of a grid form).

- **Fix: Enter walks a form's fields in the order they are drawn, also after a field is put above the others.** `DVFormScope` (every `DVForm`, and an application's own form) kept its fields in the order they first registered, so a field added above the others was the last one: its keyboard offered Done, Enter in it submitted from the top of the form, and Enter in the field drawn last jumped back up to it. The scope now puts its fields in tree order (the order a list, a row and Tab read them) after every frame that adds or removes one and before Enter or a refused submit uses the list; the keyboard's Next/Done follows. `test/form_enter_order_after_insert_test.dart`.

- **New: Studio's Activity screen, the application's activity log.** `<mount>/activity` lists what was done to the application and by whom, newest first: every write Studio's API accepts (a page published or removed, a data model saved, a function saved, a record created, changed or deleted, access given or taken away, a module switched, a setting changed, a send to GitHub), and the application's sign-ins, refused sign-ins, lock-outs and sign-outs (new auth event `DVLoggedOut`). Each entry has who (account id and address), what kind, the screen and object it is about (linking to that object's Studio address), one plain sentence, the client address cut to its /24 or /48, and for a changed record each field's old and new value, a `@DVModel.sensitiveField()` only as changed. The filters (who, what, about, words, from, to) are the address's query, so `<mount>/activity?kind=sign-in-failed` is a view of its own; one entry is at `<mount>/activity/<id>`; both are server-rendered documents, with the filters as a form that works with scripting off. `api/activity/export?format=csv|json` downloads exactly the filtered view (a CSV cell a spreadsheet would run as a formula is written as text). Entries are kept 90 days by default; the retention is set on the screen by the owner only (`dvStudioActivitySettingsAction`, overridable with `registerAction`). One recorder writes every entry and never fails the request it records: an entry that cannot be written in two seconds, or past 64 in flight, is dropped and logged. Deleting an account replaces its id with the privacy pseudonym in the log and removes its address. Not recorded yet: the review workflow's draft, approve and schedule steps, and writes an application's own code makes through its data models.

- **New: Studio's Translations screen; interface text changed without a rebuild.** The build now carries every `lib/l10n/app_<locale>.arb` in the project graph (graph version 4). `/__studio/translations` lists each language with how much is written and missing, `/__studio/translations/<locale>` shows each text beside the default language's, and `/__studio/translations/<locale>/<key>` edits one, all server-rendered like every Studio screen. Each save publishes a version of that language's catalog through the content workflow (kind `catalog`, so it has an author and history like pages and scenes), languages added in Studio are a row of `dartvel_studio_settings`, and a text resolves as: that language's change, its built-in text, the default language's change, the default language's text. The server render replaces a whole text node or `title`/`aria-label`/`alt`/`placeholder` that is exactly the built-in string (placeholders filled with anything) and writes the language's changes into the page, which `DV.I18n` applies before Flutter's first frame; `/_dartvel/i18n/<locale>.json` answers the same with an ETag for a language switch, and every save purges the rendered pages. A change that drops or renames a placeholder (`{name}`, `{count, plural, ...}`) is refused with the reason, and `DV.I18n.t`/`plural` format every message, changed or compiled, with one ICU formatter (plural branches by the language's CLDR rules, `=N`, `#`, select). `DVI18nLocales` (now in core) is the one reader of `dartvel.i18n`: the generated router follows it, so a `locales` list without `defaultLocale` defaults to its first entry there as in the SEO head. The unused legacy `I18n` class in dartvel_flutter is removed. Languages can be added, and exported and imported as ARB. Not built yet: per-record translations of data model fields.

- **New: Studio's Media screen, a media library over `DV.FileStorage`.** `/__studio/media` lists every file the app keeps, with a preview, its name, type, size, picture size, alt text and who uploaded it when; upload a file (10 MB and a type check on the bytes by default, SVG refused), search by name or alt text, set alt text, copy its link and delete it (Studio names the pages that use it first). Each file has its own address, `/__studio/media/<key>`, server-rendered with its details and an `<img alt>` preview. The catalogue is the `dartvel_media` collection in the app's database; files code put in storage are listed too. Uploads are served to every visitor at `/_dartvel/media/<key>`; nothing else in storage is. The page builder's image has **Choose from Media**, which sets the picture's address and alt text, and a data model's picture or file text field has the same button in the record form. API: `<mount>/api/media` (list, upload), `<mount>/api/media/<key>` (read with where it is used, alt text, delete), `.../data` and `.../bytes`.

- **New: the model data API (`/_dartvel/data/<Model>`) can be opened to other sites and apps, off by default.** Rustavel and every headless content system hand other sites and apps a stable, documented API and keys an owner can take back; Dartvel's data API served Studio-designed models only, with no paging, filter or key. It is still one API: a list now takes `limit`/`offset` (answering `meta.total` and `links`), `filter[field]=value` and `filter[field][ne|contains|startsWith|in|lt|lte|gt|gte]=...`, and `sort=-publishedAt,title`, and `openapi.json` is an OpenAPI 3.1 document of what the caller may read; a list that asks for none of it answers every record as before. `dartvel.dataApi.enabled: true` (or `dataApi` on a `DartvelConfig` class) turns outside access on: data models opened under `dataApi.models` or with the new switches under "Other sites and apps" on a model's settings in Studio are read with keys made and taken back on Studio's new API screen (`/__studio/api-keys`; read only or read and write, every opened model or one, stored as a hash, shown once), models written in code are served once opened, writes with a key go only to a model opened for writes, and the same handler also answers at a stable alias, `/api/v1/<Model>`. Reads follow the same rule as before (policies, then the model's access), sensitive fields are never sent, filtered or sorted on, and a refused read answers as a path nobody serves. A key is limited by the `dartvel.platformApi.ratePlans` plan it is made on, by the platform API keys' own limiter, and a visitor without one by `dataApi.publicRateLimit` (60/minute). The switches are kept in Studio's keyed settings, and `openapi.json` comes from the same OpenAPI builder as the backend functions' document, now moved into dartvel_core (`dvOpenApiDocument`); nullable types there are written the OpenAPI 3.1 way (`type: [integer, "null"]`) instead of the 3.0 `nullable: true`. Not built: number comparisons and sorting (refused, as numbers are stored as text), cursor paging, per-record policies, key expiry from Studio.

- **New: every form stops spam bots by default, and Turnstile, hCaptcha and reCAPTCHA are in the box (`dartvel.forms`).** Nothing to set up. When a form is drawn it gets a stamp from `GET <api>/forms/stamp`, signed with the application's signing keys and spent by the submission it passes; the server refuses a submission faster than `minimumSeconds` (2) after the form was drawn, older than `maximumAgeMinutes` (1440), tampered with, or already used. The server-rendered document of every page with fields carries one honeypot: off the screen (not `display:none`), `aria-hidden`, `tabindex="-1"`, `autocomplete="off"`, labelled "Leave this field empty"; it is not carried into the app's fields, and the app reads it when the form submits. `Model.Form()`/`DVForm`, the sign-up page and the sign-in page send the proof on every request their submission makes (and only to the application's own server). The generated sign-up refuses a browser's submission without valid proof; sign-in checks proof that is present without the minimum time (a password manager submits in under a second); every backend function checks proof that is present, and one declared `@DVBackendFunction(formProof: DVFormCheck.required)` (a contact or comment form's) refuses any caller without it, so a script that posts straight to it gets nothing; `DVFormCheck.off` leaves an API call unchecked. An application's own sign-up page, which sends no stamp, keeps working: `DV.Auth` gets a stamp after the refusal, waits the minimum and sends it again. Every refusal is `422 form_refused` with the same words, "That did not go through. Wait a moment, then try again." `dartvel.forms.challenge` (`provider: turnstile | hcaptcha | recaptcha`, `siteKey`, `secret: ${ENV_VAR}`, reCAPTCHA `version: 3` and `minimumScore`) draws the provider's widget in the form on web builds (light and dark, named "Check that you are a person"), adds its hosts to `dartvel.security.pageCsp`, and is verified against the provider's siteverify endpoint, failing closed. A secret written into `pubspec.yaml` stops the build (`DV-FORMS-002`); one missing from the server's environment stops the start. `DartvelConfig.forms` is the same setting in a config class. `spamProtection: false` turns it off for a project, `DVFormSpamProtection(enabled: false, child: ...)` for one form. Not built: a Studio screen for it, and the challenge in phone builds (a phone build cannot pass a sign-up whose project requires a challenge). A used stamp is recorded where single-use links are spent (the application's database when it has one), so it is used once across instances and restarts.

- **Fix: `dartvel dev --release` serves pages through the deployed server's own pipeline, and the two no longer differ.** The binary's page fallback (dartvel_shelf) and `dvWebServerHandler` (behind `dartvel dev --release` and `dvServeRelease`) each wrote out the whole request-to-page pipeline around the shared renderers, and the copies had drifted. There is now one: `dvServePage`, with `dvSiteFrontResponse` for what a site answers ahead of its files (resized images, per-host and per-tenant robots.txt and sitemap, an HTML file with the off switches applied), both exported from `package:dartvel_shelf/dartvel_shelf.dart`; the preview keeps only Studio, published pages, the data API and the site's files. Fixed in the preview: a missing path is a 404 with the application's not-found page instead of a bare shell; 401 and refusal bodies are minified and titled as the binary titles them; `DARTVEL_OFF`, switched-off modules, a tenant's `siteUrl`, `/_dartvel/image` and the render span all apply. Fixed in the binary: the reader's Global Privacy Control signal (`Sec-GPC`) is in force for a page's data, as it is for the routes. `dartvel.redirects` has one parser and one type, in core (`dvParseRedirects`, `DVConfiguredRedirect`). `test/serve_page_parity_test.dart` asks both the same requests and compares status, headers and body.

- **New: a blog module, and module pages rendered from their data on the server.** `dartvel add blog` mounts `dartvel_blog` at `/blog`: posts written in Studio (Data, BlogPost) with a category, tags and an author, drafts and posts scheduled for a time, a page per post, category, tag and author, RSS 2.0 and Atom feeds under `/_dartvel/blog/`, and its live pages in the site's own `/sitemap.xml`. To make that possible, a mounted module's own `lib/backend/page_data/index.dart` now answers its pages' server-rendered documents in the parent, under its mount (`dvMountedPageData`), and not while the module is switched off; before, a module's list page went out with whatever the build had captured. `dartvel add` mounts a first-party module that has pages where its catalogue entry says. And a page_data file may export `dartvelSitemapEntries`: pages written after the build, which `/sitemap.xml` then lists on the site's own address (`dv.serve(sitemapEntries:)`, `dvSitemapWithLive`). A switched-off module's pages, built or live, are left out of `/sitemap.xml` (`dvSitemapWithout`), and `dartvel dev --release` answers the same sitemap as the binary.

- **New: `dartvel add gallery`, photo albums.** A first-party module (`modules/dartvel_gallery`, mounted at `/gallery`): albums and photos made in Studio's Data screen, an album list, an album grid (one column on a phone, two or three on a tablet, four on a desktop) and a page per photo with Previous and Next, each server-rendered first and taken over by the app in its own theme. Album pages carry `ImageGallery` structured data, photo pages `ImageObject`. A draft album answers 404 like one that does not exist. Pictures are served as uploaded (no resized copies or `srcset` yet). New in core for it: `DVDocumentBlock.image(alt, src, width:, height:)` puts a real `<img>` in a server-rendered document, alt escaped, http(s) and site-relative sources only, lazy-loaded, sized so nothing shifts.

- **New: `dartvel add comments`, comments under any record.** The `dartvel_comments` module puts comments under every blog post by itself and anywhere else with `CommentsSection(thread: 'Product:42')`: one level of replies, members-only commenting, moderation (hold every comment, hold guests' only, or none) and a length limit, set in Studio's Modules screen. Readers see approved comments only (a member also their own, marked as waiting); Studio's Data screen on `Comment` is the moderation queue. The server checks the rules with Dartvel's validator (`DVRule`) and reads a thread with one database query (filtered, ordered and limited there); the comment form carries Dartvel's form proof (signed stamp, honeypot, captcha when configured) and the post function requires it. `DVFormSpamGuard` is now public in `dartvel_flutter`, so a form an application draws itself carries the same proof. Approved comments are in the page the server sends. Neither module depends on the other, through two new slots any module can fill: `dvRecordDocuments` / `dvRecordDocumentBlocks(record)` in `dartvel_core` (blocks under a record's server-rendered document; a failing module is logged and left out) and `DVModuleSlots.recordSections` / `DVRecordSections(record:)` in `dartvel_flutter` (sections under a record's page). `tool/publish.sh` now ships the generated client of every module that has a `.pubignore`, not only those with pages.

## 3.50.13 — 2026-12-28
- **Fix: the GStreamer API compiles for the web.** `gstreamer_unsupported.dart`, the stub the web build gets in place of the Linux GStreamer API, lacked `DVGStreamer.runToEos`, `DVGStreamer.firstThatOpens`, `DVGStreamerPipeline.description`, `DVGStreamerPlayer` and `DVGStreamerFrameEncoder`, so an app using them failed analysis on the web target unless it imported a src file (3.50.12 rollout). The stub now has every name and member with the same types: `runToEos` throws `DVGStreamerPipelineError`, the player reports `DVMediaFailed` when opened, the frame encoder has no capabilities and throws `DVRecordingUnavailable`. `test/gstreamer_stub_parity_test.dart` resolves both with the analyzer and fails on any drift.

- **Fix: the server-rendered "Show password" button works under the app's Content-Security-Policy.** The eye beside a password field in the server-rendered document flipped the field with an inline `onclick`. A Dartvel page's policy lists its inline scripts by hash (`'inline-scripts'`) and never writes `'unsafe-inline'`, and no hash allows an inline event handler, so under every app's `dartvel.security.pageCsp` the button did nothing until Flutter took over (Dartvel Authenticator's sign-in, 3.50.12 rollout). The eye is now found by `data-dv-reveal` from one small script element written beside it, the same text beside every eye (one hash, one document listener); the web-server adds that hash to a streamed page's policy, whose body may arrive after the part it reads. It was the only inline event handler the server-rendered path wrote. Checked in Chrome under the policy the server sends: the eye toggles before the app loads, with no violations.

- **New: `DVClock` and `DVClockBuilder`, the time of day on a server-rendered page.** A web build captures each page once, in Chrome, and the web-server binary serves that capture as the page's document (`dartvel.web.ssrFirst`), so anything a page drew from `DateTime.now()` was drawn at the build's moment and served for as long as the build was live, while the visitor's app drew its own: Wahala's welcome page was captured at 21:40 with its night wallpaper and handed over to a midday app (16.6 % handover pixel diff). `DVClock.now()` is one fixed instant (`DVClock.renderInstant`, 1 January 2026 08:41 UTC) in the build's capture (`window.__dvCapture`) and in the frame the app hands over in, and the real time once the app has taken over (`dvFirstFrameShown`); off the web it is the real time from the first frame. `DVClockBuilder(tick: ..., builder: (context, now) => ...)` rebuilds when the clock goes live and on every tick after, on the boundary. Two builds of the same code now capture the same page, so a build diffs cleanly against the live site. Use it for what changes in place (digits, a date); what a page lays out or colours from the time belongs to the theme or the page's data, since going live after the handover would change it in front of the visitor.

## 3.50.12 — 2026-12-26

- **Fix: an app without `dartvel.tenancy` serves one tenant on every host.** Since the tenant came from the Host header (unreleased, #531), the default `subdomain` source made a single-tenant app at `shop.example.com` run as a tenant called "shop", where none of the default tenant's sessions and rows answer. Everybody would have been signed out on a sibling host. The generated backend now runs `DVTenants().configure(resolvesRequests: false)` when the pubspec declares no tenancy; an app that declares it is unchanged.
- **New: `dartvel deploy --dev` and `dartvel deploy --provider server`, with `--watch`.** A server deploy was `dartvel build web-server` and a script of your own (every app had one: copy the binary, switch a symlink, restart, check). `dartvel deploy --provider server` does it: the binary goes into a new `releases/<stamp>` directory under `dartvel.deploy.server.root`, on this machine or over ssh (`host:`), `current` is switched by a rename, the service restarts (`restart:`, or Dartvel runs the binary itself and stops the old one by its pid), and the health path and every route `build/dartvel_build_changes.json` says changed are requested. The same binary again installs nothing; over ssh the release starts as a copy of the live binary and rsync sends only what differs. A failed check leaves the release live and fails the command (fix forward). `dartvel deploy --dev` is the same with `dartvel build web-server --profile development`, which now compiles the JavaScript app alone (dart2js at its release setting: Flutter's debug mode measured slower; no WebAssembly, no page capture, gzip in the pack), and needs no configuration: http://127.0.0.1:8088 from `.dartvel/dev-deploy`. `--watch` builds and deploys again after every edit, one at a time; build output, generated code and what `.gitignore` leaves out are not edits. The build report now names the build's profile, and production refuses a development binary.
- **Nearly every `dartvel` command is now a typed `@DVCommand` function.** Beyond `version`, `doctor`, `explain`, `spec` and `flags`, the CLI's commands are declared as private Dart functions whose parameters are their arguments and options, generated into the CLI's own command table by the same `dartvel routes` that generates an application, with every command's flags, help text, output and exit codes unchanged: `test/cli_help_golden_test.dart` pins the help, options (hidden ones included) and aliases of all 122 command paths as main printed them, and the commands' existing tests pass unchanged. Still hand-written: `build` and `deploy` (they forward the raw line to Dartvel Cloud and target packages and read options by computed name), `preview` (takes any arguments) and `metrics` (its help shows a default read from the environment). `@DVCommand` gains what that needed, for any pure-Dart program too: `@DVCommand(aliases:, hidden:)`; `@DVCommand.option(abbr:, aliases:, valueHelp:, allowedHelp:, splitCommas:, name:)` (`name: 'class'` for an option no Dart parameter can be called); literal defaults shown in help; a `DVCommandLine? line` parameter for a command that must know whether an option was given or hands the line on; and a body may throw `DVCommandUsageError(message, usage: ...)`. Fix: `dartvel dev` generated the client in the working directory even when given another project (a host passing its root, such as `dartvel preview`); it generates in that project now.

- **The Dartvel CLI is becoming a Dartvel program: `@DVCommand`, and plain `dartvel` opens the TUI.** A private function annotated `@DVCommand(description: ...)` is a command: positional parameters are arguments, named ones options, a named `bool` a flag, a named `List<String>` an option given any number of times or comma-separated, the last positional `List<String>` the rest of the line, defaults the ones in the signature and an `int` return the exit status. `@DVCommand.option(help:, allowed:, allowedFrom:, negatable:, hidden:, fromHost:)` says more about an option (`fromHost: true` is a value the hosting program supplies, such as a test's project directory, never read from the line), and `@DVCommand(name: 'flags list')` with `@DVCommand.group(...)` on the library makes subcommands. `dartvel routes` (the one generator) writes `lib/dartvel_client/commands.g.dart`; a pure-Dart project with commands gets only that and, with `void main() => DV.run();`, a generated entry that boots for `DVEntry.command(name)` and dispatches the line, with `--help`, `help <command>` and exit 64 on a usage error. The CLI generates its own table this way and commits it (a test regenerates it and compares bytes): `version`, `doctor`, `explain`, `spec status`, `flags list` and `flags prune` are now `@DVCommand` functions, with their output compared byte for byte against the binary before the move and the help of every command pinned (`test/cli_help_golden_test.dart`). Plain `dartvel` on an interactive terminal opens `dartvel-tui` when it is installed (`dartvel --tui` always asks for it and exits 69 saying how to get it); with no terminal, or no TUI, it prints the help it always did. The TUI is `apps/dartvel_tui`, an ordinary Dartvel app, built for the terminal by our release (`tool/release_tui.dart`). Design: `docs/design/cli-in-dartvel.md`.
- **Phone device APIs Expo had and Dartvel did not.** State is a signal a page reads; an action is one call that answers true when it happened and false where the platform cannot do it (never an exception in a tap handler). None needs an Android permission.
  - `DV.Platform.screen.keepAwake()` / `keepAwake(false)`: the screen stays on while the app is in front. Android, iOS, the web (Wake Lock, asked for again when the tab comes back), Linux, Windows, macOS.
  - `DV.Platform.screen.orientation`: portrait or landscape as a signal (`watch(context)` rebuilds on a turn, `changes`), and `lock(.portrait)`, `lock(.landscape)`, `unlock()`. Android, iOS; a browser locks only in full screen or as an installed app.
  - `DV.Platform.screen.brightness()` and `setBrightness(level)`, `null` giving it back to the system. Android (this app's window, never the phone's setting) and iOS.
  - `DV.Platform.battery`: `level` (0 to 1, null where unknown), `state` (`charging`, `discharging`, `notCharging`, `full`, `unknown`), `isLow`, `watch(context)`, `read()`. Android, iOS, Chromium browsers, Linux (sysfs), Windows.
  - `DV.Platform.review.request()`: the App Store's rating sheet on iOS; the app's Play listing on Android (Google's in-app sheet needs the Play library and is not built).
  - `DV.Platform.calendar.add(DVCalendarEvent(...))`: the calendar's own new-event screen, filled in; the person saves it. Android and iOS; an `.ics` file on the web and desktops. iOS gets NSCalendarsUsageDescription only when the code calls it.
  - `DV.Platform.compose.mail(...)` and `.sms(...)`: the person's own mail or messaging app with the message filled in. Every target; iOS gains `links.open`, so external links open there too.
  - `DV.Platform.secureStorage.set/get/delete`: small secrets sealed under the app key the platform keyring holds (Android Keystore, Keychain, DPAPI, Secret Service, WebCrypto). Where no keyring answers, `set` throws rather than keep a secret in plain text.
  Background tasks with the app closed are not built: `@DVClientCron` still runs only while the app is open. iOS and macOS code is written and not compiled or run (no Mac); Android has not yet run on a phone. The iOS shim protocol is version 2, so rebuild an iOS app. Proven by `packages/dartvel_flutter/test/device_apis_test.dart`, `android_device_apis_test.dart`, `desktop_device_apis_test.dart` and `packages/dartvel_cli/test/ios_device_apis_test.dart`. Docs: Native access, `docs/compare/expo.md`.
- **`dartvel inspect schedules`: every cron schedule and when it runs next** (Laravel's `schedule:list`). Each `@DVBackendCron` and `@DVClientCron` with its expression, where it runs (server or app), its catch-up setting, its file and its next run on the clock the scheduler ticks on; a schedule that can never occur says `never`. `--json` for scripts. It reads the schedules the way the generated server registers them, so what it lists is what runs.

- **Docs: Dartvel and Laravel compared feature by feature** in `docs/compare/laravel.md` (routing to Socialite, each row with the code that answers it, and the unbuilt spec promises a Laravel developer would look for), and dartvel.dev/vs/laravel brought up to date: queues have delayed and unique jobs, data model sync crosses servers, backend functions use the data models, and the page now names what is still missing (migration files, many-to-many, event broadcasting to private channels, a request inspector).
- **Mail: copies, blind copies, a reply-to address and attachments.** `DVMailMessage(cc: ..., bcc: ..., replyTo: ..., attachments: [DVMailAttachment('invoice-42.pdf', bytes)])`, on every provider: Resend, SendGrid, Postmark and SES in their own fields, Mailgun as multipart form data when there is a file, SMTP as `multipart/mixed` with each file in base64 at 76 characters a line. A blind copy is an SMTP envelope recipient only and appears in no header. The media type comes from the file name unless given, and a name with a line break, a quote, `/` or `\` is refused when the attachment is made, so it cannot start a header on any provider. A message without them is sent byte for byte as before.
- **Social sign-in is one line per provider: `DVExternalProvider.google(site: ...)`, and `.github`, `.gitlab`, `.bitbucket`, `.microsoft`, `.linkedin`, `.slack` and `.x`.** Each registers `<site>/auth/external/<id>/callback`, reads `<ID>_CLIENT_ID` and `<ID>_CLIENT_SECRET` from `DVSecrets` unless passed (a missing id fails at registration, naming the secret), carries the endpoints its provider documents, and reads that provider's own user answer. Before, an application wrote the endpoints and the profile reader itself, and two of the old `DVOAuth2Config` presets could not sign anybody in through `DVExternalSignIn`: Bitbucket answers with `uuid`, not `sub` or `id`, and GitHub's name fell back to nothing for an account without one. New `DVOAuth2Config.linkedin`, `.slack` and `.x`, and `DVOAuth2Config.clientAuthentication` (`body`, the default, or `basic`, which X requires of a confidential client). Facebook is not a preset: it documents its token exchange as a GET.
- **Fix: a pinned window that Windows put back on the operator's screen is sent to its display again.** At church on Windows (two displays, Extend) the Media-Bits projector opened on the main monitor. `DVWindow.pinToDisplay` believed the platform's "yes" and never looked again: a window asked for before Windows had made it was counted as placed, and a move onto a monitor with another scale (a laptop at 125% or 150%, the projector at 100%) is answered by WM_DPICHANGED, which Flutter applies by resizing and moving the window to the rectangle Windows suggests. The pin now reads where the window really is (`DVWindow.nativeBounds`, physical pixels) at every check and places it again when it does not cover its display (new `DVPinVerifiable`, `DVPinPlanner.covers`, `DVDisplay.physicalBounds`); a window that says yes but is elsewhere is reported waiting, not placed. On Windows, full screen puts the window again at the new scale when the first move did not land, as Flutter's own full screen does. Proven by `packages/dartvel_flutter/test/display_pin_test.dart` (Windows display lists: primary left or right or listed second, the projector at a negative origin, 125% and 150% laptops beside a 100% projector, the projector plugged in late, a window moved back) and `packages/dartvel_windowing/test/windows_fullscreen_test.dart`; on a Codemagic Windows machine with a virtual second monitor by the Media-Bits self test.
- **Sign-in, sign-up and account pages look like the app, with nothing to write.** The default pages were the same everywhere: "Sign in to your account", two fields and a button on the page colour, with the app's name, logo and words missing on a phone and a small colour card on a wide screen, so every app drew its own screen to get away from them. The default frame now takes what the app already declares: the name (`dartvel.pwa.shortName`, then `pwa.name`, `seo.siteName`, the package name made readable), the logo (`dartvel.pwa.icon`, or a monogram of the name), the colour (`dartvel.auth.brandPanelColor`, then `pwa.themeColor`), the tagline (`dartvel.auth.tagline`) and the description (`dartvel.pwa.description`, then the pubspec `description`). From 720 px it is a split hero, the brand filling one side at full height in its colour; narrower, the brand is a band across the top above the form. The headings carry the name ("Sign in to EatingToday", "Create your EatingToday account"). The old filler tagline "A place for what matters to you." is gone: Dartvel adds no copy of its own. `brandPanelBuilder` (the brand side) and `frameBuilder` (the whole screen around the form) are the two hooks, unchanged. Apps that drew their own frame only to escape the default can drop it; apps that set `DV.Auth.appearance` keep what they set. Proven by `packages/dartvel_flutter/test/auth_frame_identity_test.dart` and `packages/dartvel_cli/test/account_page_routes_test.dart`. Docs: Authentication, "Make account pages yours"; `docs/auth-forms-ux.md`.
- **`dartvel.auth.landing`: signed-out visitors at the front door see the landing page.** Somebody signed out who opened an app whose `/` is guarded met the sign-in form. With `landing: /welcome` they are sent to the landing page instead, by the client's guard (`DVAccountPages.requireSession` and the `auth` page middleware) and, on a web-server build, by the server, which follows where the guard sent the build's browser. Links deeper in still go to sign in and back. The landing page opens signed out even under a root `_guard.dart`. A value that is not a path starting with `/` is refused at build. Proven by `packages/dartvel_flutter/test/account_page_routes_test.dart` and `page_middleware_test.dart`.

- **Builds rebuild only what an edit touches, and say so.** Each compile of a web-server build is now keyed on the Dart its entry reaches (import, export, part and every conditional URI), not on every file of `lib/`. The web app never imports a backend function's source (the generator copies its body into `.dart_tool`), so a backend edit keeps Flutter's whole web compile and every route's capture; a page edit keeps the backend compile. An edit that changes only the contents of declared assets keeps the compiled app as well: the last output is restored and the new files are written over their byte-for-byte copies (fonts, added or removed assets and asset transformers still recompile). Each step prints why it ran ("Backend compile: runs, 1 input changed: .dart_tool/dartvel_backend_fn0.g.dart") or that it was kept, and the build writes `build/dartvel_build_changes.json`: each step kept or run, and which routes' server documents differ from the last build's (every route when the backend was recompiled, since a web-server binary renders on request), for a deploy to check. The directive scanner gives up on anything it is not sure of, and the step then keys on every file as before; it agrees with the analyzer on all 88,197 Dart files of this repository and the pub cache. Proven by `packages/dartvel_cli/test/source_closure_test.dart`, `build_cache_closure_test.dart`, `asset_patch_test.dart` and `build_changes_test.dart`.
- **The backend's front end compiles incrementally.** `gen_kernel --aot` parsed and checked every library of the backend, the framework included, on every backend build. The front end now runs in the SDK's `frontend_server`, initialised from the last build's kernel and told exactly which files changed (by content), and `gen_kernel --aot --from-dill` runs only the global transformations before `gen_snapshot`. A failed incremental compile is never used, and a clean build takes the same path, so an incremental build's executable and loading units are byte for byte a clean build's (`packages/dartvel_cli/test/server_compile_test.dart`, `server_kernel_test.dart`, and a `dartvel create` app built both ways). They are not byte for byte what `gen_kernel --aot` from source wrote before (the kernel reaches the global transformations by another road); the program is the same.
- **`dartvel dev` hot reloads a backend function edit into the running backend.** The backend restarted on every backend save, compiling the whole backend again. It now runs with its VM service on loopback, and an edit that changes only function bodies (the route table, the boot and the set of functions unchanged) is reloaded in place: same process, same port, new code on the next request. Anything else, or a reload the VM refuses, restarts it as before. Proven against a real Dart server by `packages/dartvel_cli/test/backend_hot_reload_test.dart`.
- `tool/deploy_site_server.sh` skips a build that is byte for byte the live release and prints what the build changed.
- **Fix: an app that sets no icon carries the Dartvel logo on every platform, not Flutter's.** The icon steps only replaced the generated platform folders' icons when the project named one, so a `dartvel create` app installed on Android (and built for iOS, macOS, Windows, the embedders) with the Flutter logo, and its web build got a monogram. With no icon art (`dartvel.icon.image`, `dartvel.pwa.icon`, a `foreground`, `assets/icon.png`), the build now draws the Dartvel badge in Dart from the brand geometry and uses it everywhere: the Android adaptive icon (brand gradient behind the white D, a monochrome layer for themed icons) and legacy mipmaps, the iOS and macOS AppIcon sets, the web favicon, manifest, maskable and touch icons, Windows' `app_icon.ico`, Linux hicolor PNGs and SVG, the Android TV banner, tvOS, webOS, Tizen and the splash. Any icon the app names still wins on every target. A layered icon on webOS and Tizen is now drawn over its background rather than as the foreground alone. Proven by `packages/dartvel_cli/test/default_app_icon_test.dart`, which compares each platform's output with `assets/brand/dartvel-badge-512.png`.
- **New: the `.dv` language, Dart with data classes, union types, `as?` and optional semicolons.** A `.dv` file becomes a plain `.dart` file beside it (`user.dv` to `user.dart`, with a header and a source map in `.dart_tool/dartvel/dv/`), so the analyzer, the compilers and Flutter only ever see Dart, and a Dart file renamed to `.dv` is unchanged byte for byte. `data class User(String name, {String? email})` gets a primary constructor, `==`, `hashCode`, `toString` and a `copyWith` that can set `null`. Tagged unions (`typedef Shape = Circle(double radius) | Square(double side)`, or `case` members in a `sealed class`) become a sealed class and final cases that Dart's `switch` checks exhaustively. Union types (`typedef Id = int | String`) become their members' common supertype; `is Id` checks each member, and a checker on the resolved Dart refuses an argument, typed variable, assignment, return or list element that is not a member, and requires a `switch` to handle every member (adding the `_` arm Dart needs). `x as? int` gives `null` instead of throwing. `dartvel build`, `dev` and `routes` lower `.dv` files first, with no `build_runner`, so pages, data models and backend functions can be `.dv`, and `dartvel dev` reloads on a `.dv` save. New commands: `dartvel create --dv`, `dartvel dv build`, `dartvel dv analyze` (errors at `.dv` lines), `dartvel dv to-dart` (leave `.dv`), and `dartvel dv lsp`, a language server over Dart's analysis server (diagnostics, hover, go to definition, references, completion, signature help) used by the new VS Code extension in `tool/dv_vscode/`. The optional-semicolon converter graduated from `experiments/dv_dialect` into the CLI and learnt one rule (a line can end in the type arguments of an `is`/`as` check). Guide: `docs/dv/README.md`. Proven by `packages/dartvel_cli/test/dv/` (.dv programs whose Dart `dart analyze` passes clean and whose output is checked, the union checker, the language server against the real analysis server, the round trip).

- **Rust port: shipping check for this release, and the version blocker removed.** Every proven port was looked for a job in shipped Dartvel to replace. The parser (the syntax check) stays live, as since 3.47.2. Nothing else goes live, because nothing shipped does its job in Dart today: no Dartvel step reads or writes kernel (the SDK's `gen_kernel` and `gen_snapshot` do), and `Uri.parse` in Rust is as fast as Dart's natively but 3.7-4.9 times slower per request once it crosses FFI and the `Uri` is still built in Dart (measured). New proof: the kernel reader and writer read the kernel of the Dart Dartvel ships (3.14.2, format 141, not 138 as recorded) back byte for byte apart from the SDK hash, the Dartvel CLI's 46 MB AOT kernel included (5.5 s against `gen_kernel`'s 76 s to make it), so the type-flow stage can ship on the current Flutter once it is ported. `rust/ROADMAP.md` now says what an engine fork would take before Impeller geometry, `display_list` and `fml` can run in apps: Dartvel ships Google's prebuilt engines and builds none of its own. Checked again on 26 Dec for the five pieces proven since (the TFA tree shaker, the constant evaluator, the Impeller tessellator, `fml`, `SkPath` and `DlPath`): the tree shaker needs the type-flow analysis that only `gen_kernel` produces until its port passes, the constant evaluator runs inside the SDK's front end, and the rest are engine code, so none has a job to drop into yet.

- **Offline backend function calls: `@DVBackendFunction(offline: true)`.** A write that is a function call rather than a row (an order priced, stock-checked and numbered on the server) had no way to work offline, so apps built their own queue on local data models. Now a call to an `offline: true` function that cannot reach the server (no network, no answer in 15 s, a gateway 502/503/504) is kept in the device's own database with an idempotency key, and the caller gets `DVCallQueued` instead of a result. Kept calls are sent oldest first as soon as `DV.Platform.network` says the server can be reached (and on a backoff), with the same key every time; a call made while others wait goes behind them. The generated route answers a key it has already answered with the first answer (`x-dartvel-replayed: 1`, scoped to tenant, person and function, kept 7 days in the app's database), so a resend after a lost answer never runs the function twice. A call the server refuses (any 4xx but 401/408/425/429) is set aside with the server's reason and the rest still go. `DV.Platform.network.queue` is the new signal: `waiting`, `oldest`, `refused` (each with `reason`), `retry`, `drop` and `watch(context)`. Not on a GET, a raw handler, a stream or a file parameter (the build says so). Proven by `packages/dartvel_core/test/offline_calls_test.dart`, `idempotent_call_test.dart`, `packages/dartvel_cli/test/backend_offline_function_test.dart` (a real generated server) and `packages/dartvel_flutter/test/network_queue_test.dart`.
- **Fix: the service worker's outbox no longer stalls behind a refused request, and no longer hands typed calls `{"queued": true}`.** Replay stopped at the first answer that was not ok and kept it first, so one request the server refused for good (a 422) held every later one back for ever. Only an unreachable server, a 5xx, 401, 408, 425 or 429 stops it now; any other 4xx is moved to a `refused` store, each window is told (`dartvel-outbox-refused`), and replay goes on. A call the outbox queued answers 202 `{"queued": true}` with `X-Dartvel-Queued: 1`, which a typed client function decoded as its result; it now throws `DVCallQueued` (`byBrowser: true`). Calls carrying an idempotency key are left to the app's own queue. Proven under node by `packages/dartvel_cli/test/pwa_outbox_refusal_test.dart`.
- **Fix: a web app opened with no network starts signed in as the last session the server confirmed.** It started signed out, so a till reloaded during an outage sent its cashier to a sign-in that could not work. The session client keeps the server's description of the session (never a token; the cookie is still the session) in the device's database (`DVRememberedSession`), uses it when the server cannot be reached, and asks the server again once the network is back; a 401 or a sign-out forgets it. Proven by `packages/dartvel_flutter/test/session_offline_launch_test.dart`.
- Checked, not a bug: an offline data model's queued write reads `pending` after a reload with no network (the store reads its log when opened). `packages/dartvel_core/test/offline_sync_state_reload_test.dart` keeps it that way.
- **New: `DV.Calls`, one-to-one audio calls over WebRTC.** `DV.Calls.audio()` gives a `DVCall`: the caller's `offer()` opens the microphone and answers a complete description, the app carries it to the other side through its own backend functions, the other side's `answer(offer)` answers one back, and the caller's `accept(answer)` connects them. Each description waits for route gathering (three seconds at most), so there is no trickle of candidates to carry. `call.watch(context)` rebuilds a widget on every state: idle, preparing, waiting, connecting, live, ended, failed, or unavailable with a plain reason in `call.problem` (no microphone, permission refused, not built for this device). Browsers use RTCPeerConnection and getUserMedia with echo cancellation and noise suppression. On Android, `dartvel: calls: true` in pubspec.yaml makes `dartvel build` write a Java bridge on Stream's WebRTC build (`io.getstream:stream-webrtc-android:1.3.10`), declare RECORD_AUDIO, MODIFY_AUDIO_SETTINGS, INTERNET and an optional microphone, ask for the microphone when the call starts, and play through the speaker; all of it comes back out when the setting is removed. iOS, macOS, Windows and Linux answer `unavailable` for now.
- **New: `dartvel.android.tv: true` lists an Android app on the Android TV and Google TV home row.** The build adds a LEANBACK_LAUNCHER filter beside the phone's launcher one, a 320x180 banner drawn from the app's icon (or the icon itself when the project has none), and declares leanback and the touchscreen optional so the store offers the app to TVs. It does not make the app the home screen (that is `dartvel.android.launcher`), and with both on nothing is declared twice.
- **Fix: `.fill()` on a `DVText` takes the room a row or list leaves, and a debug build names a `.fill()` or a grid that cannot lay out.** A `DVText` with `.fill()` (`DVText('Name').align(.centerLeft).fill()`) builds the same `Expanded` a filling `DVBox` does, but a row took it for a plain child and stacked it where an `Expanded` cannot go, so it drew a grey box in release. A row and a list now treat any primitive with a modifier chain as a filling child. Mistakes that still cannot lay out used to show only as a grey box in release and Flutter's "RenderFlex children have non-zero flex but incoming height constraints are unbounded" in debug, naming nothing the application wrote; a debug build now says which box and what to write instead: `.fill()` on a box that is not the direct child of a `DVBox.list` or `DVBox.row` (a grid cell, inside `.align(...)`), a filling child of a list inside something that scrolls or of a row inside a horizontal scroll, and a `DVBox.grid` inside a `DVBox.row` with no width (give it `.fill()` or a `.width(...)`). The checks run only under `assert`. Proven by `packages/dartvel_flutter/test/layout_diagnostics_test.dart`.
- **Fix: generated data models keep `required` on a nullable field the model marks required, and the GraphQL save takes enum values.** `required final String? courier` became an optional parameter, so a caller could leave out what the model insists on; it stays required now. The generated `save<Model>` GraphQL mutation cast an enum argument (`args['kind'] as Kind`), which threw on every save because an enum arrives as its name; enums, nested data models and lists are now read from their JSON the way `fromJson` reads them. Proven by `packages/dartvel_cli/test/model_constructor_optional_test.dart`, `model_enum_json_test.dart` and `model_list_shadow_test.dart`.
- **Linux media controls: a Dartvel player is on MPRIS.** On Linux the now-playing surface was empty, so GNOME's and KDE's media controls, the lock screen, `playerctl` and a headset's buttons could not see or drive a Dartvel player. The Linux media binding now publishes `org.mpris.MediaPlayer2` on the session bus while something plays (title, artist, album, length, position, play/pause/stop/seek) and releases the name when it stops; a desktop with no session bus only loses the controls. Nothing to add to an app. Proven against a private `dbus-daemon` by `packages/dartvel_flutter/test/linux_mpris_test.dart`.
- **`dartvel.billing` takes several providers, and the customer chooses.** An application could name one provider, so offering Paystack and Flutterwave side by side (common in Nigeria) meant building the second one by hand, with its own key handling and webhook check. `provider:` stays the default, and `providers:` lists the others, by name (`providers: [flutterwave]`, with that provider's default key variables) or each with its own `prices` and the names of the variables holding its keys (`flutterwave: {prices: {pro: "41234"}, apiKey: LMS_FLW_SECRET_KEY, webhookSecret: LMS_FLW_WEBHOOK_HASH}`). Entitlements, `successUrl`, `cancelUrl` and `referencePrefix` are the application's and declared once; a key pasted into an entry, a setting an entry does not take, or the default's settings written in two places stop the build with DV-BILLING-001. `DV.Billing.providers` lists what a checkout page offers and `DV.Billing.availableProviders` those whose keys are set; `checkout`, `checkoutOrder`, `orderStatus`, `refundOrder`, `invoices` and `recordUsage` take `provider:` (the default without it), and a provider the application does not take is refused before anything is sent, even when its keys are in the environment. `DV.Billing.handleWebhook(body, headers, provider:)` verifies with that provider's declared secret, never its default variable, and `hasEntitlement` asks every provider whose keys are set, so a plan paid through Flutterwave counts while Paystack is the default. A block with one provider reads, generates and behaves exactly as before.
- **Docs: the payment-webhook sample marks a `Purchase` paid.** The sample's data model was named `Order`, and the docs samples already have an `Order` policy class, so the generated barrel and the policy exported the same name and the sample did not analyze (`The name 'Order' is defined in the libraries ...`). The backend-functions page shows the renamed model.
- **Ads: `dartvel.ads`, `DVAdSlot` and `DV.Ads`.** Google AdSense on the web and AdMob app IDs for Android and iOS, under the consent policy. `dartvel.ads.consent` names the `dartvel.analytics.consent` category that decides it (DV-ADS-001 when the policy does not declare it), and every ID is checked by its shape before anything is generated. A `DVAdSlot` reserves its height plus a caption line on every target, so nothing moves when an ad arrives, and holds nothing (or what `beforeChoice` draws) until the visitor has chosen; the server-rendered document only ever has the labelled, empty box. On the web the AdSense script loads once, `async`, after the choice, with `requestNonPersonalizedAds` on a no. The build writes the AdMob app ID into the Android manifest and the iOS Info.plist in a marked block; the Google Mobile Ads SDK is not linked yet, so on Android and iOS a slot draws the banner `DV.Ads.useAdMobBanner` installs. `DV.Ads.choose`, `openChoices` ("Ad choices") and `useConsent` (a certified consent tool) complete it.
- **Fix: a recording or stream keeps its frame rate when the picture is still, and a dropped stream comes back by itself.** The widget recorder pushed a frame only when the capture produced a new one, so a still programme streamed below its configured rate and the receiving end dropped it; it now pushes one frame per tick whatever the capture managed, and reconnects a stream that was dropped.
- **Fix: a locked sign-in says it is a lock and how long it lasts.** After a few wrong passwords the right one was refused for 15 minutes with a bare 429 `too_many_attempts`, so a sign-in screen could only say "try again later" (or, as two of our apps did, "wrong password"), and nothing in the log said a lock had begun. The 429 now carries `retryAfter` (seconds) and a `Retry-After` header; `DV.Auth` on a device throws a `DVVelocityRefusal` with that wait, whose `message` reads "Too many tries. Wait 15 minutes." (a non-numeric `retryAfter` is ignored). The server logs one `auth.locked` warning (`DV-EDGE-005`) when a lock begins, with the scope, the budget and the wait, never the address, the client address or the password. An address with no account is locked in the same words for the same time, and `DVLockedOut` is still announced at every refused attempt, with the same wait. Proven by `packages/dartvel_core/test/sign_in_lockout_test.dart` and `packages/dartvel_flutter/test/sign_in_lockout_client_test.dart`.
- **Fix: a page can name the types `DV.Http` takes, returns and throws.** `DV.Http` is on the `DV` a page already has, but `package:dartvel_flutter` did not export `DVHttpHostConfig`, `DVHttpRetryPolicy`, `DVHttpBreakerPolicy`, `DVHttpHost`, `DVHttpStub`, `DVHttpFake`, `DVHttpCall`, `DVHttpFixture`, the streamed transport types or the `DV-HTTP-00x` exceptions, so a page that declared a host or caught a timeout was refused ("The name 'DVHttpHostConfig' isn't a class") until it also imported `package:dartvel_core`. The barrel now exports all fifteen. It still does not export `Response` and `Headers`: `package:http` has classes with the same names, and a page importing both would get an ambiguous name, so a response is read through inference (`final response = await host.get('/geocode');`). Proven by `packages/dartvel_flutter/test/http_surface_test.dart`.
- **Fix: "Sign in with" (`DVExternalSignIn`) works on a tenant's subdomain.** The provider sends everybody back to the one callback registered with it, on the bare host, where the state cookie set on the tenant's host (`__Host-`) is not sent, so every sign-in started on `grand.example.com` failed with `state_mismatch`; had it gone through, the person would have been signed in, and the application's `onSignedIn` hook run, on the bare site rather than their tenant. A start on a subdomain of the callback's host now records where it started, the callback there forwards the provider's answer to that host's own callback, and the sign-in finishes there: state cookie checked, session on the tenant's host, `onSignedIn` running as the tenant. Only a subdomain of the callback host is ever sent the code, and a forwarded answer opened in a browser that did not start the sign-in is still refused. Nothing to register with the provider. Proven by `packages/dartvel_core/test/external_sign_in_test.dart` (on tenant subdomains).
- **Each tenant's own address: `dartvel.tenancy.siteUrl`.** A subdomain-per-tenant application had one site URL, so every absolute link the framework made named the bare address: a tenant's password-reset mail sent its people to the bare site, and a tenant's pages gave the bare site as their canonical link, Open Graph URL and structured data, with a sitemap listing the bare site's pages. `siteUrl: https://{tenant}.example.com` under `dartvel.tenancy` is the tenants' address (`DV.Tenants.siteUrl`, `siteUrlFor(id)`); signed links (password reset, e-mail confirmation), server-rendered pages and `/robots.txt` and `/sitemap.xml` on a tenant's host use it, and the default tenant keeps `dartvel.seo.siteUrl`. A tenant id that cannot be a host label (from a header or a query) makes no address and the link stays on the site's. Applications that rewrote reset links themselves can drop that. Proven by `packages/dartvel_core/test/tenant_site_url_test.dart` and `packages/dartvel_shelf/test/ssr_tenant_test.dart`.
- **Fix: `tenancy.source: subdomain` resolves the tenant on the web-server binary.** The server builds each request's URL from the address it is bound to (127.0.0.1 behind nginx), and the tenant was read from that URL's host: an address, so every request of every subdomain ran as the default tenant and the documented `source: subdomain` setup could not work on a real deployment. The tenant is now read from the `Host` header the visitor sent, or `X-Forwarded-Host` from a proxy `dartvel.server.trustedProxies` trusts (from anyone else it is ignored, since it would let a client name any tenant). Applies to backend functions, server-rendered pages and every generated endpoint. An application that set `DVTenants().configure(resolver: ...)` only to read the Host header can drop it, which also stops the rendered-page cache varying on every header. Proven on the real server by `packages/dartvel_shelf/test/tenant_host_header_serve_test.dart`.
- **Fix: numpad keys no longer log an error on every press in a web build.** Pressing `-`, `+`, `/` or `*` on the numeric keypad logged an uncaught `Exception: Exception` (wasm) or `TypeError: Cannot read properties of null` (dart2js) on every page, a field focused or not; the key still typed. Flutter 3.50's web engine looks a key up by its `key` and `location` and throws when its table has nothing there, and Chrome sent the numpad key-up as location 1 (every puppeteer test that typed "-" hit it, and so did dartvel.dev). The `flutter_bootstrap.js` a build writes now sets a key event's location from its physical key (`code`: `Numpad*` is the numpad, a modifier's `Left`/`Right` is that side) before the engine reads it; every other key is left as the browser sent it. Nothing to change in an application: rebuild. Proven by `packages/dartvel_cli/test/wasm_bootstrap_test.dart` and in Chrome against the engine (4 errors before, none after, wasm and dart2js).
- **The server's `DV` has `DV.Database`, `DV.Secrets`, `DV.Http`, `DV.Jobs`, `DV.Queues` and `DV.Privacy`.** A backend function, a job, a policy and a cron handler run without Flutter, so they use `package:dartvel_core/dv.dart`'s `DV`, which lacked these: a sample copied from a page into a backend function failed with "The getter 'Secrets' isn't defined for the type 'DV'", and server code wrote `const DVSecrets()`, `const DVHttp()` and `const DVQueues()` instead. They are now the same objects the Flutter layer's `DV` returns: `DV.Privacy` is the configured privacy runtime and throws naming `DARTVEL_PRIVACY_KEY` until it is set, and `DV.Jobs` and `DV.Queues` are one queue. Proven by `packages/dartvel_core/test/server_dv_surface_test.dart`.
- **A page can answer with a redirect: `DVPageData.redirect(DVRoutes.start)`.** A page could not send the browser elsewhere from the server, so a dead link (an expired TV pairing, a guest link for a stay that ended) could only be a 404, and hotel-dv had nginx turn those 404s into a 302 to `/start`. A page's data function (`dartvelRoutePageData` in `lib/backend/page_data/index.dart`) now returns `DVPageData.redirect(target, status: ...)` with a typed route target: the server answers with that status (`DVRedirectStatus`: 301, 302 by default, 303, 307, 308) and a real `Location` (`no-store` for a temporary one; on the owning host's public address under `dartvel.hosts`). A target that is not a path of this application is refused, so it cannot become an open redirect. A function for the `/404` pattern is asked about every path no route serves, so the not-found route can redirect too; answering null keeps the not-found page. The web-server binary and the `dartvel serve` preview answer the same. `DVRoutes` is now also generated into `routes.g.dart`, with no Flutter in it, and exported by `dartvel_server.dart`, and `DVRouteTarget` lives in `dartvel_core` (still exported by `dartvel_flutter`), so server code names routes the typed way. Not covered: a `dartvel build web` site on static hosting runs no Dart per request; a page already open in the app navigates in the app; with `streaming: shell` the head is sent before the data, so no redirect is possible there. Proven by `packages/dartvel_shelf/test/ssr_page_redirect_test.dart`, `packages/dartvel_cli/test/web_server_page_redirect_test.dart` and `packages/dartvel_cli/test/server_routes_generation_test.dart`.
- **Fix: closing a window no longer breaks on a throwing fence or destroys the window too early.** A closed window's native window is destroyed only after the engine has rastered a frame without it, and a fence that throws as it is called no longer stops the close.
- **Fix: Tab straight after typing keeps what was typed.** On the desktop shell, Tab pressed right after typing moved focus before the last keys reached the field, so the end of the text was lost; Tab now waits for exactly the keys typed before it (not ones typed after), and the keyboard watcher is put back on every shell after a keyboard reset.
- **Fix: a camera another app still holds is opened again instead of failing at once.** Opening a busy camera device now retries with a growing wait before it gives up, so a camera box that starts while the previous user is releasing the device gets its picture.
- **Fix: `dartvel_cli` compiles again.** `dartvel db migrate` printed the tables rebuilt to be keyed by tenant and id from a `rekeyed` list that the CLI's own `DVMigrationReport` did not carry, so every command, `dartvel routes` and `dartvel build` included, failed to compile on main. The report now carries it from the schema report.

- **Publish to Google Play with nothing installed, with your store text.** `dartvel deploy --store play` no longer runs fastlane (Ruby and a gem on every machine that published). It talks to the Google Play Developer API itself, from Linux, macOS or Windows, with the service account key `dartvel.deploy.stores.play.credentials` already names. One edit carries the App Bundle, the store text and the release on its track, and is committed only when every step worked and deleted when one failed. New:
  - **Store text in the repository.** `store/<language>.arb` (`store/en-US.arb`, `store/fr-FR.arb`), in the ARB format the app's own strings use: `title`, `shortDescription`, `fullDescription` and `releaseNotes`, each optional. The listing fields update that language's Play listing (fields a file leaves out stay as they are) and `releaseNotes` goes on the release. A misspelt key, a file not named for a language, or text over Play's limits (30, 80, 4000 and 500 characters) stops the command before the upload, not after. Expo Metadata does not cover Google Play.
  - **Staged rollout.** `rollout: 10` under `dartvel.deploy.stores.play` releases to 10% of users; a value outside 0-100 is refused, not clamped.
  - **A new app's first upload works.** While Play still holds an app as a draft it takes only draft releases, so the release is made as a draft and the command says to finish the listing in the Play Console.
  - `--dry-run` says what would be published (package, track, rollout, languages, key) and sends nothing.
  Play now needs the application id (`dartvel.app.id`), which the build already requires; a project without one is refused before the upload, naming the fix. App Store Connect, TestFlight and Firebase App Distribution are unchanged. Proven by `packages/dartvel_cli/test/play_publish_test.dart`, `store_texts_test.dart`, `store_plan_test.dart` and `deploy_store_test.dart`, and from a `dartvel create` project against Google's real token endpoint. Docs: Servers and deploying, "Publish to the app stores"; `docs/compare/expo.md` compares Dartvel and Expo row by row, with sources.
- **A module switched on or off per tenant.** Module state was one setting for the whole application, so a multi-tenant application could not let a tenant turn a feature off for itself. `DV.Modules.disable(id, tenant: ...)` and `enable(id, tenant: ...)` switch a module for one tenant; `DV.Modules.isEnabled(id)` (and with it the 404 gate in front of the module's pages and backend functions, its menu links and cards, and the states the app in the browser is sent) answers for the tenant of the request, and `isEnabledFor(id, tenant)` for any. Requirements are kept per tenant. Off for the whole application is off for every tenant; install, upgrade and remove stay application-wide. The switches are kept in `dartvel_module_tenant_state` (the database store) and survive a restart; a store that is not a `DVModuleTenantSwitchStore` keeps them until the process restarts. `DV.Tenants.remove` forgets a removed tenant's switches. Studio's module screen still switches for the whole application. Proven by `packages/dartvel_core/test/module_tenant_switch_test.dart`.
- **Fix: a table made tenant-scoped with rows in it is keyed by tenant and id.** Adding `tenantScoped: true` to a data model with rows (`dartvel db migrate --tenant <id>`, or the web-server binary on start) added and filled `dv_tenant` and the unique (dv_tenant, id) index but kept the `id` primary key of the old table, so a second tenant's row with an id another tenant had (a settings row, demo ids) was refused, or with last-write-wins landed on the other tenant's row. The single-column key is now dropped (SQLite rebuilds the table with its rows in one transaction; PostgreSQL and MySQL drop the constraint), as a table made scoped from the start has none, and migrate reports it. Applications that rebuilt such tables with their own tool can drop it. Proven on SQLite by `packages/dartvel_core/test/generated_schema_test.dart`; the PostgreSQL and MySQL statements were not run against a live server.
- **`DV.Tenants.remove(id)`: close a tenant.** Removes the tenant's rows from every tenant-scoped data model's table, its sessions (`DVSessions.eraseTenant`, every driver: memory, database, Redis) and its Studio grants, and answers how many rows went. A module's tables are included under the names its mount gives them, in whichever database it keeps them (`database-isolated` modules too, `remote` ones have none here). Accounts stay: they are the application's, and a person may work for two tenants. The default tenant is refused, and so is any isolation but shared-database. A table that kept its rows makes `remove` throw before sessions go, so it can be run again. A session store an application wrote itself has to implement `deleteForTenant`. Proven by `packages/dartvel_core/test/tenant_remove_test.dart` and the session driver contract in `auth_sessions_test.dart`.
- **Fix: a mounted module registers its tenant-scoped tables.** Every module's generated client registered an empty set (its table names are its mount's decision), so in an application whose data models live in modules the unscoped-raw-SQL check never refused a report over a module's table, and nothing could list a tenant's tables. A module now registers its own names by its id (`dvRegisterModuleTenantScopedTables`) and the runtime resolves them through the mount (`store_orders` for a schema-isolated module). Regenerate (`dartvel build`). Applications that read `dv_tenant` tables out of the database to close a tenant can call `DV.Tenants.remove` instead.

## 3.50.11 — 2026-12-24

- **Fix: a text button is pressed anywhere on its box, not only on its words.** `DVText('...')` with `.onTap()` and any box styling -- padding, a fill, a border, a width, `.minimumTapTarget(...)` -- built its press around the bare words and drew the box round the outside, so a click or tap on the padding, the background or the border did nothing, in the app and in the server-rendered page alike: the button's semantics node, which a screen reader focuses and which the SSR-first document turns into the clickable element, was the size of the words too (dartvel.dev's "On this page" entries: a click 3 px above the words did nothing, on the words it scrolled). The box is now drawn inside the press, as `DVBox` and Flutter's own buttons have it, so the whole box takes the press and the control's node is the box. The name, the tooltip, Tab order, Enter/Space and the focus ring are unchanged, and the text is the same text. A margin, as on `DVBox`, is part of the pressed box. Nothing to change in an application: rebuild. Proven by `packages/dartvel_flutter/test/pressable_text_hit_area_test.dart`.
- **Fix: a button whose semantics node is the whole screen no longer covers the server-rendered page.** A control whose node merged into the page's (a `Semantics` that is not a container) has a box the size of the screen on the semantics host while the app paints its words somewhere small. Having words of its own it was placed at that box, and with the pinned-chrome change above it was pinned and lifted over every other control: on dartvel.dev at 1366 the header's "Search the site" took every click on the server page, links and buttons included. Such a control is now placed at the words it paints, which is where a visitor sees and presses it; a screen-sized control with no words stays a reader control as before. dartvel.dev's search button is also a node of its own now. Proven by `packages/dartvel_core/test/ssr_first_layout_test.dart`.
- **Fix: a "Sign in with" link works from the keyboard and from a screen reader.** Every same-origin link was routed inside the app, including `/auth/external/<id>/start` and `/auth/external/<id>/callback` (3.50.10). Activating a `DVExternalSignIn` link with Enter or a screen reader, or clicking the server-rendered copy of it before Flutter took over, became a client-side route to a page that does not exist, and the sign-in never reached the server; only a mouse click on the Flutter button worked. Those two paths now always go to the server. A page whose path only begins like them is still routed in the app. Rebuild to get it.
- **Security fix: the web-server no longer sends its routes manifest.** `GET /dartvel_routes.json` returned the server's whole routes manifest (16.5 MB on dartvel.dev) with every route's server-rendered document. No page fetches it; the server reads it to render pages. It is now answered with the site's 404, like any path the site does not have, and pages are still rendered from it.
- **Faster page-edit builds.** A one-page edit re-reads only the routes that ran the changed code: on dartvel.dev a one-sentence edit to the features page re-read 3 of 81 routes instead of all 81, the read went from 320-386 s to 39 s and the whole build from 785-886 s to 392 s, with every semantics tree, layout capture and server-rendered document byte-identical to a build from an empty capture cache. Flutter's bootstrap hashes of the app's code files, the link-preview cards' code hash and the files the build writes after the read no longer key every route. The routes manifest, which only the server reads, is packed at brotli 9 instead of 11 (76.5 s to 4.5 s per page-edit build); every file a browser downloads stays at the highest level. Measurements in docs/build-performance.md.
- **Fix: the server-rendered page keeps a header and a bottom bar fixed, as the app does.** Before Flutter took over, everything inside the page shell scrolled with the document, including what the layout keeps outside the page area: dartvel.dev's header scrolled away on the server page, and a bottom bar would have too, while after the handover they stayed put. The paint snapshot now counts the shell's scroll view as the page's scroller only while it scrolls, and reports the region the app scrolls the page in (`pg`). What is outside that region is pinned (`position: fixed`) and stacked over the page, which scrolls under it, with the screen's background drawn again on the bands outside the region, so a translucent header (sigmadev.digital's is 96% white) shows the background behind it as in the app, never a scrolled row; the document's scroll ends with the last row above the bar, where the app's ends; and `scroll-padding` keeps anchors, find matches and focused links clear of the header and the bar. The page is still the document, so find, selection, Tab, screen readers, back/forward and anchors work as before, and a header the app scrolls with the page (a layout with no `Expanded`) still scrolls. Captures are taken again (capture version 8). Nothing to change in an application: rebuild. Proven by `packages/dartvel_flutter/test/paint_snapshot_fixed_chrome_test.dart` and `packages/dartvel_core/test/ssr_first_layout_test.dart`.
- **Fix: an Android app declares only the permissions its code uses, and no component guarded by a system-only permission.** ChopDesk's 3.50.10 App Bundle carried five permissions it never asked for, and two components Google Play flags. Each is now tied to the code that needs it (`packages/dartvel_cli/test/android_manifest_permissions_test.dart` asserts the exact set for each case):
  - **`DVCameraControls.photo`: a camera box that only takes pictures.** Shutter, switch lens and flash; no record button and no torch. `DVBox.camera(controls: .photo, onPhoto: ...)` gets CAMERA and not RECORD_AUDIO, as `controls: .none` already did. The standard controls still have a record button, so they still get the microphone.
  - **USE_BIOMETRIC only for code that uses `DV.Biometrics`** (or `biometrics` under `dartvel.android.permissions`). It was written into every build. The getter every generated facade declares does not count, nor does a comment. Without the permission, `DV.Biometrics.canAuthenticate()` on Android answers false instead of reaching a system service that throws.
  - **FOREGROUND_SERVICE, FOREGROUND_SERVICE_MEDIA_PLAYBACK, WAKE_LOCK and the media service only for background playback**: `background: DVBackgroundPlayback.audio` or a `DVMediaSession` on a player. A sound played in the foreground (a kitchen bell, a click) gets INTERNET and nothing else (the WAKE_LOCK line ExoPlayer's own library manifest carries is removed too), so it no longer has to justify a media-playback foreground service to Google Play. A player that asked for background playback without them already paused in the background and said so (DV-MEDIA-103).
  - **No DUMP or BLUETOOTH_PRIVILEGED guards.** androidx.profileinstaller's `ProfileInstallReceiver` (guarded by DUMP, which only adb and benchmark tools use; a store install's profile comes from its startup initializer) is removed from every build with `tools:node="remove"`. media3's `BluetoothValidationActivity` (guarded by BLUETOOTH_PRIVILEGED) is removed unless the app is a background player, which is what it lists the app to Bluetooth as.
  Native folders are generated, so rebuilding is all an app needs; an app with a photo box switches to `controls: .photo`.
- **Fix: a page in a layout that fills the screen scrolls, and gets its "To the bottom" button.** A layout that puts its pages in an `Expanded` over a bottom bar (or otherwise fills the screen itself) made the page shell step aside, and a page in that area that does not scroll by itself, such as a plain tall `Column`, then had nothing to scroll it: its rows were cut off at the bar and it had no jump button. The generated router now puts every page in a scroll view of its own under its layouts (`DVPageBody`). It scrolls the page in its space when the shell does not, with the button at that space's bottom right, above the bar; wherever the shell scrolls the page (a layout with a header and no `Expanded`, no layout) it steps aside, and the shell reads the page's fit straight through it, so which one scrolls is decided as before. A page that scrolls itself is still not scrolled twice, a screen reader still sees one scroll container, the keyboard (End, Page Down) reaches the last row, and `@DVPage(scroll: false)` still turns it off. Nothing to change in an application: regenerate (`dartvel build`). Proven at 390 points (`packages/dartvel_flutter/test/page_scroll_layout_expanded_test.dart`).
- **Fix: the "To the bottom / Back to top" button no longer covers the last tab of a bottom navigation bar.** It sat 20 points from the bottom right of the window, so on a phone it hid the last tab of almost every Dartvel app with a `NavigationBar`, `BottomNavigationBar` or a tab bar under its page, and sat in the home indicator's gesture area. It now sits 20 points in from the bottom right of the scroll view it moves, which ends above any bar the page has below it, and above the safe area (and above a bar drawn over the page with `extendBody`, which the scroll view gets as bottom padding). A page with nothing under its scroll view, such as a desktop site, keeps the button where it was. Both places that draw it, the page shell and `DVPageScrollFrame` on its own, place it the same way; the server-rendered document draws its copy from the captured layout, so it moves with it. Its tooltip and accessible name are unchanged. Proven at 390 points with a home indicator (`packages/dartvel_flutter/test/page_scroll_bottom_nav_test.dart`).

## 3.50.10 — 2026-12-23

- **Fix: a functional widget's function-typed parameter compiles beside a helper that takes a function.** When the widget's file also declared a top-level function with a function-typed parameter (`void onFirstBuild(BuildContext context, Future<void> Function(String) load)`), the scan for the file's own top-level names read that parameter list as a declaration named `Function`, and every function type in the file's widgets was written with the file's import prefix: `required final void w0.Function(String message) onAction`, which does not compile. Reserved words and `Function` are never treated as the file's names now, so the parameter is written as declared. Applications that switched such a parameter to a typedef (`ValueChanged<String>`) to get around it can switch back.
- **Security fix: deleting the first-run owner's account forgets them on the first-run record.** `dv_first_run_owner` kept the deleted owner's account id and e-mail address after `POST /auth/account/delete` (or the sweep that finishes a scheduled deletion) removed the account, and `initial-owner-password.txt`, which carries the address and the printed password, stayed beside the database when the owner had never changed it. The record now keeps the account's privacy pseudonym in place of the id and no address, and the file is removed (`DVFirstRunOwner.forget`). The record stays rather than going, so the application still counts as having had a first run: Studio's owner-only actions stay refused to everybody, as they were, rather than opening to every operator granted Studio. Somebody else deleting their account leaves the record alone.
- **Security fix: deleting an account removes its Studio grants.** A deleted account's rows in `dv_studio_grants` stayed behind, on every tenant it had been granted, so the deleted id stayed on the list of the application's operators (`dartvel admin list`, Studio's own access screen) and anyone reading the table could tie it to the person. `POST /auth/account/delete` and the sweep that finishes a scheduled deletion now take every grant of the account away (`DVStudioGrants.revokeAll`), before the account itself is removed, so a failure there leaves a deletion that can be tried again. During a scheduled deletion's grace window the grants stay, since signing in cancels the deletion.
- **Security fix: deleting an account erases its sessions, not only revokes them.** When an account was deleted (`POST /auth/account/delete`, or the sweep that finishes a scheduled deletion), its sessions were marked revoked and stayed in the session store under the person's id, each with the device, the place and the times it recorded, so anyone who could read the store could still see where and when the deleted person had been signed in. They are now removed, from every driver (memory, database, Redis): `DVSessions.erase(userId)` over the new `DVSessionStore.deleteForUser`. A session store an application wrote itself has to implement `deleteForUser`. A sign-out, a revoked device and the grace window of a scheduled deletion still only revoke, since the account is still there.
- **Fix: a backend function returning the app's own data model compiles in the client again.** Since 3.50.9 a function file that imports `dartvel_server.dart` (which exports `models_server.g.dart`) and returns or takes one of the app's data models generated a `functions.g.dart` that imported `models_server.g.dart` beside `models.g.dart`, so the web build failed with "'OrderLine' is imported from both". The client imports the app's models only from `models.g.dart`.
- **Sign in with another site's accounts: `DVExternalSignIn`.** Any OAuth 2.0 provider that issues authorization codes with PKCE (a partner's WordPress, Google, GitHub) can sign people in. Register a `DVExternalProvider` (id, button label, `DVOAuth2Config`, optional `availabilityUrl`) in a server `@DVBoot` step; the generated server serves `GET /auth/external`, `/auth/external/<id>/start?return=/path` and `/auth/external/<id>/callback` (outside `apiBasePath`, so the callback registered with the provider never moves) whenever the application has accounts, and keeps links in `dv_external_identities`. The first sign-in opens a local account linked by the provider's subject, never by e-mail (an address a local account already has is refused with `email_in_use`; signed in, the same link connects the two). The session is the password sign-in's cookie, a second factor is still owed, the state is a single-use `__Host-` cookie bound to the browser (login CSRF), the return path is same-origin only, errors come back as `external_error=<code>` with nothing echoed, starts are limited per source, and a provider whose `availabilityUrl` does not answer 2xx sends people back with `provider_unavailable` instead of to a dead page. `DVExternalSignIn.startPath` (exported to Flutter) is the button's link; `onSignedIn` lets the app make its own row and role, `DVExternalSignInRefusal` refuses, `available`, `identitiesOf` and `unlink` serve the pages.
- **Security fix: the privacy request log no longer keeps a deleted account's id.** When an account deleted itself (`POST /auth/account/delete`, or the sweep that finishes a scheduled deletion), the erasure was logged with `requested_by` set to the account's own id, so `dv_privacy_requests` and its change log kept the erased person's id beside the pseudonym that replaces it, and anyone who could read that log could tie the erasure back to the account. A subject asking about themselves is now logged by the same keyed pseudonym as the subject; a request made by someone else (a DPO, an operator) still names them. Existing rows are fixed when the server starts (`ensureSchema`): a requester whose pseudonym is the row's subject is replaced, in the row and in every change-log entry of it.
- **Studio: the App icon page.** `/__studio/platforms/icon`, listed on the Platforms screen, shows the app icon as each platform shows it: Android round, squircle, themed (with a monochrome layer), legacy and the TV banner; iPhone and iPad; macOS; Windows; Linux; the installed web app's maskable icon and the browser-tab favicon; Apple TV's layered icon; the webOS tile; Tizen. The build draws the previews with the same code that draws the icons, from the same `dartvel.icon` settings, into its graph, so what Studio shows is what ships; the page lists those settings and which platforms override them. Server-rendered like every Studio screen: each preview is an `<img>` from `/__studio/api/platforms/icon/<id>.png` (same-origin, so an application's own Content-Security-Policy does not block it) whose alt text and caption name the platform and shape. Read-only; the icon is changed in `dartvel.icon`.
- **Fix: a password field's eye shows in the server-rendered page, not a grey empty square.** In the SSR-first document the "Show password" button is placed over the eye the app paints, and it kept the browser's own button fill and border, so a sign-in page showed a grey square at the end of the password field until Flutter took over (ChopDesk's sign-in on 3.50.9, about 1 to 3 seconds). The laid-out button is now transparent, with no border or padding: the app's own eye shows through in its own colour, light and dark. The button is still the Tab stop, keeps its name, tooltip and focus outline, and still shows or hides the password before the app has loaded. The page a reader without scripting gets is unchanged.
- **One icon config for every platform: `dartvel.icon`.** `image`, `background` (a colour or an image), `foreground`, `monochrome` and `svg`, read by every build, with `dartvel.<platform>.icon` overriding any key for one platform (`dartvel.android.icon` from the entry below is one of those). `image` is the app icon when `dartvel.pwa.icon` is not set. What each build now draws from it: the web build writes `favicon.ico` (16, 32 and 48; browsers ask for it whatever the page links) and, with layers, maskable icons whose 80% safe zone holds the foreground's safe circle over a full-bleed background; iOS takes the layers as an opaque full-bleed icon; macOS cuts a full-bleed icon, or the layers, to Apple's 824/1024 rounded square with its margin and shadow (an icon already drawn with its own shape is kept as drawn), where it used to show a square tile among rounded ones; Linux installs hicolor PNGs at 16 to 512 and the SVG instead of one 256 PNG, and deb, rpm, flatpak, snap and AppImage still take the 256 PNG as their single icon; a home app (`dartvel.android.launcher: true`) gets a 320x180 Android TV banner drawn from the icon in place of the square icon squeezed into 16:9. The targets built through a vendor embedder get the icon too, written after the embedder's scaffold and before it packages, over the vendor's placeholder: tvOS every image the app icon brand assets name (layered app icons with an opaque back and the icon on a transparent front, and the top shelf images, which flutter-tvos names but does not ship), webOS `meta/icon.png` 80x80 and `largeIcon.png` 130x130 named in `appinfo.json` with the app's name as its title (it was "Flutter <package> app") and the background as `iconColor`, and Tizen the icon `tizen-manifest.xml` names at 512x512, or 512x423 with `--device-profile tv`. Not built yet: MSIX tiles (Dartvel builds no MSIX), a Studio preview.
- **Fix: an Android app asks for the microphone only when it can record video.** `dartvel build android` added RECORD_AUDIO to every app with a camera box, so a QR scanner shipped a microphone permission it never uses, which Google Play asks about and the Data safety form would have to declare (Dartvel Authenticator 1.0.2). The microphone is now added only when the code calls `recordVideo(...)` or has a camera box with the standard controls (they include a record button); `DVBox.camera(controls: DVCameraControls.none)` gets the camera alone. Recording still asks for the microphone at run time and records silently when it is refused.
- **Fix: Android apps fill the launcher's shape with their icon.** `dartvel build android` wrote only legacy `ic_launcher.png` mipmaps, so a launcher that masks icons to a circle (Samsung One UI, Pixel) shrank the picture onto a white plate: Dartvel Authenticator showed as a small rounded square in a white circle on a Galaxy A37 while other apps filled theirs. The build now also writes an adaptive icon (`mipmap-anydpi-v26/ic_launcher.xml` and `ic_launcher_round.xml`): the PWA icon inside the 66dp safe zone of a 108dp foreground layer at every density, over `dartvel.pwa.backgroundColor`, else `themeColor`, else white. New `dartvel.android.icon` settings take the layers an app draws itself: `background` (a colour, or an image drawn full bleed), `foreground` (the whole 108dp layer) and `monochrome` (Android 13 themed icons; an explicit foreground gives one from its silhouette). A named layer that does not exist fails the build. The legacy mipmaps stay for older Android.
- **YouTube and Vimeo play inside the page.** `DVBox.video(DVMediaSource.url(link))` with a YouTube (`watch?v=`, `youtu.be`, `shorts`, `embed`, with `t=` as the start) or Vimeo link draws that site's player: a Play button first (no video data until pressed), then the player in a `credentialless` embedded frame so a cross-origin isolated (wasm) page can show it. Off the web the press opens the video's page. Before, such a link went to the media player, which cannot open a web page as a file. `dvHostedVideoOf(link)` and `DVMediaSource.hostedVideo` read the link.
- **Charts: `DVBox.chart(DVChart.bars(...))`.** Bars from `DVChartPoint(label, value)`, scaled to the largest value, theme coloured, with a `format:` for the values. Every bar is a semantics node "label: value" under the chart's title, so a screen reader gets the numbers. Dartvel had no chart widget.
- **One application id for every platform; never `com.example`.** `dartvel.app.id` (else `dartvel.app.domain` reversed plus the name, else `dartvel.org` plus the name) is the id every native build uses: Android `applicationId` and namespace, Apple bundle ids, Linux/eLinux `APPLICATION_ID`, the Windows company, the Tizen package and the webOS id. `dartvel build` refuses android, fireos, ios, macos, linux, windows, tizen, webos, tvos and sony-elinux before generating anything while the id is missing, malformed or a template placeholder. `dartvel create` never writes `com.example`: it takes `--domain`/`--org`, else `~/.dartvel/config.yaml`, else it asks (with nobody to ask it exits 64). `dartvel doctor` reports the id and stale native folders.
- **Faster Android builds: `--arch` builds one ABI, and Gradle's build cache is on.** `dartvel build android --arch arm` (or `arm64`, `x64`) compiles the app for that ABI only. The generated Android project turns on `org.gradle.caching` and `org.gradle.parallel` unless it already names them, so a fresh checkout reuses `~/.gradle/caches`: a `dartvel create` app, all three ABIs, went from 223-288 s to 74-93 s with the same APK contents.
- **Lighter web-server rebuilds.** Each route's server-rendered document and the page theme are kept between builds (keyed by every input and the CLI's own code identity), the web output is encoded into the pack's cache as it is read, and each route is laid out once for both its document and its theme. On dartvel.dev (81 routes) a warm rebuild uses about half the CPU (229 to 126 CPU s) and half the peak memory (1.2 to 0.6 GB); documents and theme went from 102-108 s to 14-22 s. Every route's document is byte-identical to the build before. Measurements in docs/build-performance.md. Deciding which captures to reuse now hashes each app code file once per build instead of once per route (#513): on dartvel.dev the read phase went from 13-15 s to 5.6 s.

## 3.50.9 — 2026-12-22

- **Fix: a server whose database is down at start starts again.** Reading module state (since 3.50.9's module switching) stopped it with the database's error. The modules now come up as their declarations say, `DV.Modules.stateProblem` and a warning say why, and the state is read again on the next start; a change someone asks for while the database is down still reports that it was not kept.

- **Fix: an Android app whose camera box is written with a type argument gets its camera.** The build adds the Android camera (and player) code only where it sees `DVBox.camera(...)` (or `.video`/`.audio`), and it read a box written with a type argument, such as `DVBox<DVCameraController>.camera(...)`, as no camera at all, so the APK shipped without it and the box said "this target has no camera" on a phone that has one. Found on Dartvel Authenticator 1.0.1 on a Galaxy A37: its QR scanner keeps the box in a typed signal. Any type argument, nested ones included, now counts.
- **`DVCameraBox`: the type of a camera box an application keeps.** A box kept in a signal or a field needs a type, and `DVBox`'s own type argument is a list box's item type, which a camera has none of. Write `DVSignal<DVCameraBox?>` and `DVCameraBox.camera(...)` (it is `DVBox<DVCameraController>`, so `box.camera` is there); the Android build counts `DVCameraBox.camera(...)` as a camera like `DVBox.camera(...)`.

- **Fix: Tab on a `DVNavLink` with a `semanticLabel` moves the accessibility focus too.** The label excluded every semantics below the link to replace its child's text, and that dropped the focus widget's focusable and focused flags with it. On the web the engine gives an element DOM focus only when its node says it is focused, so Tab visibly reached each labelled menu link (highlight, Enter worked) while `document.activeElement` and the accessibility tree stayed on the previous control and a screen reader announced nothing (found in the CRM twin's menu). The label now excludes only the child's own semantics.
- **A backend function can read the request it is answering: `context.request`, with the body's exact bytes and the headers, so a signed webhook can be verified.** Paystack signs the raw body with HMAC-SHA512 in `x-paystack-signature`, Flutterwave's newer webhooks with HMAC-SHA256 in `flutterwave-signature`; a `@DVBackendFunction` had its decoded parameters and nothing else, so neither could be checked and `DV.Billing.handleWebhook` had no body or headers to be given. The injected `DVContext` now carries a `DVBackendRequest`: `method`, `url`, `headers` (`headers.get` ignores case), `rawBody` (a `Uint8List`, byte for byte what arrived, bytes that are not UTF-8 included), `text`, `clientAddress` (the address the sign-in limiter counts: the peer, or the client a proxy in `dartvel.server.trustedProxies` forwarded for, never a header from anyone else), `userAgent`, and `verifyHmac(header, secret:, algorithm:, prefix:)` (SHA-1/256/512 on `package:crypto`, hex or base64, constant-time, an empty secret refused). The generated handler reads the body once, under the route's body limit, and decodes the parameters from the same bytes; only a function that takes a `DVContext` keeps them. A function that takes the `Request` itself still streams its body, and its `rawBody` throws; outside a request `context.request` throws. Proven on a generated backend over HTTP (`packages/dartvel_cli/test/backend_raw_request_backend_test.dart`).
- **Fix: a `pubspec_overrides.yaml` that drops the application's own `dependency_overrides` is reported before anything is resolved.** pub reads `dependency_overrides` from `pubspec_overrides.yaml` in place of the pubspec's whenever the file names that key, even empty, and says nothing about the ones it stopped applying. An application that pinned `image: 4.10.2` (pdf needs an `archive` image 4.11 cannot use) and added the file to build against a local Dartvel resolved image 4.11.0: the web build passed and the server compile failed about ten minutes in. `dartvel build` and `dartvel dev` now print a warning naming each override the file leaves out, as `pubspec.yaml` declares it so it can be copied across, and `dartvel doctor` reports it with `[!]`. The build goes on, since leaving one out can be deliberate; an override the file restates with another value is the file's choice and is not reported, and a file that does not name `dependency_overrides` leaves the pubspec's in force and is not reported either. A file that does not parse is reported as such. Dartvel does not write this file and cannot change which one pub reads, so it reports rather than merges.
- **Fix: a data model with an `id` and a `slug` is found by its id; `find(course.id)` no longer answers null.** The generator chose the field a record is stored and found under by the same rule as the field its page route carries, slug first, so `@DVModel() class const _Course({required final String id, required final String slug, ...})` was keyed by its slug: `Course.find(course.id)` read the slug column and answered null with no error, saving a copy with a changed slug inserted a second row, and a `courseId` held by another model pointed at nothing. The key is now the `id` field, else `slug`, else the first `String` field; the page route still carries the slug (`/courses/:slug`), and the page looks the slug up itself (`where((row) => row.slug.equals(value))` in the generated `publicPage`, `WHERE slug = ?` on the server, as before), so `find` only ever takes the key. A model with a slug and no id is keyed by its slug as before. Studio's check on a model designed there follows the same rule. A model that has both now keeps its table's key on `id`: a table made by an earlier release keeps its slug primary key, which still keeps slugs unique, and Record History entries written before are under the slug.
- **Fix: a backend function's file can keep private declarations beside it.** `final Map<String, List<int>> _tries = {};` above the `@DVBackendFunction()` that uses it was left out of `.dart_tool/dartvel_backend_fnN.g.dart`, which copied only the body and the file's imports, so the backend failed "Undefined name '_tries'" only at `dartvel build`. The private top-level declarations a lowered function (or `@DVMiddleware.define`) reaches, directly or through each other, now go with it; the original stays in its file unused, so the copy is the one instance of any state. When a public declaration in the same file also reads that non-const state, the copy would split it in two, and `dartvel routes` refuses, naming the variable, the public declaration and the file.
- **Fix: a functional widget's parameters can be typed with classes and enums declared in its own file.** `@DVFunctionalWidget() Widget _ticketFields(BuildContext c, {required DVSignal<TicketDraft> draft})` with `TicketDraft` in the same file failed the web build with "Type 'TicketDraft' not found": `widgets.g.dart` imports that file only through its prefix and wrote the types bare. Parameter types and defaults from the widget's own file are now reached through the prefix (`DVSignal<w0.TicketDraft>`, `= const w0.TicketDraft()`), inside generics and function types too.
- **Fix: a page or functional widget reading a private top-level inside a string interpolation is refused at `dartvel routes`.** `'links#$_generation'` in a `@DVFunctionalWidget` slipped past the early check (a `## Unreleased

 before the name was taken for part of a longer identifier) and failed only at the web compile with "The getter '_generation' isn't defined for the type 'StaffDepartmentLabel'". It is now refused like any other private reference, naming the name, the widget and the file.
- **Fix: a backend with no database starts again.** Since the module state store (#455) the generated server read `dartvel_module_state` from a database that did not exist and stopped with "DV.Database has no configured adapter". With no database, module state is kept in memory for the run, and a warning says it is lost on restart.

- **Fix: a signed-out visitor of a page under a `_guard.dart` gets the page the app's guard sends them to, not a 401 that shows only "Loading...".** On a web-server build the server answers a signed-out request for a guarded route before the client runs the guard. It could only send the visitor to the sign-in page `dartvel.auth.pages` declares, so an application with its own sign-in page (`pages: false`, as ChopDesk's `/desk` has) got a 401 whose body was the splash and "Loading...": no document, nothing to select or read. The build now opens every guarded route in its browser, which has no session, and records where the application's own guard sent it (`signedOut` in `dartvel_routes.json`; a route with a parameter is opened with a stand-in that the server swaps for the request's value). The deployed server and `dartvel dev --release` answer a signed-out request with a `302` (no-store) to that place, which is the client's own answer, so the reader arrives at the sign-in page's server-rendered document and Flutter takes over in place. A guard that lets a signed-out visitor stay (an account page that shows a sign-in form in place) has that screen captured like a public page and sent to signed-out visitors (200, no-store, `X-Robots-Tag: noindex, nofollow`), never to a signed-in reader, and never the guarded screen. The declared sign-in page with `from=` and then the bare 401 remain the fallbacks for a guard that does not settle with no server (it waits on an API the build does not run) and for a build with no browser, and the build names those routes.
- **Fix: the build's accessibility gate says when a page was drawn without its data, and no longer fails on an h1 that is empty only for that reason.** `dartvel build` reads every page in a browser with no backend behind it, so a home page whose h1 is the hotel's name was drawn with an empty h1, the walk left it out of the tree, and the build failed with "The page has headings but no level 1" about a state no reader sees, without saying so. The capture now marks the answers no backend gave (`x-dartvel-capture-unanswered`), records each page's unanswered calls and the headings drawn with no text (`.dart_tool/dartvel_capture_context/<page>.json`, kept in the build cache), and every finding on such a page ends with "The page was drawn with no backend answers (N call(s): POST /api/...)" and the captured tree's path. An h1 that was there but empty while the page's calls went unanswered is printed as a warning to check with real data; an empty h1 on a page that asked for no data fails as `heading-name`, and a page with no h1 at all still fails. Captures from older builds are read again (capture version 7). Capturing with real data is not built: the captured tree is what the build ships, and the build has no data it may put in shipped pages.
- **Fix: a module may read its secrets through a private helper, and billing through `DVBilling.transportFor` counts as its egress.** `String? _read(String name) => const DVSecrets().maybeGet(name);` called as `_read('TWIN_CLIENT_ID')` was refused by `dartvel build` with DV-MODULE-001 ("a secret named at runtime"), and a module building its billing transport with `DVBilling.transportFor(.stripe)` was warned that it "declares egress ... and its code never uses it" (DV-MODULE-007). Module trust now follows a library-private helper whose one `String` parameter is the name of the secret it reads: when every call to it in its library (parts included) passes a literal, a const or a choice of two, those are the secrets it reads. A public helper (any package could hand it a name), a tear-off, a call with a runtime name, or a helper that changes or shadows its parameter is still refused, at the call that cannot be read. `DVBilling.transportFor(<provider>)` adds the provider's API hosts (`DVBilling.apiHostsOf`) to the module's egress; a provider chosen at runtime is unresolved egress. DV-MODULE-002, the runtime check, stays unbuilt on purpose and the refusal now says why: nothing in a running process can soundly tell which module's code asked (a parent calls module libraries from its own zone; stack frames carry no library names under `--obfuscate`, `--split-debug-info` or on the web).
- **Fix: a data model field named with an SQL keyword no longer crashes the web-server binary at start.** `@DVModel() class const _StockItem({required final String id, final String group = ''})` built and analyzed, then the server stopped on SQLite `near "group": syntax error` in the `CREATE TABLE` it runs as it starts. Every table and column name the framework writes into SQL is now quoted for the engine it runs on: double quotes on SQLite and the in-memory development database, backticks on MySQL, and double quotes around the lower-cased name on PostgreSQL (the name an unquoted one always folded to, so a table made by an earlier release from `itemGroup` keeps its `itemgroup` column). That covers the generated `CREATE TABLE` in `dartvel_schema.g.json` and a module's tables (and their schema-isolated prefix), what the server and `dartvel db migrate` run (added columns, the tenant backfill, indexes, foreign keys, type upgrades and SQLite table rebuilds, and the statements written out for PostgreSQL and MySQL), every read and write a data model makes (`find`, `where`, `orderBy`, counts, aggregates, saves, deletes, history), the record operations, the privacy walk and PostgreSQL search. A table made unquoted by an earlier release is the same table. The framework's SQLite connections now turn off SQLite's habit of reading a double-quoted name it cannot find as a string, so a missing column is an error rather than a comparison with its own name. Fields named `group`, `order`, `key`, `index`, `select` and `default` are tested on SQLite, the development database, and as the statements MySQL and PostgreSQL receive.
- **Fix: `DV.Theme.setMode(...)` redraws the running app.** The mode was a static field nothing depended on, and the generated root reads `themeMode: .system` once, so light, dark or system showed only after a reload. `DV.run` now puts the chosen mode round the root (and the boot splash) as the platform brightness the app is told, so the generated `MaterialApp.router`, and an `@DVAppRoot` that keeps `themeMode` on system, switch theme on the next frame with no reload: the router, the route and the page's state stay. `DV.Theme.watch(context)` is new and rebuilds a widget that shows the current choice. The choice lasts for the run, as before; an app that keeps it saves it and calls `setMode` from a `@DVBoot` function. The server-rendered first frame still follows the device's scheme (`prefers-color-scheme`), since nothing on the server knows a choice made in the app.
- **Fix: `DV-CONV-015 missingRootPage` no longer fires when a module mounted at `/` serves the home page.** An application whose `/` comes from a mounted module's `pages/index.dart` was told it had no root page.
- **Fix: a module can have a list page and the detail page under it.** `/courses` and `/courses/:slug` in one mounted module both reduced to `courses` in `<Id>ModuleRoutes` and stopped `dartvel routes` ("both generate CoursesModuleRoutes.courses"), so a catalogue with its item pages could not be a module. The module's typed routes are now named as the application's own `DVRoutes` are: the list keeps `courses` and the detail page takes its parameter on the end, `coursesSlug({required String slug})`. Two routes still left with one name stop the build, naming both.
- **Modules switch on and off while the app runs, like WordPress plugins.** `DV.Modules.enable/disable/uninstall(id)` and Studio's Modules screen (`/__studio/modules`: an On/Off switch, Remove, and a settings form at `/__studio/modules/<id>`) change a module with no rebuild; the state is kept in the framework database (`dartvel_module_state`) and survives restarts. A disabled module's pages answer 404 on the server and in the client router, its backend functions answer 404, kept server-rendered pages are dropped, and its menu links, dashboard cards and topic listeners go quiet; its data stays. Uninstalling runs the module's uninstall hook, then deletes every record of each data model it owns and forgets its settings; enabling it again installs it fresh.
- A module declares `dependsOn` (refused: disabling what an enabled module needs, removing what an installed one needs, enabling while a requirement is off; `DVModuleDependencyException` names the modules in the way), `required` (never switched off), `hooks` (install, enable, disable, uninstall, upgrade with from/to versions), `settings` (typed, with defaults and labels; `DV.Modules.<id>.settings.get/set`) and `ui` (a client-only function in `lib/ui.dart`). A mount can say `enabled: false`. A module depending on one the app does not mount stops the build and fails `dartvel doctor`.
- **Extension points: `DVModuleSlot<T>`.** Modules add to typed slots (`DVModuleSlots.navigation`, `dashboard`, `reports`, `settings`, or any slot an app declares) with `DV.Modules.<id>.contribute(...)`; the app lists them with `DV.Modules.watch(context, slot)`, which rebuilds when a module changes. What a disabled module added is not listed.
- Fix: a fresh build now knows the data a mounted module owns (mounts are read again after the modules are generated).
- **Fix: a backend function may return a type from another package of the application.** The generated client imported the types a function names only from the application's own files, so a mounted module returning its core module's `Done` (`package:school_core/shared/views.dart`) generated a `functions.g.dart` with "Undefined class 'Done'". A `package:` import of any package the application resolves (a sibling module, a path package) is now followed through `.dart_tool/package_config.json` (a module uses its application's), and imported when that file itself declares the type. A barrel that only re-exports the type is still not imported, since it may carry server code into the client.
- **Fix: two mounted modules can each have a backend function of the same name.** Two modules each listing their own records with `_list` (at `/rooms/list` and `/bookings/list`) generated two top-level `list` functions in the application's client, which failed at the end of a web build with "'list' is already declared". A mounted module's functions are now members of a class of their own in the application's client, reached as `DV.Modules.<id>Functions` beside `DV.Modules.<id>Routes`: `DV.Modules.roomsFunctions.list()`. The application's own functions stay top-level, and a module's own pages keep calling the client generated in the module. A module function whose name nothing else takes is still reachable at top level for one release, deprecated; WebMCP tools of a module call through the module's class.
- **Fix: a backend function's client no longer asks for the request.** `Future<X> _book(DVContext context, Request request, Map booking)` gets the request from the server, but its generated client function had `required Request request` and sent `request.toString()`. Every parameter the server injects (`Request`, `RequestType`, `DVContext`) is now left out of the client's signature and payload.
- **Fix: a type reached through a re-export is imported from the file that declares it.** A function importing only `package:hotel_core/server.dart`, which exports `shared/views.dart`, named `Done` in the client without importing it ("'Done' isn't a type"). The client now follows a library's `export`s (through further barrels, honouring `show` and `hide`) to the declaring file and imports that file, never the server barrel itself.

## 3.50.8 — 2026-12-17

- **Fix: in the SSR-first document, a consent banner, bottom sheet or app bar now takes the press, so a link hidden under it can no longer be pressed through it.** The layer of painted surfaces is click-through, and the surface a page pins over its links (lifted above them since 3.47.9) was part of it: a press on the blank part of sigmadev.digital's consent banner reached the hero's "Chat on WhatsApp" under it and opened WhatsApp, which the app never does (checked in Chrome on a web-server build, document against app). A pinned surface with a fill that is lifted over the page's links gets `pointer-events:auto`; a pinned background behind the links stays click-through. The same finding showed in the fleet's SSR gate as "not on top" for the links under the banner, on every release checked, back to 3.47.24.

## 3.50.7 — 2026-12-16

- **Fix: a page that was still loading could be captured as its shell, and the build then failed its own accessibility check.** The semantics read moves a running app from route to route and waits for the tree to hold still for three looks. A route's page is a deferred library: until it has arrived and drawn once the route shows only its loading state, and nothing the read watched changed in that time (no request out, no new resource, the text was the layout's), so it was taken for a finished page. sigmadev.digital's `/product-category/plans-online` was written as its navigation and footer, byte for byte the loading state, with no level-1 heading (`[page-heading] The page has headings but no level 1`) while the three sibling routes, the same page, were fine. `DvDataLoader`, which every route's page is loaded through, now holds the capture (`DVCaptureHold`) from the moment its load starts until the frame that draws the result, releases it when the load fails or the route is left, and holds again when the route's params change. Routes that load at once are held for one frame.
- **Fix: signing an apk package could silently cut its data short.** `dvApkSignFile` found the gzip members of a package by scanning for the gzip magic and trusting dart:io's decoder to refuse a stream that ends early, but the decoder returns what it had read. A magic that sat inside compressed data (once in about sixteen megabytes) made the part before it look like a whole member and the rest of the data was dropped, so the signed aarch64 CLI package of 3.50.6 failed `apk verify` with BAD archive. A member is now accepted only when its CRC-32 and length trailer match what it decodes to. Release tooling only; no published package is affected (the Alpine repository serves the x86_64 3.50.6 package, and the aarch64 one is published once signed again).
- **Closing a window no longer ends a Linux desktop app with a GLX `BadAccess`: `dartvel_windowing` releases the EGL context the embedder's window teardown leaves current.** Creating a second window already did (0.13.17); destroying one runs the embedder's unrealize and dispose handlers on the GTK main thread, they make the engine's EGL context current there to free the view's GL resources, and GDK's next GLX paint of any window made libglvnd raise `BadAccess` and ended the process. Found by opening and closing the Media-Bits projector twice on a virtual three-display desktop with a window manager and Mesa software GL; it happened on every window manager tried and on bare X, on the published Linux download and on a Dartvel 3.50.0 development build, as a timing race (some runs survive the first close). `DVFlutterWindowSurface.destroy` now releases the context at once and again on the next turns of the event loop, because the embedder finishes tearing a view down in steps. Closing the projector can still end the process another way, which this does not touch: the embedder aborts with `g_mutex_clear() called on uninitialised or locked mutex` while it tears the view's compositor down (seen in 5 of 10 runs with this change and in some without it; it is in Flutter's Linux embedder, not in Dartvel).
- **Windows media.** A Windows app now plays video and audio. `dartvel_media_windows.dll` (Rust, `native/windows_media`, built by this package's build hook when `cargo` is on the build machine) decodes with Media Foundation, speaks through WASAPI and keeps the picture and the sound together on a thread of its own; Dart reaches it over `dart:ffi` (`DVWindowsPlayer`, registered by the Windows bindings; no platform channel, nothing to install, nothing to redistribute). Files, URLs and assets, seek, volume, loop, end of stream; HLS/DASH manifests and DRM are not played. `DVWindowsMedia.audioOutputs()` lists the speakers and `DVWindowsMedia.selectAudioOutput(id)` moves every player to one, live. Without Rust on the build machine the app builds without the library and a video says why (`DVWindowsMediaLibrary.loadError`).
- **Windows screen, cameras, photos, recording** in the same library (`dvwm_capture_*`, `dvwm_recorder_*`): the screen by GDI (any machine, any session that has a desktop), cameras by Media Foundation capture sources, a JPEG photo of the newest picture, and the programme recorded to H.264 MP4 (no sound track yet; no RTMP).
- **A window pinned to a display.** `DVWindow.pinToDisplay(hint)` keeps a window full screen on one display for as long as it is open: it goes there when the display is plugged in, leaves full screen and moves to the primary display when it is unplugged (never left on a screen that is not there, never full screen on the wrong one), and goes back when the display returns (`DVDisplayPin`, `DVPinPlanner`). `DVWindow.moveTo(hint)` and `DVWindow.nativeBounds()` (where Windows or X really put the window) are new, with the `window.moveTo` and `window.bounds` bindings.
- `dartvel_windowing`: on Windows a window opens on the display `DVWindowOptions.display` names and `setFullscreen(true, on: ...)` fills that monitor (a borderless window the size of the monitor, found by its Windows device name); `takesFocus: false` is applied with `WS_EX_NOACTIVATE`. They were refused on Windows before.
- **Local-only data models: `@DVModel(local: true)`.** A model that lives on the device and nowhere else, for an application with no backend (a song library, an imported Bible, a usage log). It is read and written like any other data model (`all`, `find`, `where`, `orderBy`, `query` with `count`/`first`/`paginate`, `save`, `destroy`, `watch`), kept in the device's own database (SQLite file `<app>.local.sqlite` in a `dartvel-local` directory, `DARTVEL_LOCAL_DIR` to move it; IndexedDB in a browser; memory under `flutter test`) and never queued: there is no mutation log, so no 10,000 write or seven day bound (`DV-OFFLINE-002` cannot happen), and signing out leaves it alone. The table and a unique index on its key (and the model's `indexes:`) are made on first use. It is left out of the generated schema, data API, GraphQL, replay route, Studio specs and public pages, so a server build does not expose or read it. `local: true` with `offline:`, `tenantScoped`, `capture` or `generatePages: true` stops the build. Proven with 50,000 saves read back after the database was closed and reopened. Not built: text search over a local model, relations between local models, `encrypt:`, a fast bulk import on the web (IndexedDB rewrites the model's whole snapshot per save).
- **A running GStreamer pipeline an application can change, read and feed: `DVGStreamerPipeline` (Linux, Windows and macOS builds with GStreamer; the web gets the same names and reports it is unavailable).** `launch(description)` builds and plays any `gst-launch` pipeline (refused with the missing elements named); `setProperty(element, property, value)` changes an element while it plays (numbers, booleans, enums and caps are parsed by GStreamer itself); `setPadOffset(element, duration)` moves one stream later against the rest, which is how a channel is delayed for lip sync; `messages` carries errors, warnings, end of stream and element messages, with `DVAudioLevel` reading a `level` meter (per-channel rms, peak and decay in dB, silence as negative infinity); `pullSample` and `pushBuffer` read an `appsink` and feed an `appsrc` with timestamps, keyframe flags and caps; `stop()` sends end of stream first so a muxer finishes its file. Before this, `DVGStreamer.runToEos` could only run a pipeline to its end. **`DVGStreamerPlayer.audioSink` may be a pipeline description** (`interaudiosink channel=a`, `audioconvert ! interaudiosink ...`), so a player's sound can go into an application's own audio graph instead of the speakers; **`DVMediaBackends.audioRoute`** sets that for every player the app makes, and **`DVMediaBackends.recordingAudioSource`** gives a recording or stream sound other than the microphone (and the encoder reports audio even with no microphone). Proven on real pipelines: a level meter reads a tone at the amplitude it was generated at and follows a property changed while it plays, a pad offset moves the stream's running time by the offset, buffers go through an appsrc and appsink with their timestamps, a player's audio arrives on a second pipeline through `interaudiosink`/`interaudiosrc`.
- **A camera can be a network address on Linux: `rtsp://` and `rtsps://` (an IP camera), `srt://` (a stream from another computer or encoder) and `ndi:<source name>`.** `DVCameraController(lens: external, device: 'rtsp://user:pass@192.168.1.60/stream1')` draws the camera's picture into the box and a preview like any other camera; before, `DVGStreamerCamera` accepted only a `/dev/videoN` node and refused everything else with "is not a camera". RTSP is video only with a 200 ms jitter buffer; an address with quotes, spaces or credentials stays one argument. A missing GStreamer element is named in the failure, and NDI says plainly that it needs NDI Tools or the NDI Runtime and the GStreamer NDI plugin: Dartvel does not ship NDI (the SDK's licence does not allow it in an open-source package). Proven against ffmpeg playing the camera on this computer (an RTSP server and an SRT sender): the preview's pixels are the colour sent, at the size sent. NDI itself is not tested: there is no NDI runtime or source here.
- **`DVSerialConnection.listen()`: serial bytes as they arrive, without blocking the app; and a zero timeout on `read` that looks.** `read` waits for its timeout with the whole isolate waiting, so a loop of reads froze every timer, frame and tap; and `read(timeout: Duration.zero)` returned empty without looking, so there was no way to read without waiting. A zero timeout now polls once and returns what is already there (Linux and macOS), and `listen({every})` is a stream built on it: it looks every 20 ms by default, costs nothing while the device is quiet, and ends with an error when the port is closed under it. Proven on a real pseudo-terminal: a timer keeps firing while a port is listened to.
- **`.onHold(onStart:, onEnd:)`: a control that works for as long as it is held.** A camera pad that pans while a finger is on it, a push-to-talk button, a scrub-while-pressed arrow. `onStart` runs when the press begins and `onEnd` when it ends, however it ends: lifted, dragged off the control and lifted elsewhere, cancelled by the system, the key released, the focus moving on, or the control leaving the screen with the press still down, so what it started never runs on. It is named and reached like `.onTap()` (Tab, Space and Enter, a tooltip, a screen-reader name, and the same refusal for a nameless icon); key repeat is not a second press, and a screen reader, which cannot hold, is given a short pulse (`onStart`, then `onEnd` about a third of a second later). Until now a held press could not be written with a modifier at all, since `.onTap()` fires on release and `.onGesture()` does not begin until the finger moves.

## 3.50.6 — 2026-12-12

- **`DV.Platform.fileStorage` and `DVLocalFileStorageAdapter.put` are atomic.** The bytes are written to a temporary file in the same directory, flushed, and renamed over the target, so a crash in the middle of a save leaves the old file instead of a truncated one, and a reader never sees half a file. A failed save removes its temporary file and keeps the old content; a temporary file a crash left (`.<name>.<id>.dvtmp`) is not listed as a stored file. The in-memory and the web adapters needed no change: the first replaces a value in one step and the web has no local filesystem adapter. Found building Media-Bits, which wrote a `.previous` copy first to survive this.
- **`DVLocalServer`: an HTTP server inside the app's own process (the in-process LAN server a desktop app needs to be driven by a second operator's phone, a Stream Deck or Bitfocus Companion).** `DVLocalServer.start(handler: (Request) => Response?, ...)` takes the same `Request`/`Response` the framework's own routers use; a handler may return null to let `staticDirectory` have the request (a built web app, with `index.html` for a path with no file name, and `..` in any spelling, symlinks out of the folder included, refused). It listens on this computer only unless `lan: true`, which refuses to start without a `token`. With no token a request from another site (`Sec-Fetch-Site: cross-site`, an `Origin` that is not this computer) or with a `Host` that is not this computer's is answered 403 (a web page cannot drive the app, nor can DNS rebinding); with a token a request without it (bearer header or `?token=`, compared in constant time) gets a bare 401 before the handler runs and the handler never sees the token. A handler that throws gets a 500 that says nothing about it and `onError` hears it; a body over `maxBodyBytes` is 413. Answers carry `X-Content-Type-Options: nosniff` and `Cache-Control: no-store` unless the handler set its own. Not built: TLS, WebSocket upgrade, mDNS discovery. In a browser `start` throws `UnsupportedError`.

- **`DVMidi`: MIDI controllers, pads and keyboards in, lights out (`DVMidi.ports()`, `openInput`, `openOutput`, `createVirtualInput`, `createVirtualOutput`).** The messages (`DVMidiNoteOn`, `DVMidiNoteOff`, `DVMidiControlChange`, `DVMidiProgramChange`, `DVMidiPitchBend`, the two pressures, `DVMidiSystemExclusive`, `DVMidiRealtime`) and the reader `DVMidiParser` (running status, a real-time byte inside another message, System Exclusive, bytes in chunks of any size, a note on with velocity 0 read as the note off controllers mean) are pure Dart and work on every platform. A platform registers a `DVMidiBackend`; **on Linux the ALSA sequencer is registered when `libasound` and `/dev/snd/seq` are usable** (`DVAlsaMidiBackend`; the user must be in the `audio` group), and elsewhere `DVMidi.ports()` throws `DVMidiUnavailable` saying why, never an empty list. Ports this process made are marked `isOwn`. `DVFakeMidiBackend` is a backend with no hardware for tests of code that uses MIDI. Proven through the real kernel sequencer with virtual ports (a note, a controller and every other message kind, System Exclusive included, crossing it unchanged); **not tried on a real USB controller**. Not built: Windows (WinMM), macOS (CoreMIDI), the browser (Web MIDI), hot-plug events (poll `ports()`), MIDI clock sync.

- **Model changes and presence reach every server instance, over Redis (`dartvel.sync.driver: redis`).** Each instance publishes the changes it makes to a channel (`<prefix>sync:models`, and `sync:presence`) and is subscribed to the others', so a `Model.watch` on any instance sees a save on any other, in the tenant it was made in. An instance does not hear itself (no change is delivered twice), anything on the channel that is not a Dartvel envelope is ignored, a dropped connection is made again with backoff and subscribed again (what was sent meanwhile is not replayed: pub/sub keeps nothing), and a save is no longer failed when the carrier is down: the change is logged (`DV-SYNC-001`) after the record was written and local watchers told. The build refuses a block it cannot honour (`DV-SYNC-002`, a password in pubspec.yaml `DV-SYNC-003`) and a server that cannot reach its Redis does not start (`DV-SYNC-004`). The Redis client gained a subscriber mode for it. Proven against a real `redis-server`: two instances, a killed connection, junk on the channel, and separate processes, including a generated server.
- **A Redis session driver (`dartvel.sessions.driver: redis`).** Sessions can live in Redis or Valkey (`url: ${REDIS_URL}`, optional `prefix`), so a deployment of several backend processes shares sign-ins, sign-outs and rotations: a session is a hash whose fields are changed one at a time and every change that spans keys is one Lua script, so a use of a session in the same moment as a sign-out does not bring it back and there is no moment when an old token and its replacement both authenticate; every key expires 90 days after the session was last written and a use renews it. `memory` and `database` are named the same way, and with no block the server still uses its database when it has one. The build refuses a block it cannot honour (`DV-SESSION-005`, a password in pubspec.yaml `DV-SESSION-006`), and a server whose store cannot be opened does not start (`DV-SESSION-007`). Proven against a real `redis-server`: the shared session contract, two stores on one Redis, and a generated server over HTTP whose session is used by a second, separate process.
- **A failed `DV.transaction` takes back the files and cache entries it wrote (NEW_SPEC Reversible Transactions).** `DV.FileStorage.put` inside a transaction is undone on failure (a file it created is deleted, one it replaced is written back as it was), and so is `DV.FileStorage.delete` (the file is restored). The content type of a replaced or restored object is not kept, since an adapter does not report it. `DV.Cache.set` inside a transaction drops its entry on rollback, replaced or not: a cache store cannot report an entry's remaining ttl, and a value built from work that was taken back must not be served, so the next read recomputes it. Deleting a cache entry, a tag or everything is not undone. Outside a transaction nothing changes; inside one a write now first reads what the key held. `dvTransactionalPut` and `dvTransactionalDelete` are the adapter-level calls. **On the server, `DV.FileStorage` now has `put`, `get`, `delete`, `exists`, `list` and `configure`, and `DV.transaction` exists** (`package:dartvel_core/dv.dart`): until now a backend function could neither write a file through `DV.FileStorage` nor open the transaction the specification's example puts it in, since both were Flutter-layer only. The default store is in memory, lost with the process; `DV.FileStorage.configure(adapter)` names another (a `dartvel.storage` key that picks one is not built).
- **`@DVBackendFunction(background: true, durable: true, retries: 5, queue:, backoff:, timeout:)` (NEW_SPEC Background and Durable Work).** The generated route validates the call as it always did, puts one `DVBackgroundCall` on the job queue and answers **202** `{"jobId", "queue"}`; a worker (`DARTVEL_ROLE=worker`, `dartvel queue work`, or the server itself when it was given no role) runs the function from the stored arguments, with a `DVContext` of its own if it takes one. `retries: n` is n attempts after the first, then a dead letter (`dartvel queue failed`); `timeout:` ends a longer run as a failed attempt; `queue:` and `backoff:` go on the job. `durable: true` answers 503 and queues nothing while the queue lives only in the process, since it would promise a run that survives a restart. `DVQueues().isDurable` says whether the queue in use keeps its jobs through a restart (false only for the in-memory adapter). The function returns `Future<void>`; a `DVFile`, `Uint8List` or stream parameter, the raw request, `durable:` without `background:`, and any option without `background: true` fail `dartvel build` with the file named. Not built: `durable: true` on its own (a durable function that returns its result).
- **Queues keep time: delayed jobs, a backoff schedule, a retry deadline, unique jobs and pause/resume (NEW_SPEC Queues).** `DVQueues().dispatch(job, delay: ..., runAt: ..., retryUntil: ..., uniqueKey: ...)`, and the same on a generated `Job(...).dispatch(...)`, on the in-memory and the database queues (`DVScheduledQueueAdapter`). A failed attempt now **waits** before it is retried: the job's `backoff` after the first failure, doubled for each further one, never more than an hour (`dvBackoffDelay`); before, every retry was immediate and `backoff` was stored and never read. **Behaviour change on upgrade:** a job with the default 30 s backoff that fails is retried after 30 s, 60 s, ... where it was retried at once; give a job `backoff: Duration.zero` (or `backoffSeconds: 0`) to keep the old behaviour. `retryUntil` dead-letters a failure past the deadline, or whose next attempt would start past it. A `uniqueKey` returns the job already waiting, running or waiting for a retry on that queue (released on completion or dead letter); on the database queue two processes dispatching one key in the same instant can both get through. `pause`/`resume`/`isPaused` hold a queue back in every process that shares its storage. The database queue's table gains `available_at`, `retry_until` and `unique_key` (added in place) and a `dartvel_jobs_paused` table. Another adapter refuses these options with `UnsupportedError` and queues nothing. Not built: replay, concurrency limits, progress, cancellation, checkpoints, debounce, the options on the Redis, SQS, RabbitMQ, Pub/Sub and Kafka adapters.
- **Backend function parameters are validated by their type (NEW_SPEC Backend).** A missing `int`, `double`, `num`, `bool`, `DateTime` or `String`, or a value that is not of its type (`?page=abc`, `flag=maybe`, `when=soon`, a list element such as `ids=1,x`, an object where text belongs), is a 422 naming the parameter, with the messages of the validation rules (`DVRule.required`, and the new `DVRule.text`, `DVRule.flag` and `DVRule.given`), customised the same way. Before, a missing number arrived as 0, a missing text as an empty string, a bad bool as false, and a `DateTime` or `List<int>` parameter was a 500. **Behaviour change on upgrade:** a client that leaves out a parameter the function declares as non-nullable and without a default now gets a 422; make the parameter nullable or give it a default to keep it optional. A nullable parameter that is not sent is now `null` (it was 0, `""` or false), a parameter with a literal default now receives that default, and a blank number, bool or date counts as not sent. `DateTime`, `num` and the lists `List<int|double|num|bool|DateTime>` are now accepted as parameters. Not covered: enum parameters.
- **Relation paths in a query: `Order.where((o) => o.customer.region.equals('EU'))`.** Every field of the model a relation points at (text, number, date, bool, enum and their nullable forms) is on the relation, typed as its own, and a condition on it is a condition on the owner, in one statement with the condition on the related model inside it. It combines with the owner's own fields and with other paths, works for `final Customer buyer` fields as well as `customerId` keys, and is what `has(...)` was written out. An owner pointing at nothing is never picked by a path (`name.notEquals('Ada')` and `~name.equals('Ada')` do not pick the order with no customer), and a soft-deleted related model is not found through it. Ordering by a field across a relation and comparing it with another field of the owner are refused with a message saying a join would be needed, rather than answered against the wrong table. A field named like a member of the relation (`has`, `equals`, `column` ...) is not generated on it, since it could never be reached. Proven on SQLite, PostgreSQL 17 and MariaDB 11.
- **Saving a record fills a hosted search engine (Meilisearch, Algolia, OpenSearch).** A searchable model whose provider can be written to is indexed from `useSearchProvider` on: a save queues a job on the `search` queue (nothing waits on the engine), the job loads the record as it is when it runs and writes its public document (never a sensitive field), a destroy queues the removal, a restore the document, and a job the engine refuses fails and is retried and dead-lettered instead of forgotten. `Model.reindexSearch()` queues every stored record for a first fill or a refill. A provider's `tenantField` puts the tenant in each document and filters every search to the current tenant inside the engine (an exact term on OpenSearch, so tenant `acme` never finds `acme-2`); an engine with no tenant field is refused for a tenant-scoped model (`DV-SEARCH-001`). Preparing the index keeps the filterable attributes and facets it already had. Proven against a real Meilisearch (live test) and recorded requests for Algolia and OpenSearch; the OpenSearch live test runs in CI.
- **Authentication events, a general rate limiter, and sign-in limits that hold across processes.** `DV.Events` now hears `DVRegistered`, `DVLoggedIn` (once a session can act: after the second factor where the account has one), `DVLoginFailed` (the address as typed and the source, never a password and never whether an account has the address), `DVLockedOut` (a velocity limit tripped before the password was tried, with when to come back), `DVPasswordWasReset` and `DVEmailVerified`, all under `DVAuthEvent`. A listener that throws is logged by type and never reaches the person signing in. `DV.RateLimiter` on the server counts anything by a key you choose: `attempt(key, limit, callback)` (a refused attempt is not counted, so somebody who keeps asking is let back in when the window slides; of simultaneous attempts exactly the limit gets through), `hit`, `attempts`, `tooManyAttempts`, `remaining`, `availableIn`, `clear`, and named limits (`define`/`named`); `DVRateLimit.perMinute(60)` or `DVRateLimit.parse('100/hour')`, the spelling `rateLimit:` is specified with. Hits are kept in the application's database where it has one: the generated server now counts failed sign-ins there (`dv_rate_hits`, swept with the account sweep) instead of in each process's memory, where a second instance doubled every budget and a restart reset it. Not yet: `(rateLimit: ...)` is specified and not a parameter.
- **Password reset by an e-mailed link (`dartvel.auth.passwordReset`, on by default).** `POST <api>/auth/password/forgot` takes an address and answers 202 for every address, sends after answering, and is counted per address and per source; the mail carries a signed single-use link (one hour) to `/reset-password` and nothing else. The page (`DV.Auth.ResetPasswordPage`) spends nothing when opened; its button posts the new password to `POST <api>/auth/password/reset`, which refuses a password the rules reject (too short, in a breach corpus) before the link is spent, spends the link atomically, sets the password, ends every session of the person on every device, marks the address verified, and signs nobody in (a mailbox cannot talk its way past a second factor). A link issued before the account's last password change is dead, however the password changed (`DVPasswordAgeProvider`; `dv_accounts` gains a nullable `password_changed_at`). Every way of being refused is one `invalid_link`. `/forgot-password` (`DV.Auth.ForgotPasswordPage`) is where the sign-in form's "Forgot your password?" now points, unless `dartvel.auth.forgotPassword` names the application's own page. `dartvel.auth.passwordReset: false` serves neither endpoint (404) and leaves both pages out. The reset mail is `DVAuthEndpoints.install(passwordResetMail: ...)` to replace.
- **Fix: a backend whose database is down starts again.** The generated server loaded the signing keys (kept in the database when `DARTVEL_SIGNING_KEYS` is not set) before serving, so a database that was unreachable or refused the table stopped the start. It now starts, says on stderr that signed links are off (never the database's own error), and a route that signs or checks a link refuses naming `DARTVEL_SIGNING_KEYS`; a restart once the database is back installs the keys.
- **Fix: a field annotation applies only to the model whose class holds the field.** `@DVModel.searchableField()`, `@DVModel.sensitiveField()`, `@DVModel.hideFromPage()`, `@DVModel.pageOrder()`, `@DVModel.model3dField()`, `@DVModel.embedded()` and the validation rules were read from the whole file, so a plain model in the same file as a searchable one was indexed too, and a field that shared a name with another model's sensitive field was left out of its public JSON. Each is read from its own model now.
- **Fix: every web build failed on a 64-bit integer literal.** `model_query.dart` fingerprinted a cursor with `0xcbf29ce484222325`, which dart2js cannot represent, so `dartvel build web` and `web-server` stopped at "can't be represented exactly in JavaScript" on any app. The fingerprint is two 32-bit FNV-1a hashes now, and `test/web_compile_test.dart` compiles dartvel_core with dart2js so a VM-only suite cannot hide the next one.

- **A field typed with another data model is a relationship.** `final Customer customer` (or `Customer?`) is stored as the customer's key, with a foreign key and an index, and every read loads it in one statement per reference for the whole result (`DVQuerySource.loadMany`, `dvLoadReferences`; a soft-deleted customer still reads; references that point round in a circle stop after eight levels with a message naming it). Rows written while the field was embedded read as before (the key inside the JSON) until saved. Two fields may point at one model. `@DVModel.embedded()` keeps the old storage, and **`dartvel migrate-code --apply` writes it on every existing nested model field**, so an upgraded app changes nothing; `dartvel upgrade` lists them, and the build prints `DV-REL-001` for every field that is now a reference. Lists and maps of models stay embedded. Conditions on the related model: `order.customer.has((c) => ...)`, `customer.orders.any((o) => ...)`, `.none(...)`, each one `IN (SELECT ...)` statement (never a null among the keys).
- **The generated UI reads a page at a time.** `Model.Admin()` pages with `DVModelAdmin(loadPage:)` (Previous/Next, "Page n of m"), and `Order.where(...).List()` / `.Table()` (`DVPagedModels`) read a query by cursor with "Load more". Query and pagination types are in the `dartvel_flutter` barrel.

- **Relationships (NEW_SPEC Database: "Automatic relationships").** A field `<model>Id`, `<model>Key` or `<model>Slug` of type `String` that names a declared model whose key is a `String` is a relation. The model holding the key gets `row.customer` in queries (`equals`, `oneOf`, `isNull`, `isNotNull`), a lazy `order.customer` (`DVRelation`: `.value` throws `DVRelationNotLoadedError` until included or loaded, `.load()`), and a foreign key and an index in the schema; the model it points at gets `customer.orders` (`DVRelationList`: `.query`, `.where`, `.items`, `.load()`). `DVQuery.include((o) => [o.customer])` and `[c.orders]` load a whole result's relations in one statement per relation (`DVBelongsTo`, `DVHasMany`), on every query terminal and page. A relation to a tenant-scoped model has no foreign key (its key repeats per tenant); a model with two relations to one target, or whose field already has the relation's name, gets none of the relation members.
- **E-mail verification at sign-up (`dartvel.auth.emailVerification: off | optional | required`, default `optional`).** A new account is mailed a signed, single-use link (24 hours) and tracked as unverified (`AuthUser.emailVerified`, `DVAuthUser.emailVerified`, `DVAccount.emailVerified`; null where a provider cannot say, which is not false). The link opens `/verify-email` (`DV.Auth.VerifyEmailPage()`), which spends nothing, so a mail scanner cannot burn it; its button posts to `POST <api>/auth/verify-email`, which rotates the session when it carries that person's. `POST <api>/auth/verify-email/resend` answers 202 for every address, sends after answering, and is counted per address and per source. `required` also holds sign-up (202, no session) and refuses sign-in with 403 `email_not_verified` until confirmed, and refuses a sign-up that cannot send before creating anything. A backend function asks for a verified account with `await DV.Auth.requireVerifiedEmail();` (401 / 403 `DVRefusal`). Changing an address with its code now verifies the new one, and an address change resets verification. **Behaviour change on upgrade:** where mail (`DV.Notifications.useMailSender` and a provider) and signing keys (`DARTVEL_SIGNING_KEYS`, or the database) are configured, new sign-ups are now mailed a link; set `dartvel.auth.emailVerification: off` to keep the old behaviour. Existing accounts read as unverified, so moving an application to `required` asks each of them to confirm once. The framework table `dv_accounts` gains a nullable `email_verified_at` column, added in place for databases an earlier release made.
- **Signed links for any route: `DV.FileStorage.signedRoute(route, expires:, once:)`.** A temporary link to a path of your app, signed with HMAC-SHA-256 over the method, the path and every parameter (so editing the path, a parameter or the expiry breaks it), compared in constant time. `once: true` records the link as spent in the application's database until it would have expired, claimed so that of any number of simultaneous requests exactly one succeeds, across processes. `DV.FileStorage.verifySignedRoute(link, consume: false)` looks without spending, so a mail scanner that fetches every link cannot use one up. Keys come from `DARTVEL_SIGNING_KEYS` (`id:secret`; more after commas are retired keys that still verify, which is how a key is rotated) or are made once and kept in the database; a weak key stops the start, and with neither a production server installs nothing and refuses to sign, naming the variable. The route must be a path on the app (no host, `//`, backslash or fragment), a link lives at most 30 days, and every refusal is one answer whatever the reason. This is the base the e-mail verification and password reset links are built on (next).
- **Flatpak, Nix and the `dl.dartvel.dev` download host are published by the release script.** `tool/release_linux_packages.sh` now assembles the `dl.dartvel.dev` directory (tarball, AppImage, installer, checksums; `latest` had stayed at the previous release), builds and signs the Flatpak repository `flatpak.dartvel.dev` (`flatpak install dartvel dev.dartvel.Dartvel`; `tool/linux-packages/build_flatpak.sh`, flatpak-builder in a throwaway Fedora container) and pushes the Nix flake repository `Danroyal001/dartvel-nix` with its `flake.lock` (`nix run github:Danroyal001/dartvel-nix`). Each was installed and run from the live channel in a clean container. Snap needs the Snap Store's approval of classic confinement, and the AUR package and the container image on ghcr need accounts of the owner's; the script reports them as BLOCKED. The release's `dartvel-linux-arm64` asset is now a real aarch64 build (the 3.50.5 asset carried an x86-64 launcher and could not start on arm64; the launcher is the arm64 SDK's `dartcliruntime`, and the asset was run under emulation before release, see docs/releasing.md). The apt, rpm, pacman, apk and Flatpak packages are still made for amd64 only.
- **Fix: generated code forwards `DV.Validation` and `DV.Events`.** The generated `DV` facade had no `Validation` or `Events` members (both were added to the runtime `DV` without a forwarder), so an application that called `DV.Validation.validate(...)` or `DV.Events.dispatch(...)` did not compile.

- **Typed columns, indexes and foreign keys in the generated schema.** A generated model's table now declares `BIGINT` for `int` and `bool`, `DOUBLE PRECISION` for `double`, `TEXT` (or `VARCHAR(255)` where a key or an index needs a bounded type, since MySQL cannot index TEXT) for the rest, and its key as `PRIMARY KEY` (a tenant-scoped table gets a unique `(dv_tenant, key)` index instead, since its keys repeat per tenant). Numbers order and compare as numbers: a TEXT column answered `9 > 10000`. `@DVModel(indexes:)`, `@DVModel.uniqueField()` and the tenant key become real indexes (`dvIndexName`, the names Studio already used), made when absent on SQLite, PostgreSQL and MySQL; one that cannot be made over rows that already repeat is reported, not fatal. The schema file carries `foreignKeys`, which new tables get inline and PostgreSQL and MySQL add to an existing table (SQLite says it cannot). `dvApplyGeneratedSchema` introspects each engine (`dvTableColumnTypes`, `dvTableIndexes`), so **MySQL now adds the columns a model gained** to an existing table, as SQLite and PostgreSQL did. A column an earlier release made TEXT is reported (and the web-server binary says so at start); `dartvel db migrate --upgrade-column-types` converts it (PostgreSQL `ALTER ... USING`, MySQL `MODIFY`, SQLite table rebuild in a transaction). `dartvel db migrate` applies to PostgreSQL and MySQL when `DATABASE_URL` is set, and otherwise writes the statements, now with the indexes, to `.dart_tool/dartvel_migration.sql`.

## 3.50.5 — 2026-12-10

- **`DV.Platform.apps.forceStop(package)`: stop any app the way the person does in Settings.** `closeApp` cannot stop an app that holds a foreground service, and from Android 14 cannot stop another app at all, and an Android that restarts a killed app undoes it. `forceStop` opens the app's App info page, presses Force stop and the dialog's button, checks the phone has the app in its stopped state (`ApplicationInfo.FLAG_STOPPED`), and goes back. It needs the opt-in Recents accessibility service (`dartvel.android.recentsService: true`), which now declares `canRetrieveWindowContent` and `flagReportViewIds` (so the service can read Settings' buttons) and whose description in Accessibility settings says so plainly; it reads a screen only while a force stop runs. Buttons are found by resource id, then by the English label; the dialog's button is `android:id/button1`. A disabled button after a short wait means the phone says the app is not running. `DVForceStopResult` says what happened. Also `closeAppReport` (the close request with the phone's make, build id, SDK level, permission and stopped state), `appState`, and `foregroundServiceApps` (from the badge service). Not tested on a device.

- **A request's session: values, flash data and old input.** `DV.Session.put/get/has/all/pull/forget/flush/regenerate`, `flash/flashNow/reflash/keep` (flash lives for the next request only) and `flashInput/old/hasOld/errors` for the post-then-redirect flow, in a backend function. Values are JSON and kept in `DV.Cache` (replaceable with `DVSessionDataStore.current`) under an HttpOnly `dv_data` cookie (`__Host-dv_data` and Secure over https) that is issued only when something is stored; an id nobody stored is never adopted. A generated route that refuses a form-encoded post for validation flashes its input (never a password) and its errors for the page it goes back to. Not built: the same members on the Flutter-layer `DV.Session`, a form that redraws itself from `old()`, and sign-in/sign-out handling; see Sessions in NEW_SPEC.md.
- **Pagination of database reads.** `DVQuery.paginate` (page, per page, total, last page), `simplePaginate` (no count) and `cursorPaginate` (keyset, opaque cursor with a digest of the query, `DVCursorError` DV-QUERY-014 for a foreign cursor; `page(size:, after:)` is the same) are one or two statements with LIMIT and a keyset filter, never an offset walk for cursors; the key is appended to the order so pages never overlap. The generated GraphQL list takes `perPage`, `page` and `after` (no page size still returns the whole list), and `<models>Page` returns the items with the page's numbers or its next cursor.

- **`dartvel build linux --format <name>` (and `web-server`): your app as a Linux package for the main distribution families.** `--format` now takes `deb` (Debian, Ubuntu), `rpm` (Fedora, RHEL and clones, Amazon Linux, openSUSE), `snap`, `pacman` (Arch), `apk` (Alpine), `appimage`, `tarball` (with an `install.sh`), `nix`, `flatpak` and `docker-distroless`, for any Dartvel project: a Flutter Linux bundle becomes `/usr/lib/<name>` with a launcher in `/usr/bin`, its desktop entry, icon and MIME info under `/usr/share`; a web-server binary becomes `/usr/bin/<name>`. The packages are written by Dartvel itself (no dpkg, rpmbuild or snapcraft needed on the build machine), the same bytes for the same build, and the dependencies are read from the binaries (`libc6 (>= 2.34)`, `libgcc-s1`, the GTK libraries a bundle links), never guessed: a library with no known package is refused by name. Details are set under `dartvel.package` in `pubspec.yaml` (`maintainer` is required; `license`, `homepage`, `depends`, `appId`, `release`). Nothing here cross-compiles, so `--arch` is checked against the machine; a bundle or binary for the wrong architecture is refused. See `docs/build-targets.md` and `docs/packaging/`.
- **The Dartvel CLI is packaged by the same code and published in its own signed repositories.** `apt.dartvel.dev`, `rpm.dartvel.dev`, `arch.dartvel.dev` and `apk.dartvel.dev` hold the CLI for each family, signed with one key; `tool/ci/package_cli.dart` builds the packages from the release binaries and `tool/publish_linux_packages.sh` publishes them (`docs/releasing.md`, `docs/linux-package-repositories.md`). A release is not done until they are updated.
- **Application events and listeners: `DV.Events`.** A class per event and a typed listener per handler: `DV.Events.listen<OrderPlaced>(fn)` and `await DV.Events.dispatch(OrderPlaced(id))`. A listener hears its type and every subtype (`listen<Object>` hears everything), runs in descending `priority` then registration order, and returns `DV.Events.stop` to keep later listeners from hearing the event. `queue:` and a stable `name:` make a listener a job on `DV.Jobs`, with that queue's retries, backoff and dead letters; a durable queue needs the event to be a registered job payload and refuses at dispatch otherwise. Inside `DV.transaction`, or with a backend function's `DVContext`, an event dispatched with `afterCommit: true` (or implementing `DVAfterCommitEvent`) is delivered after the commit and dropped on rollback. `DVEventSubscriber` groups listeners; `DV.Test.fakeEvents()` and `resetEvents()` record events in tests. Not built: sign-in, failed sign-in and lockout events.
- **Model lifecycle observers: `Model.observe(...)`.** Every generated model gets `saving`, `creating`, `updating`, `deleting`, `restoring`, `saved`, `created`, `updated`, `deleted` and `restored` hooks. A `saving`, `creating` or `updating` hook returns a replacement model (it keeps the version the original was read at) or throws `DVModelVetoed` to refuse; `afterCommit: true` holds the past-tense hooks until the open transaction commits. They run in `save`, `destroy` and `restore`, for database and offline models; `importCsv`, `revert` and Studio and data API writes run none.
- **Middleware an application writes, with arguments and a response stage.** `@DVMiddleware.define('role')` on a private function under `lib/backend/middleware/` defines one; `DVMiddlewares.use('role', args: ['admin'])` names it on a backend function. A definition sees the request, its arguments and a shared `data` map, can `refuse(status, message)` before the function runs, and registers `afterResponse` hooks (last registered first) that may change the status, headers and body. `dartvel.middleware.global` puts a list first on every backend function, `dartvel.middleware.groups` names reusable lists (a group of one is an alias), `DVMiddlewares.group(...)` expands one in order and `DVMiddlewares.without(...)` removes a key, a group or a middleware wherever it came from; the order is fixed at build time. A route naming a middleware nobody defined, a group that does not exist or contains itself, or application middleware on a page fails `dartvel build` with where to put it. Pages take groups and exclusions of `auth` and `maintenance`. `MiddlewareManager` had no caller anywhere (a second chain no request passed through) and is deprecated. A project that uses none of this generates the same router plus one helper the guard now calls.
- **Real SQL transactions.** `DV.transaction` now runs the body between `BEGIN` and `COMMIT` on SQLite, PostgreSQL and MySQL (`DVTransactional`): the writes commit together or not at all, a failure rolls them back before the compensations run, a nested call is a savepoint, and another request's statements wait for the transaction instead of joining it (one connection per adapter). `attempts:` and `retryIf:` rerun the body after a rollback when the database picked it as a deadlock or serialization victim (PostgreSQL 40P01/40001, MySQL 1213/1205, SQLite busy). A model change published inside a transaction is delivered when it commits and dropped when it rolls back. The in-memory development database has no transactions; `DV.transaction` still runs there as a compensation unit.
- **Validation: rules on a model field and on a backend function, one error bag, a typed 422.** `DVRule` is the vocabulary (presence, type, size, text, sets and fields, `unique`/`exists` against a model, nested and list rules, custom classes, closures and rules registered by name). `@DVModel.validate(rules:, label:, messages:)` adds them to the five older attributes and the generated `save()` checks the whole set, throwing `DVModelRuleError` (now a `DVValidationFailed`) with every refused field. `@DVBackendFunction(rules:, messages:, attributes:)` checks a function's inputs before it runs and a parameter that is a data model is held to the model's own rules, whether or not the client checked; an `int` or `double` parameter that is not a number is now a 422 naming it (it was read as 0). A refusal answers 422 with `{"error": ..., "errors": {field: [messages]}}`; the generated client throws `DVValidationException` carrying the bag, and `DVForm` shows each message under its input and focuses the first. `DV.Validation.validate/check/extend/addMessages` serve input that is neither. English is built in and a locale catalogue (`validation.<rule>` keys, negotiated from `Accept-Language`) translates. Not built: Studio and the data API still check only the five older attributes; see the Validation section of NEW_SPEC.md.
- **Typed model queries (NEW_SPEC Models: "Queries").** Every generated model has `Model.where((row) => ...)`, `Model.orderBy`, `Model.query` and, with `softDelete`, `Model.withDeleted`, returning an immutable `DVQuery`. Typed fields (`DVTextField`, `DVNumberField`, `DVDateField`, `DVBoolField`, `DVEnumField` and nullable forms) give `>`, `>=`, `<`, `<=`, `between`, `equals`, `notEquals`, `oneOf`, `noneOf`, `isNull`, `isNotNull`, `contains`, `startsWith`, `endsWith`, `isTrue`, field-to-field `gtField` and `equalsField`, and combine with `&`, `|`, `~`. Terminal methods `all`, `first`, `firstOrNull`, `find`, `count`, `exists`, `sum`, `avg`, `min`, `max` and builders `limit`, `offset` are compiled to parameterised SQL on SQLite, PostgreSQL, MySQL and the in-memory development database; nothing is loaded to be filtered in Dart. `DVFilter` gained `not`, `inList`, `text` and `columns`, `DVSort` gained `nullsFirst`, and nulls now sort as the smallest value on every engine (PostgreSQL included). `DVRecordTable.select`, `countWhere` and `aggregate`. The in-memory development database also runs `IN`, `NOT`, `LIKE ... ESCAPE`, column-to-column comparisons, `COUNT/SUM/AVG/MIN/MAX(col)` and `NULLS FIRST/LAST`. `Model.withDeleted` is now a `DVQuery` and the generated `ModelWithDeleted` class is gone (call sites compile unchanged). A field named `where`, `orderBy`, `query` is refused (DV-QUERY-017). A record read on PostgreSQL now finds a camelCase column the server returned folded to lower case.

## 3.50.4 — 2026-12-10

- **Browser extension popups.** Links in a browser extension no longer crash on `chrome-extension://` addresses, and the route and prefetch checks no longer throw in an extension popup (#391, #392).
- **`DV.Platform.apps.closeApp(package)`: a home app's Recents can close an app, not only forget its card.** It calls `ActivityManager.killBackgroundProcesses`, and `dartvel.android.launcher: true` now declares the normal `android.permission.KILL_BACKGROUND_PROCESSES` in the generated manifest. Android's own limit, stated in its docs: from Android 14 an app can stop only its own processes, so there the call answers `false` and does nothing to other apps; before that it stops the package's background processes only (not a foreground app, not one a foreground service keeps alive). `canClose` says whether the platform has the call; elsewhere `closeApp` throws `UnsupportedError`. The Android bindings now include `android.app.ActivityManager`.

## 3.50.3 — 2026-12-06

- **`dartvel.server.requestTimeoutSeconds`.** The generated server read no configuration for how long one request may take, so every app had the runtime's 60 seconds: a 40 MB file uploaded from a slow connection was answered 408 (found on a Dartvel Cloud macOS build). The setting is a positive whole number of seconds and reaches the serve call; unset keeps 60. See docs/web-server-binary.md.

## 3.50.2 — 2026-12-06

- **A link from an ad opens as fast as the plain link.** The server's page cache ignores the query string on a cacheable page: `fbclid`, `gclid`, `utm_*` and any other parameter no longer make the server render the page again, so every click from a Facebook or WhatsApp ad (each with its own `fbclid`) is served the cached page at once instead of waiting for a fresh render (9–11 s on sigmadev.digital's pricing page). Resolvers never see tracking parameters; the browser still has them for analytics. The cache keys `Accept-Language` by language only.
- **The CSS minifier is linear.** Dropping each rule's last semicolon copied everything written so far once per closing brace, about 3.5 s per pass on a 593 KB layout stylesheet, run twice per render. It now holds the semicolon back instead.
- **One redirect, not two.** `dartvel.hosts` entries take `keepPath`, so `www.` to the apex and an old path to its new page (`/build` to `/pricing-plans-and-services`) are one 301 to the final address, query kept.
- **Counting never stands between a visitor and what they pressed.** A tap on a booking or outbound link opens its destination inside the tap; the count is queued and sent on the next event-loop turn by `sendBeacon`, never awaited, so a dead or slow analytics endpoint holds up neither the first frame, the link nor the next tap.
- **Link previews use the app's own theme.** A link's preview card is drawn in the theme the link is drawn in (it sat in the root overlay and fell back to the framework default, so a navy site previewed in black and white), and `dartvel.theme` in `pubspec.yaml` (light and dark colours) feeds the generated root theme through `dvProjectTheme`.
- **One Flutterwave or Paystack account for several apps, and refunds.** `referencePrefix: chop-` in `dartvel.billing` makes every order reference start with `chop-` and refuses an order under another prefix, so two apps on one merchant can never create the same transaction reference; a correctly signed webhook for another app's order is acknowledged as `DVBillingWebhookResult.foreign` and acted on by nobody (Flutterwave sends every event to the one address on its dashboard). The other apps confirm from the buyer's return: `DV.Billing.returnReference(query)` reads `tx_ref`, `reference` or `trxref` when it is under the app's prefix, and `orderStatus` asks the API. `DV.Billing.refundOrder(transactionId:, amount:)` refunds in full or in part on Flutterwave (`POST /v3/transactions/:id/refund`) and Paystack (`POST /refund`); a provider without a refund API refuses with a `DVBillingError` instead of looking done. Dollar orders are tested beside naira, and `billing_flutterwave_sandbox_test.dart` (tagged `live`, test keys only) runs the adapter against Flutterwave's test mode.


## 3.50.1 — 2026-12-05

- **Visits, clicks and referrers, counted on your own server, with consent.** `dartvel.analytics.interactions: true` counts every page the shell shows, every `DVNavLink` and every control with `.onTap()` (named by its tooltip or words, with its page and destination), and the referring site and `utm_source`/`utm_medium`/`utm_campaign` once per session. Nothing is counted, stored or sent until the visitor accepts the consent category (`analytics` by default); withdrawing consent drops the queue and the session at once; Do Not Track and Global Privacy Control count as no. Routes lose their ids, links their query, `mailto:`/`tel:`/`sms:` links keep only the scheme, and names holding an email address or phone number are dropped. `.track('book_whatsapp')` on a control (or `track:` on a `DVNavLink`) counts it as a named event, `.untracked()` leaves it out, and `@DVPage(analytics: DVPageAnalytics.off)` or `DVPageAnalytics(clicks: false)` wins over the app for one page. Batches go to `<api>/_dartvel/analytics/collect` (sendBeacon when the page is hidden), are cleaned again and budgeted per client there, and are kept as daily counts for `retentionDays` (395) with a capped raw sample (`sampleCap`, 500 a day, at most 30 days). With the Google Analytics module mounted the same clicks go to GA4 as `click`, `outbound_click` (with `link_domain`) and each named event. Studio has an Analytics screen (`/__studio/analytics`, server-rendered like every screen) with totals, named events per 100 visits, top pages, top clicks, referrers and each day, and `/__studio/api/analytics/export` downloads the counts as JSON. `DVInteractionSettings.privacyNotice()` writes the privacy-page paragraphs from the settings.
- **Attribution waits for consent too.** Where a consent policy is declared, `DV.Analytics.attribution` (first and last touch: campaign, click ids, referrer, landing page) is held in memory until the visitor grants the measurement category (the interactions category, else `analytics`), written to the device on the grant and removed on a refusal or a withdrawal, including what an earlier version wrote before asking. An app with no consent policy keeps it from the first page as before.
- **Site search reads what a page says, not its styling or its menu.** A page's text for search (`DVSitePages`) dropped the SSR-first document's inline CSS and scripts, and recognises the shared header and navigation as chrome even though the layout capture gives each page's links their own ids: dartvel.dev's snippets read "...overflow:visible;clip-path:none... Search the site Dartvel, home Docs Features...".
- **`tool/deploy_site_server.sh` never rolls dartvel.dev back by itself.** A release that fails its checks stays live and the script exits non-zero (fix forward; `--rollback` when the owner asks), and a `dart` below the repository's floor stops the deploy before anything is installed: the 3.50.0 deploy's page check ran on Dart 3.13 and swapped the old release back.


## 3.50.0 — 2026-12-05

- **A widget test can show any generated page.** On Flutter 3.50 a deferred page library finishes loading in real time while a widget test runs in fake time, so a page a test pumped without loading it first never left its loading state (sigmadev's cart test). The generated client lists every page loader (`dartvelDeferredPageLoaders`), and `dartvel routes` writes `test/flutter_test_config.dart` to load them all first, unless the app has its own.
- **Dartvel 3.50 is built on Flutter 3.50.2 and Dart 3.14.2.** Dart 3.14.0 and Flutter 3.50.0 are the new floor of every package and of `dartvel create`. Android projects get Flutter 3.50's defaults (AGP 9.3.1, Gradle 9.5, compile and target SDK 36, minimum SDK 24), and a release build ignores Intent extras another app sends to the Flutter activity.
- **The wasm app is code-split by Flutter itself.** Web builds pass `--enable-wasm-deferred-loading`; the second dart2wasm compile Dartvel used to run beside Flutter's is gone, so a wasm build compiles once. Each page still loads only its own modules (`main.dart_module<N>.wasm`).
- **Safari 26.2+ and Firefox 147+ run the wasm app** (Chromium already did). `dartvel.web.wasm` still turns wasm off.
- **dart2js builds refuse `dart:html`, `dart:js` and `dart:js_util`** (`--no-deprecated-js-interop`), as the wasm app always has. `dartvel.web.deprecatedJsInterop: true` allows them again.
- **Reduced motion covers iOS Reduce Motion** as well as Android's Remove animations and the web's `prefers-reduced-motion`. `DV.Auth.askForCode` takes `barrierBuilder` and `sentBy` (an e-mailed code autofills as `emailOTPCode` on Android), and `DVBox.scrollableList` takes `itemExtentBuilder`.
- **A dialog with an app-drawn barrier is handed the barrier `showDialog` draws.** material_ui 1.12 moved that default to the colour scheme's scrim at 32% under Material 3; Dartvel's own barrier route still used black at 54%.
- **The server's Rust security fixes really ship.** dartvel_shelf's six prebuilt libraries are rebuilt from the updated Cargo.lock; 3.47.28 carried libraries built from the old one.
- **The CLI prints its emoji again.** Since 3.47.20 every ✅, ❌ and ⚠️ in `dartvel build` output came out as mojibake (`â`), from a double-encoded source file.
- **`dartvel init` adds `material_ui` and `cupertino_ui`** with the rest of what dartvel_flutter depends on.
- **Widget tests find a Dartvel control by its tooltip with `find.dvTooltip`** from the new `package:dartvel_flutter/testing.dart`; `dartvel upgrade --project` moves an app's tests off `find.byTooltip`, which finds nothing on a Dartvel control under Flutter 3.50.
- **Breaking:** Dartvel's widgets are built on `material_ui` and `cupertino_ui`. Flutter 3.50 deprecates `package:flutter/material.dart` and `package:flutter/cupertino.dart` for those packages, and they are separate copies of the libraries, not re-exports: `material_ui`'s `Theme`, `Material`, `MaterialApp` and `TextField` are different classes from `flutter/material`'s. Every import in dartvel_flutter, dartvel_windowing, the site, the examples and the preview app moved (with Flutter's own `dart fix --code=migrate_design_widgets`), and dartvel_flutter depends on `material_ui: ^1.11.1` and `cupertino_ui: ^1.1.7`. An application must move too, or its pages are built on a second Material library that finds no `Material` above it and is never given the app's theme; `dartvel upgrade --project` does it. A host app that mounts Dartvel's router (`dartvelGoRouter`) must use `material_ui`'s `MaterialApp`.
- In widget tests, `find.byTooltip` no longer finds a Dartvel control's tooltip. flutter_test 3.50.1 matches only `flutter/material`'s `Tooltip` when the tooltip adds nothing to the semantics tree, and every Dartvel control names itself once, by its own label, with a `material_ui` `Tooltip` that is excluded from semantics. Use `find.dvTooltip('Save')` from the new `package:dartvel_flutter/testing.dart`: flutter_test's rule read off material_ui's class, so it finds every tooltip `find.byTooltip` did too. `dartvel upgrade --project` moves an app's `test/` and `integration_test/` onto it (sigmadev.digital had 28 tests on `find.byTooltip`).
- Shell routes and the router's error page keep their Material page. go_router 14 picks the page for a route with a plain `builder` by looking for `flutter/material`'s `MaterialApp`, which a `material_ui` app is not, and would fall back to a page with no transition; `DVShellRoute`, `DVStatefulShellRoute` and `DVRouter(errorBuilder: ...)` now ask for a `MaterialPage` themselves.
- New projects, the generated client and `dartvel generate` output import `package:material_ui/material_ui.dart`, never the `package:flutter/material.dart` Flutter 3.50 deprecates, and `dartvel create` writes `material_ui: ^1.11.1` (one constant, `dvMaterialUiVersion`, beside `dartvelPackageVersion`; a test holds it to what dartvel_flutter declares).
- `dartvel upgrade --project` moves an application onto `material_ui`/`cupertino_ui`. It adds `material_ui` to a Flutter project that depends on dartvel_flutter (and `cupertino_ui` where a source imports `flutter/cupertino.dart`) at the versions Dartvel was tested on, resolves, then runs Flutter's `dart fix --apply --code=migrate_design_widgets` in the project and each local module that imports either library. A failed fix, or an import the fix left behind, is named and the command exits 1. A project already on this release but still on the old imports is moved too.
- `tool/ci/design_imports_check.dart` fails when any tracked Dart file, generator templates and their strings included, names `flutter/material` or `flutter/cupertino`.
- **Rust dependencies carry the security fixes.** The Rust parts built into the server binary now lock rustls 0.23.48, rustls-webpki 0.103.17, webpki-roots 1.0.12, tokio 1.54.1, quinn-proto 0.11.19, quinn-udp 0.5.16, rustix 1.1.6 and zstd 0.13.6 (zstd-safe 7.4.2, zstd-sys 2.2.0). This closes the published advisories against the earlier versions: TLS secrets shown by Debug formatting, distrusted certificate intermediates accepted, QUIC panics a remote peer could trigger, and use-after-free and out-of-bounds reads in zstd. No API change.

## 3.47.28 — 2026-12-05

- **Cards in a grid row can end level.** `DVBox.grid(..., crossAlign: DVCrossAlign.stretch)` (and `.grid(crossAlign:)`) gives every cell of a row the height of its tallest cell, the way a CSS grid lays out its items, so a card with a longer line no longer stands taller than its neighbours. `center` and `end` place shorter cells in the middle or at the bottom of the row. Without it a grid lays out exactly as before.
- **Fields of a server-rendered page take typing while the app starts.** With SSR-first, from the moment Flutter started until it took the page over (six seconds and more on a phone on 3G), a tap or click on a field of the page typed nothing: Flutter took the keyboard straight back to its own view, behind the page. Typing before Flutter started, and after the handover, already worked. Now the field keeps the keyboard, and what was typed, with the caret and the focus, is in the app's field when it takes over, so results recompute at once. Keyboard scrolling no longer pulls focus back into the app when it leaves for something outside it (a field of the page, a platform view, another window); it takes the keys again when focus comes back.
- **Depth and motion on the modifier chain.** `.liftOnHover()` raises a box a few pixels and deepens its shadow under the mouse, `.pressScale()` gives it a little under a press, `.interactive()` is both (the card and link preset), `.tilt()` turns hero media toward the mouse in 3D with `.parallax(depth)` layers drifting inside it, and `.depth(0..5)` is one soft shadow scale for every surface. `.revealOnScroll(order: n)` staggers a row, `.focusRing(color)` colours the keyboard ring, and `.motion(const DVMotion(...))` sets the values for a page or section. App-wide defaults come from `dartvel.motion` in `pubspec.yaml`.
- **All of it respects reduced motion and never shifts the layout.** Only transform and opacity change, so nothing around a box moves; the system's reduced-motion setting, `DV.Accessibility`, `dartvel.motion.enabled: false` and `.motion(DVMotion(enabled: false))` keep every box still. The tilt and the lift follow a mouse only, so a phone never tilts. No semantics node, focus stop or tooltip is added, so keyboard and screen-reader behaviour and the server-rendered page are unchanged.
- **Page transitions follow reduced motion.** With it on (or motion turned off for the app), the next page simply appears.
- **A revealed section on the first screen is never hidden.** `revealOnScroll` used to start every section at opacity 0, so on an SSR-first page the content already on screen blanked and faded back in when the app took over. What is on screen at the first layout now stays as it is; only sections below the fold rise in when scrolled to.
- **Every page now unfurls as a real link-preview card.** `dartvel build web` and `web-server` draw a 1200x630 card for each public route while it is open in Chrome for the SSR-first capture: your logo and name, the page title as a large headline sized to fit (balanced lines, never a broken word), one line from its description, and a screenshot of the page beside it, in your app's theme and fonts. It is `og:image`/`twitter:image` with `og:image:width`, `og:image:height` and `og:image:alt`. On by default. Before, every page showed `dartvel.seo.image`, the app icon unless set.
- **Cards are an SEO setting, global and per page.** `dartvel.seo.card` in pubspec.yaml (`false`, or `layout`, `scheme`, `headline`, `subline`, `eyebrow`, `image`, `logo`, `background`, `foreground`, `accent`, `font`, `headlineSize`, `padding`) and `@DVPage(card: DVSeoCard(...))` merge field by field through `SeoProps.merge`, the page winning. `@DVPage(image:)` uses your own picture instead; `DVSeoCard(enabled: false)` turns a page's card off. A card can be drawn by your own widget: `DVSeoCard(builder: myCard)` for a page, `DVSeoCardView.template = myCard` for all.
- **A changed card is a new URL.** Cards are JPEGs (about 100 KB, under WhatsApp's limit) at `og/<route>.<hash>.jpg`, served immutable by the binary, so X, WhatsApp and Slack never show a stale cached picture (the reason dartvel.dev still unfurled as "Flutter, full stack." after its card was redrawn). An unchanged page reuses its card with its capture.
- **Cost:** on dartvel.dev (69 routes, 6 tabs) cards took 161-178 s of 1,238-1,270 s route time (13-14%), about 2.5 s a route, or roughly 30 s of the 230 s capture stage; nothing when the capture is reused.
- **Every link shows a preview by default.** Hovering, focusing or long-pressing any `DVNavLink` shows a card: your own pages as before (or their title and description when no preview is registered), other sites with their title, description, site name, icon and picture, and files, email addresses and phone numbers with what they are and where they go. Links to other sites, PDFs and contact cards showed nothing before. `preview: DVLinkPreview.none` turns it off.
- **The server reads other sites for those cards, safely.** Every Dartvel server answers `GET /_dartvel/link-preview?url=`: http and https only, never an address inside your network (checked before connecting and after each of at most three redirects, IPv4 and IPv6), five seconds, 512 KB, HTML only, plain text out, cached for a day, 30 new pages a minute per visitor. The card's picture is served from your own address, so your page's security policy is unchanged.

## 3.47.27 — 2026-12-04

- **A data model with a nullable list, map or nested model field compiles again.** 3.47.26 generated a `save()` for such a field that Dart refused to compile (a class field does not count as non-null after a null check), so an app with one could not build. If you are on 3.47.26, move to 3.47.27.
- **`dartvel routes` is about twice as fast on apps with many widgets.** It reads each file's top-level names once per generation instead of once per widget, page or job in it: 12.9 s to 6.3 s on a 550-file app, with identical output.
- **The Rust port of the Dart SDK and Flutter is in the repository** under `experiments/`, labelled not shipped; only the syntax check behind `dartvel build` uses Rust today.

## 3.47.26 — 2026-12-04

- **Data models with a list, a map or a nested model save.** Such a field went into the database row as the Dart object, so SQLite refused the statement and every `save()` of the model failed with a 500. It is now stored as JSON text, which reading already expected.
- **Mounted modules with pages and server code build and run.** A module mounted into an application keeps its server imports, its tables are created by the server that runs it, its generated client is no longer refused by module trust, and its pages are drawn the way the module's own routes draw them: route parameters, query, page shell and the parent's layouts.
- **dartvel.dev links to Dartvel Cloud.** The Cloud page shows hosting, the real plan prices and "Start with Cloud" / "Sign in"; the home page links Cloud.

## 3.47.25 — 2026-12-03

- **A right-click on an image is about the image.** Images offer "Open image in a new tab", "Save image" and "Copy image address" above the page's own items, where they used to get only the page's selection menu.
- **Builds reuse one cache per app across checkouts.** The build cache lives in `~/.dartvel/cache/builds/<app>` (or `DARTVEL_BUILD_CACHE`), so a fresh worktree or clone of an app no longer starts every build cold.
- **Links to other sites open in a new tab before the app takes over.** The server-rendered page writes them with `target="_blank" rel="noopener"`, as the running app opens them; links to the app's own pages, its `seo.siteUrl` and its `dartvel.hosts` stay in the tab.
- **A missing page arrives as the not-found page.** A web-server build answers a path nothing serves with 404 and the server-rendered /404 page, where it used to send the bare shell, so the visitor saw the splash and "Loading..." first. Its canonical address and breadcrumbs are the not-found page's own, so they never repeat the address that was asked for.
- **SSR-first builds capture the layout faster.** The page watches for the app to settle and takes each picture itself, instead of the build asking every 100 ms: about 45% faster, with byte-identical output.
- **dartvel.dev says Dart and Flutter.** The site title, description, hero, comparison pages and social card name both, not only Flutter.

## 3.47.24 — 2026-12-01

- **Sitemap, canonical address and link preview without configuring them.** `dartvel.seo.siteUrl` now defaults to a public https `prodBackendHost` and `seo.image` to the app icon (`icons/Icon-512.png`). A site that set neither used to ship no sitemap.xml, no readable /sitemap page, no og:url, and unfurled on WhatsApp as bare text.
- **A link's preview carries its tooltip.** Resting on the words of a `DVNavLink` whose words have a tooltip now opens the preview card (the tooltip kept it from ever building), and the card's address line names the link, e.g. `/services (Nails, lashes, massage)`.
- **Commas inside a widget's default text stay in the text.** `@DVFunctionalWidget` split parameters at every comma, so a default like `'Hello, I would like to book.'` was generated as `'Hello, final I would like to book.'`.
- **The "To the bottom / Back to top" button is on for every layout's long pages.** A layout turns it off with `pageScrollToTop: false`.

## 3.47.23 — 2026-11-29

- **Crash reporting works on locked-down servers.** A server keeps crash records in `DARTVEL_CRASH_DIR` when set, else in `crashes` inside `DARTVEL_DATA_DIR`, else in `.dartvel/crashes` beside the binary. A systemd service that may write only to its data directory used to start with crash reporting off ("crash reporting could not be installed").

## 3.47.22 — 2026-11-28

- **A nested data model gets its own test factory.** A field holding another model (`Author author`) now defaults to `AuthorFactory().create()` in the generated test factory, so `ArticleFactory().create()` works without passing it.
- **A model with no usable key is refused with a reason.** When a model has no `id` and its first field is a list, map or another model, generation stops and says which field to add, instead of keying records on that field.
- **Android home app: Recents settings open at the service.** The home screen's double tap opens Accessibility settings scrolled to and highlighting the Recents service, instead of the top of the list.

## 3.47.21 — 2026-11-28

- **Data models take enum, list and nested-model fields over the wire.** An enum field leaves `toJson` as its name and comes back through `values.byName` (it used to go out as the enum object, so `jsonEncode` threw and a backend function answering with the model was a 500), inside lists and maps too and in rows read from storage; a list of models leaves as maps. A `List` field compiles in the generated class (a bare `List` there was the class's static `List` widget; the class now writes `core.List`).
- **A defaulted or nullable field is optional when creating a record.** The generated constructor made every field `required`; `Article(id: ..., title: ...)` now keeps the declared defaults. The test factory defaults a list or map of enums or models to empty instead of stopping generation.
- **Page data reads the query string.** `DVPageRequest.query` holds the URL's query parameters on both servers (`dartvel build`'s web-server and dartvel_shelf), so `/search?q=vpn` renders its results on the server; the page-data cache keeps each query apart.
- This release supersedes 3.47.20's GitHub release, which was published to pub.dev and npm but never got its binaries, so the CLI binaries, `latest.json` and the Homebrew tap go from 3.47.19 to 3.47.21.

- Accessibility panel wording: with no English voice on the device, the note for English now reads "No English voice on this device; prompts are shown as text" (it said "read in English", which is the fallback for other languages). The voice language menu is labelled "Language" under its "Voice language" heading, so the label is no longer cut off on a phone ("Language voice mode speaks and li…" at 390 px).
- `DVTimerCountdown` takes the modifier chain (`DVTimerCountdown(timer).fontSize(40)`), so an app styles the countdown as it styles a `DVText`.

## 3.47.20 — 2026-11-26

- **Timers that ring: `DV.Timers` (`dartvel.timers: true`).** Named countdowns, several at once, kept across a reload or a restart: `DV.Timers.start(label, duration, id:, route:)`, `snooze`, `pause`, `resume`, `dismiss`, `watch(context)`. A timer rings with a chime, a vibration and a notification. On the web the one service worker gives the notification +1 min and +5 min buttons, swiping it away dismisses the timer and a button pressed with every window closed opens the app with the action in the address; it rings while a tab or window is open, in the background included, and `DV.Timers.reach` says plainly that a closed browser cannot ring. On Android the build writes `DartvelTimerReceiver` beside MainActivity: a system alarm-clock alarm, an insistent alarm-sound notification with +1 min, +5 min and Dismiss, re-armed after a reboot, so a timer rings with the app closed and the screen off. `DVTimerCountdown` shows `14:05` and gives a screen reader a polite live region that changes once a minute, then at 30 and 10 seconds. iOS and the desktop ring through the plain local notification while the app runs.

## 3.47.19 — 2026-11-26

- **Models kept on the device.** `@DVModel(storage: DVModelStorage.device)` declares a settings object (a text size, a voice language) as a data model kept on the visitor's device instead of the database: the generator writes a value class with `==`, `hashCode`, `copyWith` and a tolerant JSON codec, kept in the new `DVPreferenceStore` (`localStorage` in a browser, a small file on a device) under `storageKey:` or `<package>.<Model>`. `Model.kept` is read before the first frame, `model.keep()` saves it and rebuilds widgets reading `context.global<Model>()`, `Model.forget()` clears it. Declared outside `lib/models/` (one there stops the build); every field needs a default. The framework's own accessibility and voice settings are generated by the same emitter.
- **The modifier chain goes on the widget, as the spec writes it:** `DVText('Where voice mode sits').fontSize(17).fontWeight(.w700).color(ink)`, `DVBox(child).padding(12).rounded(8).tooltip('Open').onTap(open)`, on `DVBox.list(...)` and `DVBox.row(...)` too. Every `DVModifier` step is a method of `DVText`, `DVBox`, `DVChoice` and `DVSwitch` (`DVModifierChain`), with the same parameters, applied to the modifier the widget already has, so it draws exactly what the same chain on a `DVModifier` draws; a tap or drop target is still reported at the application's own line. The mixin is written from `DVModifier` by `packages/dartvel_flutter/tool/modifier_chain_source.dart`, and a test fails when the two disagree. `.modifier(shared)` still layers a shared `DVModifier` value. The README, the spec, the docs, the docs samples and the `dartvel create` / `dartvel generate page` scaffolds use the chain; `DVText('...', DVModifier()...)` and `.modifier(DVModifier()...)` are the old shape.
- **`DVChoice` and `DVSwitch`.** `DVChoice<T>(options:, selected:, name:, onChanged:, label:, optionTooltip:)` picks one of a few values as chips that wrap (never past the edge at a large text size on a phone), or `style: .menu` for a longer list; each option is a button a screen reader hears as selected or not, and Tab and Space reach and pick it. `DVSwitch(label:, explanation:, value:, onChanged:)` is one row that is one control: a tap or Space anywhere flips it, one Tab stop, the label as its tooltip and name and the explanation as its hint; without `onChanged` it shows its value and cannot be changed. Application code no longer needs Flutter's `SegmentedButton`, `DropdownButtonFormField`, `ChoiceChip` or `SwitchListTile`.
- **Accessibility controls: everything generic is the framework's, typed.** An app opts in with `dartvel.accessibility.defaultControls` and writes no settings code.
  - **Voice mode's settings** join the panel with `defaultControls.voice`: where voice mode sits (`DVVoicePosition.top` or `.centre`, with `.alignment` for the overlay) and the language it speaks, from the languages the app names (`languages: [en, pcm, yo]`, codes from the `DVVoiceLanguage` catalog; `machineTranslated:` marks prompts a machine translated). Beside the language the panel says what the device can do (`dvVoiceAvailability`): no voice for it, a browser that cannot speak, prompts machine translated. `DV.Accessibility.speech` (`DVSpeech`) speaks and listens through the Web Speech API in a browser and is silent elsewhere. Read on `DV.Accessibility.controls.voiceSettings` and `.voiceLanguage`. Taken from PaySeal, which now keeps none of it.
  - **`defaultControls.formerKey`** names the storage key an app kept its own display or voice settings under before; each visitor's text size, contrast, motion, voice position and language are carried over once, and the old value is left.
  - **What a visitor chose is a data model kept on the device.** `DVAccessibilitySettings` and `DVVoiceSettings` are generated from the framework's own `@DVModel(storage: DVModelStorage.device)` (equality, `copyWith`, the stored JSON); the hand-written class is gone. `DVAccessibilitySettings(textSize: ...)` is now `DVAccessibilitySettings(textScale: ...)`, with `.textSize` still there to read; the stored JSON is unchanged, so nobody loses their settings.
  - **`DVPreferenceStore`**: small per-visitor values read before the first frame (localStorage in a browser, a file per key on a device). `DVAccessibilityStore` and `install(store:)` are deprecated; tests set `DVPreferenceStore.instance = DVMemoryPreferenceStore()`.
  - The panel is built from Dartvel primitives in the chain style (`DVChoice`, `DVSwitch`, `DVText(...).fontSize(17)...`).

## 3.47.18 — 2026-11-26

- **Faster web builds, cold and hot, with the same output.** Measured on sigmadev.digital (225 routes, web-server, shared 8-core server) and a fresh `dartvel create` app; sigmadev.digital cold 27.6 min to 21.7 min, after a one-line page edit 23.1 min to 13.1 min (38 of 225 routes read again, 187 reused); the small app is all compile and did not get faster. The table is in `docs/web-performance.md`. Every compiled file, every prerendered document and every served page is byte-identical to a build before these changes, except where a page prints a clock or random values (four sigmadev.digital tools).
  - **A rebuild re-reads only the routes whose code changed.** A route's semantics and SSR-first capture used to be reused only when the whole web output was unchanged, and an edit to one line of one page changed `main.dart.js` and one wasm module, so all 225 routes were read again (eleven minutes). A capture is now keyed by every other file of the web output, the route, the capture version and the browser (path and version, new), and keeps the app code files (`main.dart.js` and its parts, `main.dart.wasm`, `main.dart.mjs`, the deferred modules) its browser tab fetched from boot to the end of the route's read, with their hashes; it is reused only while every one of them is byte-identical. While the capture reads, links preload nothing (`DVRoutePrefetch.offForCapture`): a preload fetches another page's code without running it, and through the header and footer links every route had fetched 114 to 150 of 370 modules.
  - **Flutter's throwaway wasm module is compiled at `-O0`.** The deferred-loading compile replaces Flutter's one-module `main.dart.wasm`, so Flutter is asked for it without binaryen and the deferred compile gets the `-O2` it had (its command is argument for argument what it was; dart2js stays at `-O4`). If the split fails, an optimised one-module compile replaces the `-O0` module. A JavaScript-only build skips Flutter's wasm dry run. (From #240; its Android parts are not in this release.)
  - **The SSR-first documents and the data-page theme are laid out on every core.** Both were worked out one route after another on one core after the read (23 s and 26 s for 225 routes).
  - **The semantics read fits the memory the build may use.** It keeps no more pages open than fit in `MemAvailable`, or the build's cgroup limit less what it holds besides page cache, with 1.5 GB kept back (700 MB a page); `--capture-jobs` still overrides it.
  - **Subset fonts are kept for every project on the machine** (`~/.dartvel/cache/web_fonts/<version>`, keyed also by the font-subset binary, trimmed to 128 MB), so a fresh checkout does not subset them again.
  - **Every build prints where its time went** and writes it to `build/dartvel_build_timings.json`: generation, Flutter's compile with dart2js, Flutter's dart2wasm and the deferred split apart, image variants, fonts, the read (median and slowest routes, app boots), the routes manifest and its parts, Studio, docs, minify and the pack.
- **Runtime off switches.** A framework feature can be turned off on a running web-server binary by setting `DARTVEL_OFF` in its environment (or `.env`) and restarting it, with no rebuild. A production hotfix on sigmadev.digital needed a 25-minute rebuild to turn off one feature (the page scroll button). Switches: `page-scroll-button` (no "To the bottom / Back to top" button or tap target), `ssr-first` (each page served as a `ssrFirst: false` build serves it), `analytics` (every analytics module: Meta Pixel and Google Analytics load no vendor script and the server forwards nothing), `module:<id>` (one mounted module) and `cache-warm`. The server logs which are on at start, and names any it does not know. The browser learns about client switches from one `<meta name="dartvel-off">` tag; with nothing off no tag is added and every page is byte for byte what it was.
- **The page cache is warmed at start.** After the web-server binds, it renders each static, cacheable page into its rendered-page cache, one at a time, so the first visitor gets a kept page: once without Accept-Language (as crawlers ask) and, for a site with locales, once in the default locale. It logs how many pages and how long. `DARTVEL_OFF=cache-warm` turns it off.
- **Kept pages are shared between visitors.** The rendered-page cache keyed on every request header, so behind a proxy each visitor's X-Forwarded-For and User-Agent made a new entry and a page rendered for one was never served to the next. It now keys on the URL and the headers a kept page can depend on: the host, Accept-Language, the theme, locale and Sec-GPC headers, and the tenant header (every header when an application resolver picks the tenant).

## 3.47.17 — 2026-11-26

- **`dartvel.accessibility.controls` is now `dartvel.accessibility.defaultControls`** (and `DartvelConfig.accessibilityControls` is `accessibilityDefaultControls`, `DVAccessibilityControlsConfig` is `DVAccessibilityDefaultControlsConfig`). Same values: `defaultControls: true`, or a map such as `defaultControls: {floatingButton: false}`. The old key, field and class name still work in this release, and the build and `dartvel doctor` print a warning naming the new key; they are removed in the next release. Both keys at once stops the build.
- With SSR-first, a link on the fold keeps its own words and its box. The semantics host clips a box to the screen, so at a phone's width a link whose words are painted just below the screen's bottom edge came as a sliver with its words outside it; a heading further down with the same words took them, the link was left with no box (not shown and not reachable before the app took over) and the heading's words were drawn again as decoration (sigmadev.digital's pricing page at 360 and 390, 3.47.14 to 3.47.16). A box cut by the screen's bottom or right edge now reaches past it, grows to hold the words it took, and text with no box of its own leaves a control's own words to that control.
- `dartvel upgrade --project` moves the first-party modules (`dartvel_google_analytics`, `dartvel_meta_pixel`, ...) with the framework. They are published with every release, and one left on an older release is no longer "released with the framework", so the next build refused it as an unpinned module (sigmadev.digital on 3.47.15 with its analytics and pixel modules still on 3.47.13).

## 3.47.16 — 2026-11-26

- **Accessibility controls for every app, opt-in.** `dartvel.accessibility.controls: true` in pubspec.yaml (or `accessibilityControls` on a `DartvelConfig` class) gives every page an accessibility button that opens a panel with text size (Default, Large 135%, Larger 170%, on top of the device's own size), high contrast and reduced motion. Each choice applies to the whole app at once, in the app's own theme light and dark (its `highContrastTheme` when it has one, else one made from its theme with `dvHighContrastTheme`), and is kept for the visitor (localStorage in a browser, a file on a device; `DV.Accessibility.controls`). The device's reduce-motion and more-contrast settings always count and cannot be turned off from the panel. The button floats in the bottom corner of every page; with `controls: {floatingButton: false}` the app places `DVAccessibilityButton()` itself (in its header), and can add its own settings to the panel (`more:`) and name them (`tooltip:`). With SSR-first the head reads the stored settings before the first paint: reduced motion skips the handover's fade, and large text or high contrast shows the server-rendered page as a reading column in the visitor's text size and colours until the app takes over. Taken from PaySeal's own low-vision panel, which now uses this.

## 3.47.15 — 2026-11-26

- The long-page "To the bottom / Back to top" button (`pageScrollToTop`) takes clicks only on its own 44 px circle. Its semantics node was not a node of its own, so where nothing beside it had a tap or a name of its own (sigmadev.digital's header links are separate nodes), Flutter merged its name, role and tap up into the page shell's node, which fills the window: after the app took over, a click on an empty part of the header or the page scrolled to the bottom, the next one back to the top. 3.47.11 (#326) had only kept the server-rendered document from drawing that node over the page. The button is now a semantics container, and a browser test builds an app with `flutter build web` and presses it with a mouse and a finger at 390 and 1366 px.

## 3.47.14 — 2026-11-26

- With SSR-first, every link's words on screen are findable and selectable before the app loads. A link or button whose name is not the words it paints (EatingToday's header "Browse every recipe" painting "Recipes" and "Start planning for free" painting "Create account"; ChopDesk's "Set up your restaurant, first month free" painting "Set up your restaurant", "Order from the demo menu" painting "Try the demo menu") held only its name, hidden from the eye, while the painted words were CSS content in the decoration layer: Ctrl+F found nothing for them and they could not be selected. Such a control now carries its painted words as text of its own (`aria-hidden`, so a screen reader hears the name once; shown only while the document is laid out).
- With SSR-first, a link's text takes only words painted in its own box. ChopDesk's header link "Sign in to your desk" (painting "Sign in") came first in the sign-in page's document and took the page's heading of the same words, painted far below it: the heading lost its text and the header held a heading-sized line in a button-sized box. The landing page's header "Start free" link likewise took the hero button's "Set up your restaurant".
- With SSR-first, a page the build could not capture is laid out in the app's look instead of a plain reading column. A parameterised route's document is written by the server from the data on each request (ChopDesk's menu at `/r/<slug>`), so there is no paint snapshot of it. The web-server build now works out, from every page it did capture, the font, size, weight and colours (light and dark) the app gives each heading level, a paragraph, a list item and a link, the column it sets its text in and where it starts at each captured width, and the space after each kind of block, and writes that into the shell (`<style id="dv-ssr-theme">`); the server wraps such a data document in it, through the same render function as every other page.
- Text the app cuts short (an ellipsis, a line clamp) is whole in the SSR-first document, so find reaches all of it; a test now holds this. The "2 of 20" EatingToday recipe titles reported as cut off were the gate's check searching each link's accessible name ("Recipe for ...", whose "Recipe for" the app does not paint); every visible title was already found.

## 3.47.13 — 2026-11-26

- The held SSR-first handover never strands the page. A failure while it waited for the app's field (reading the document's field threw, in a test) left the handover waiting for good: the document stayed over a running app. Now the app takes the page and the failure is reported.

## 3.47.12 — 2026-11-26

- With SSR-first, what a visitor typed on a sign-in page before the app loaded is no longer lost. The sign-in form of eatingtoday, Elena, Wahala, Tori and Cloud is built after the app's first frame, once the session check says nobody is signed in, so at the handover there was no app field to carry the text into, and the document went away with it. The handover now waits for the app's field: the document stays the page and keeps taking typing, and the text, caret and focus go over as soon as the field is there (or the app goes to another address, or 6 s pass; with nothing typed nothing waits). The app's first frame focusing its view or a node of its semantics behind the document no longer takes the keyboard from the field being typed in.
- With SSR-first, a page whose `DVPageData` document only repeats what the app's page says is laid out in the app's look. On a web-server build the data's document replaced the page the build had captured and laid out, so ChopDesk's sign-in and sign-up pages went out as a plain reading column and jumped at the handover. When every heading, paragraph and link of the document is already in the captured page, the captured page is served, under the data's title, description and structured data; a document with anything more (a job list, a record's page) is served as written.
- A form that reads the server-rendered field as it is built (the sign-in page's `dvTakeOverServerField`) no longer empties it while an SSR-first document is the page. eatingtoday's sign-in emptied the visitor's email field under their fingers, and the form built again after the session check found it taken, so the text was in neither field. The handover carries the fields and then empties each one it carried, so nothing typed is left in the page and a later form does not take it twice.
- A mouse press no longer logs `Exception: Exception` on wasm builds. The browser-click listener read the pointer's `clientX` as an integer (package:web declares it `int`); Chrome gives it as a fraction of a pixel, which dart2wasm refuses, so every press on a button (sigmadev.digital's cookie "Accept all", "To the bottom") threw out of the browser's event dispatch. Pointer and drop positions are read as numbers.

## 3.47.11 — 2026-11-26

- **SSR-first is on by default.** Every web and web-server build shows each page's server-rendered document, laid out in the app's own look, from the first paint, and Flutter takes over in place: the page can be read, searched, selected, tabbed through and typed into from the first round trip instead of after the splash. `dartvel.web.ssrFirst: false` (or `ssrFirst: {enabled: false}`) turns it off and keeps the splash until the app's first frame; `ssrFirst: {widths: [...]}` still picks the widths. A new project's pubspec says, commented out, how to turn it off. The build now also records the layout capture for every route, which adds to the capture time.
- One consent covers every host of a site. A browser keeps consent per origin, so a visitor who accepted on `example.com` was asked again on `tools.example.com` and on each `<tool>.tools.example.com`, and their first answer was lost there (sigmadev.digital: the banner came back on every tool host). `dartvel.analytics.consent.domain: example.com` now also carries the latest choice in a first-party `dv_consent` cookie for that domain (`Secure` over https, `SameSite=Lax`, a year); each host adopts it into its own consent records as it loads, so the record stays where the data it allows is collected. The newest choice wins (a withdrawal on one host reaches the others), a choice under another policy version is not consent, an unreadable cookie is ignored, an undeclared category in it is dropped, and a host that answered before the setting existed shares its answer on the next visit. A public suffix or a name that is not a domain is refused when the app is generated. Without `domain` nothing changes.
- With SSR-first, links a narrow screen folds into a menu are real links on every page. dartvel.dev's docs side menu and its header GitHub and pub.dev links went out as pictures of text on every docs page but the first few: no `<a>` behind them, not found by Ctrl+F, not reached by Tab. The build reads each route's document in a tab that moved there from the route before it, and the layout capture of that route left the tab at a fixed 800 x 600 instead of the size it found it at, so every later route was read at 800 px, where the docs shell shows a menu button and no menu, while the menu painted at 1366 and 1920 was laid out as decoration. Every route is now read at one named size (`dvSemanticsReadViewport`, 1280 x 1024) and the layout capture puts the tab back where it found it. The 13 feature pages that had lost their GitHub and pub.dev links get them back too.
- With SSR-first, a page's links and buttons take their clicks before the app loads at every width. On sigmadev.digital at 1366 px every click on the header links and the hero's buttons landed on the page shell's "To the bottom" button, whose box on the semantics host is the whole screen: it paints no words of its own, but everything painted lies inside its box, so it was placed above the page. A control that paints no words of its own and covers half the screen or more is no longer placed; it stays a Tab stop that shows itself when focused.
- With SSR-first, a menu link laid out below the fold of a panel that scrolls on its own no longer takes another link's words. On dartvel.dev's docs pages at 1024 and 1366 px "Privacy and erasure" (low in the side menu, nothing painted) took the footer's "Privacy", which was then drawn as a picture of text under an empty link. Text of a control with nothing painted in its box at a width is matched last at that width.
- With SSR-first, code samples drawn with SelectableText are the document's own text where they are drawn: selectable, and found by Ctrl+F there. They were drawn as pictures of text (CSS content), the document's copy hidden, on every dartvel.dev docs page.
- With SSR-first, a style one width sets and the next does not is undone at the next width. A clip at 1024 px (dartvel.dev's docs menu item at its panel's bottom edge) stayed in force at every wider width and cut the item in half.
- A painter can say the outline it fills: `DVDescribedShape.describeShape` returns a `DVShape` (SVG path data in the box's pixels, even-odd or non-zero) beside `DVDescribedPainter`'s gradients, and the SSR-first document clips the box to it (`clip-path: path(...)`). A logo drawn as a path (dartvel.dev's mark) is there from the first paint instead of appearing at the handover.
- With SSR-first, icons are never drawn as missing-glyph boxes in the first paint. An icon is a private-use character in an icon font (MaterialIcons), and with `font-display: swap` the browser drew the fallback's box until the font arrived (dartvel.dev's menu and scroll icons on a phone). A family only ever painted with icons now loads with `font-display: block`; text keeps `swap`.

## 3.47.10 — 2026-11-25

- Meta Pixel turns on from the server's secrets alone. With `pixelId` left empty the backend read `META_PIXEL_ID`, but a browser has no environment, so the client never saw an id and the pixel never loaded. The client now asks its backend which pixel to load (a new internal `settings` operation that answers the server's id and nothing else), once per page load and only after consent; setting `META_PIXEL_ID` and `META_CONVERSIONS_API_TOKEN` turns the pixel on with no rebuild.
- Meta Pixel counts each route change once. Meta's `fbevents.js` sends a `PageView` of its own, with no event id, on every `history.pushState`, which in a Dartvel app is every route change, while the module sends that view itself with the event id its Conversions API twin carries: with the pixel on, every route change after the first page counted twice and could not be de-duplicated. `fbevents.js` also drops every `PageView` after the first of a page load, so the module's own browser views of later routes never left the page. The module now sets `fbq.disablePushState` and `fbq.allowDuplicatePageViews` before `init`; each `PageView`, `ViewContent`, `Lead`, `InitiateCheckout` and `Purchase` goes out once from the browser and once to the Conversions API with the same event id.
- Google Analytics counts each page once. On sigmadev.digital (3.47.9) the landing page went out twice, once from Google's tag and once from the module: a Google tag with *Ignore duplicate instances of on-page configuration* on (the default for new tags) sends its own page view for the page it loads on and ignores `send_page_view: false`. The module now leaves that page to the tag (which loads with its page view on, also when consent or an event loads it later) and reports only route changes. Each route change also carried the previous page's address, read from the address bar before the router had updated it; `page_location` is now the page's own address.
- With SSR-first, text fields can be typed in before the app takes over. Since 3.47.8 no field of the server-rendered page was placed: the box the app paints for it was drawn, but the document's own input stayed in the reading column underneath, so a tap on the box hit the painting and typing went nowhere until Flutter had loaded (sigmadev.digital's keyword density checker on a phone: 8-15 s and more). Every field is now the document's own `<input>`/`<textarea>` over its box, above everything painted, labelled by its `<label>`: a tap or click focuses it and the phone keyboard opens. An empty field has the app's font, colour and inner padding (top and bottom too for a multi-line field), the hint the app paints in it is its placeholder (gone as the visitor types), and a multi-line field holds the text the app starts it with.
- What a visitor typed before the app loaded is in the app's field after it, with the caret or selection and the focus, and typing never waits: just before the app says it has drawn, each document field's text goes into the app's field of the same name (its semantics label; by order when no name matches and both pages have the same fields), as typing (formatters and `onChanged` run), focus moves to the field the visitor was in, and each keystroke that still lands in the document's field follows until the app's field has the keyboard. A field the visitor never touched keeps the app's value; a selection inside a field no longer holds the handover.
- With SSR-first, a button pressed before the app loads is not dead: it shows it is busy, and once the app has taken over the press is made on the app's button of the same name. Buttons in the server-rendered page are Tab stops and take Enter and Space.
- Nothing pressed on an SSR-first page is dropped during the handover. The document kept fading for 200 ms with `pointer-events: none`, so a press then landed on nothing. It now keeps taking presses while it fades (it lies exactly over the app): a link navigates, a button queues, and any other press is made again on the app's element at that point once it has the page.
- A backend function parameter of a class of your own is decoded on the server. The client sent it with `toJson` but the route handed the function the raw map, so it failed at its first use. The route now calls the class's `fromJson` (also for `List<YourClass>` and `YourClass?`); a missing or malformed one answers 400. A `Map<String, Object?>` parameter was cut at the comma inside the type and produced a bogus parameter named `MapString`; parameter lists now split only at top-level commas.
- `.input(kind: ...)` opens the right keyboard. `DVInputKind` (text, email, phone, number, decimal, url, password, newPassword, name, streetAddress, oneTimeCode) sets the keyboard, the autofill hints and, on the web, the input's type, `inputmode` and `autocomplete`, in the server-rendered page too. password and newPassword also hide the text. A field with no kind is unchanged.
- `DV.Platform.media.pickImage()` and `pickFiles(types:, multiple:)` pick an existing photo or file as a `DVFile`, which `readCapture` reads on every target (a path on a device, the picked bytes in a browser). `canPick` says whether there is a picker; a target without one throws `DVPickUnsupported`.
- A page with `resizeToAvoidBottomInset: false` no longer moves when the on-screen keyboard comes up: it keeps the room above the navigation bar, and reads `MediaQuery.viewInsetsOf(context).bottom` as how far the keyboard reaches up the page (on Android the bar's padding reads 0 while the keyboard covers it, so the page grew under the bar and a dock on its bottom edge dropped by the bar's height; found on the Dev Launcher's drawer search). On Cupertino the setting now takes effect (the page always resized before).

## 3.47.9 — 2026-11-25

- With SSR-first there is no white or blank frame before the page. The browser painted its own white canvas, then a half-laid-out page, before the server-rendered document: `html` is now painted in the splash colours (light and dark), the SSR-first head holds the first paint until the whole first screen is in (`<link rel="expect" blocking="render">` naming a `#dv-first-screen` marker written after the document, with the page's own URL because of `<base href="/">`), and only bundled fallback fonts are named (system fallbacks only cost font lookups before the first layout; Flutter web never draws with them). On sigmadev.digital (Fast 3G, 4x CPU) the first paint is now the whole first screen instead of a blank frame at 0.4-0.5 s.
- With SSR-first, what is pinned over the page covers its links. Every link and field was stacked above everything painted, so the hero buttons' labels showed through a consent banner pinned over them until the app took over. A pinned piece painted after the first control, and every pinned control, now sits above all controls in its own order; a pinned page background stays behind.
- Every page of a wildcard host is in a sitemap search engines take. With `dartvel.hosts`, each host's sitemap listed only its own origin, so the host above a wildcard family (`tools.example.com` over `*.tools.example.com`) listed just its own front page and each family member listed only itself: nothing pointed a crawler at the members, and sigmadev.digital's 178 tool hosts were in no sitemap anyone could find. The declared host whose mount contains a wildcard host's mount (the primary when none does) now lists every page of every label, each member keeps its own sitemap, and its robots.txt names both (sitemaps.org cross-submission). Literal hosts are unchanged.
- A sentence with several links reads every link in its place. `DVWidgetSpan` is a `WidgetSpan` whose widget is read, found with Ctrl+F and server-rendered where it sits in the sentence, as a node of its own (a link keeps its address and its tap). With plain `WidgetSpan`s, one link merges into its sentence, but two links never share a semantics node and Flutter puts a placeholder that is a node after all of its paragraph's text: sigmadev.digital/about read "Questions, or a project in mind? . Our , and explain how we handle your data", with the four links after it. Use `DVWidgetSpan` for links inside a run of text.
- A sentence with links reads as one sentence in the server-rendered page. A paragraph whose links are placed with `DVWidgetSpan` went out as an element per piece, a `<p>` for each run of text and an `<a>` for each link, so sigmadev.digital/about read "Get a free quote . Our privacy policy , terms and refund policy explain...": a selection came out a line per piece, Ctrl+F found no "free quote." and a screen reader paused at every piece. The document now writes the sentence as one `<p>` with its links in place, with a space between pieces except before closing punctuation (`. , ; : ! ? ) ] }` and the like) and after opening punctuation. Words are never joined.
- With SSR-first, a sentence with links looks like the app before the app takes over. The laid-out document placed each piece of such a sentence on its own: the words were drawn by the decoration layer with gaps where the links go, the document's own words were hidden, and each link sat at its own box on top, so sigmadev.digital/about showed "Our , and explain how we handle your data" with "privacy policy", "terms" and "refund policy" floating over the line, and find and a selection could not run across a link. The sentence's `<p>` is now one block at the paragraph's box, in its style and line height, with its links inline in their own colour and underline. The paint snapshot also counts a paragraph's real lines: a link in the line no longer counts as a line of its own (the about page's two 32 px lines were read as three of 21.33 px).
- `.onLongPress()` on a box with no `.onTap()` runs. Only a box with a tap carried its long press, so one with just a long press (and a double tap or a tooltip) never ran it, and its tooltip took the press instead. The tooltip still shows on hover and focus.
- An input draws its value in the text style its modifier gives. `DVText(value).modifier(DVModifier().color(...).fontSize(16).fontFamily(...).input(...))` styled every other `DVText` and was ignored by the field, which used the Material theme's body style: a light panel under a dark app theme typed white on white, and the font and size an app chose for a search box never showed. What the modifier leaves unset still comes from the theme. Apps whose inputs set a colour, size, weight, spacing or font now show it.
- A functional widget whose named parameter has a default ending in a brace, such as `Map<String, int> badges = const <String, int>{}`, followed by more parameters, generates a widget that compiles. The brace was taken for the end of the named parameters and cut off.
- Storage adapters a test sets with `DVDeviceStorage.useAdapters` stay in force when the app starts. The generated start calls `DVDeviceStorage.declare`, which dropped them, so a widget test that pumped the whole app wrote to the real device directory (on Linux `~/.local/share/<app>`) and the next run started from what the last one left there. They now last until `DVDeviceStorage.reset()`.
- Launchers get what every standard Android launcher has. `DV.Platform.apps.shortcuts(package)` lists another app's own shortcuts ("New chat", "Scan") through LauncherApps and `openShortcut` starts one; `packageChanges` reports each install, uninstall and update as Android broadcasts it, so a drawer follows at once; `expandNotifications()` pulls the notification shade down; `lockScreen()` locks the screen through the opt-in Recents service; `pickWallpaper()` opens the wallpaper picker; `openSystemSettings(DVSystemSettingsPage.wifi)` opens a page of the phone's Settings, and each page carries the words a search finds it by. `dartvel.android.notificationBadges: true` adds a notification listener the person allows once; `notificationCounts` then gives how many notifications each app shows, for badges (ongoing ones, group summaries and channels with badges off are not counted, and only counts leave the service). The launcher MainActivity a 3.47.8 build wrote is brought up to date by the next build. New bindings `apps.pickWallpaper` and `apps.openSystemSettings`.
- `onSwipeDown` and `onSwipeUp` work over a box whose content scrolls. A scrolling list takes every vertical drag (on a phone a primary list scrolls even when everything fits), so a swipe down on a home screen built as one scrollable column never arrived. A pull past the list's top is now the swipe down, and past its end the swipe up: once per drag, and only when the drag started at that edge, so scrolling back to the top is still a scroll.

- Screen readers and the browser's find reach the whole of a long page on the web. A row a lazy list had not built had no semantics node and no text, so a screen reader reading line by line (a virtual cursor) stopped at the last row built and never read the footer of a layout that is one scrollable `DVBox.list`, and Ctrl+F after a navigation inside the app missed the same rows. With `dartvel.web.lazyBackfill: true` in pubspec.yaml, once the page is idle the rows still waiting are built a few at a time (a scrollable list grows its cache until it covers the list); the first frame is as lazy as before, and nothing changes off the web. **Off by default:** on long lists the idle building kept the main thread busy and the heap high (sigmadev.digital's 177-tool catalogue at 4x CPU: JS heap peak 50-58 MB instead of 15-21 MB, the first 15 s at 4-7 fps instead of about 45), so without the setting a screen reader's virtual cursor and Ctrl+F after an in-app navigation reach what they reached in 3.47.8. Tab and Shift+Tab reach every row either way.
- A `DVNavLink` sitting directly among a page's paragraphs is announced by its own words. Its semantics merged into the page body's node, so a screen reader read the whole page as the link's name and, on the web, its `<a>` covered the page (a drag that started on the page dragged the link). A link is now a semantics node of its own. A link inside a sentence (a `WidgetSpan` of a `Text.rich`) stays where it is in the sentence: it is read, and server-rendered, as part of it.
- A triple-click selects the paragraph, and a double-click the word, at the pace the system allows. Flutter gives up on a run of clicks after 300 ms between them, the browser counts with the system's double-click time (500 ms on Windows by default), so clicks 300-500 ms apart selected nothing and Ctrl+C copied nothing. On the web the page now follows the browser's count.

## 3.47.8 — 2026-11-24

- Keyboard and selection after the app takes over a web page: Tab now reaches controls a lazy list has not built yet (a footer under a long scrollable page, rows past `DVNearScreen` placeholders), Shift+Tab too; before, Tab went back to the top. And the browser sees Flutter's selection: after a drag, double- or triple-click, `window.getSelection()` and the browser's own Copy have the selected text (`DVSelectionMirror`, a clipped `aria-hidden` element that follows Flutter's selection).
- SSR-first closes its last visible gaps. New primitives that paint in Flutter and are read back by the build: `DVRadialGradient` (elliptical radial gradient sized to the box), `DVGradientPainter` / `DVDescribedPainter` (gradients over a box from a `CustomPaint`) and `DVGradientSpan` in a `DVGradientText` (gradient-filled text along its line pieces); the document draws them in CSS, the text as its own selectable text with `background-clip: text`. Text fields get their border and fill before the app starts (worked out from the `InputDecoration` and theme). Each width is also read at a taller screen, so sections sized to the screen fit any screen height (`dvh`). A closed menu's link no longer takes words painted elsewhere and becomes an invisible Tab stop; a control the layout never places shows itself when focused. Linear gradients keep their angle and stops on any box shape, radial ones their radius. On sigmadev.digital the home page's handover pixel difference fell from 8-12 % to 3-5 %, pricing from 3-6 % to 1-4 %.
- **Security:** an application with no accounts can turn its auth API off. `dartvel.auth.pages: false` removed only the account pages: whenever the server had a database, every `/api/auth/*` endpoint was still served over the provider installed for Studio, so anyone could `POST /api/auth/sign-up` and get an account and a session on an app that has no accounts. `dartvel.auth: false` now means no accounts: no account page, every `/api/auth/*` route answers 404, and the client no longer asks for a session at start. `dartvel.auth.signUp: false` closes sign-up alone (page and endpoint) for apps whose accounts are made another way. `pages: false` is unchanged, since apps with their own sign-in pages call those endpoints; an app that uses it to mean "no accounts" should switch to `auth: false`. Studio is unaffected (it signs in on its own mount). `dartvel.telegram` with `auth: false` is refused.
- `.tooltip()` on a `DVText` nobody presses is shown: a text field (`.input(...)`) and a status word now draw the tooltip on hover and keyboard focus. It was dropped (the box half is built with the interaction cleared), so a field named with a tooltip showed nothing and apps wrapped it in a Flutter `Tooltip` by hand. A long press in a field still selects text.
- External links work on Android: `DVNavLink.external` and `DVLinkOpener.open` hand the address to the phone (ACTION_VIEW: the browser, the dialer for `tel:`, the mail app for `mailto:`). Off the web they did nothing at all. Only http, https, mailto, tel, sms, smsto, geo and market addresses are opened; `intent:`, `file:` and `content:` are refused. New binding `links.open`.
- dartvel_shelf does a little less per request: a handler's answer is sent from a listener on its future instead of an async function, and `Response.json` (dartvel_core) encodes straight to UTF-8 with the same bytes. Plaintext 24.0k to 23.1k instructions a request, JSON 30.7k to 28.1k. Relic 2 is still ahead on JSON, headers, four isolates and WebSocket; packages/dartvel_shelf/doc/shelf-parity.md says where the rest is (system calls: Relic uses io_uring; and a single-threaded WebSocket path).
- `dartvel build` and `dartvel doctor` check syntax up to several times faster: the Rust helper parses files on one thread per processor (at most 8) and answers in order, with the same answers (695 files: 477 to 122 ms; the Dart analyzer takes 629 ms). See rust/README.md, Speed.
- SSR-first in the app's own look: with `dartvel.web.ssrFirst` on, each page's server-rendered document is laid out the way the app's first frame draws the page, so the handover changes nothing a visitor can see. The build's capture records what the app painted (`dvPaintSnapshot`, through the capture hook) at each width of `ssrFirst.widths` (default 360, 390, 768, 1024, 1366, 1920), light and dark; the document keeps its elements, text and order, and its text, links and fields are placed at those boxes in the app's own fonts and colours, over an `aria-hidden` layer that draws its surfaces, borders, shadows and images. Boxes move linearly between captured widths. Selection, find, Tab and screen readers work on it as before; print, scripting off and older browsers keep the reading column. On sigmadev.digital the pixel difference between the document and the first frame fell from 10-69 % to 3-12 %, and the median text offset from 34-262 px to 0-1 px. `ssrFirst: {widths: [...]}` sets the widths.

## 3.47.7 — 2026-11-20

- `DVNavLink` and `DVNavLink.external` take `target:`: `DVLinkTarget.auto` (as before: a route or a host of `dartvel.hosts` in this tab), `DVLinkTarget.sameTab` or `DVLinkTarget.newTab`, for a plain click, a tap, Enter and a screen reader alike (the web interceptor reads it from the links on screen). A middle or modified click still opens beside. A site that spans subdomains no longer needs its own link opener to keep them in one tab.
- With scripting off, the page around the server-rendered document takes its colours edge to edge, light and dark, with no browser margin. Only the 44rem reading column was painted, so a dark page showed as a strip on the browser's white page.

## 3.47.6 — 2026-11-20

- The web splash logo is drawn with the first paint. A small logo (up to 16 KB, `dvSplashInlineLimit`) is written into the page itself; as a preloaded file the browser fetched it at low priority behind the megabytes of the app, so on a slow line the splash showed only its loading text.
- The prerender waits for work a page has not finished. `DVCaptureHold.begin()` / `release()` in dartvel_flutter hold the build's capture (semantics and screenshots); the consent banner holds it until the stored consent has loaded, so a page's prerendered text no longer sometimes includes the banner and sometimes not.
- The consent banner's three buttons share its width in one row with centred labels, and stack full width on a screen too narrow for three.
- Every page keeps its content inside the safe area, content sized from the screen too. Inside a page `MediaQuery.sizeOf` is now the page's safe box instead of the whole window, so a full-height layout or a letter index no longer runs under the navigation bar or a notch, and the loading bar sits below the status bar. On the web the browser's safe-area insets now reach `MediaQuery` padding (Flutter's web engine reports none), so sheets and dialogs keep clear of a notch and the home indicator. A `SafeArea` an app added inside a page is no longer needed and adds nothing. `@DVPage(safeArea: false)` still opts a page out.
- Every page scrolls with no app code. The page shell scrolls a page that is taller than the screen (wheel, touch, keyboard, scrollbar, one scroll container for screen readers) and steps aside when the page scrolls itself or fills the screen, so there is never a scroll inside a scroll. Back and forward return a page to where the reader left it, and taking over from the server-rendered document keeps its scroll position. `@DVPage(scroll: false)` turns it off for one page; `DartvelLayout.header` and `DartvelLayout.footer` give a fixed header over a scrolling page and footer.
- A redirect whose target has its own query keeps the request's query too: the target's parameters are defaults and the request's win. A tagged short link such as `/w/store: /product/store?utm_source=whatsapp` used to drop an ad's `utm_*` and `fbclid`.
- dartvel_shelf answers requests with far less work. The isolate drives its own connections instead of handing each request between threads, plain HTTP/1.1 GETs are read and answered by a small HTTP/1 layer of its own in Rust (no unsafe code; everything else still goes to hyper), requests arrive in batches, a request with no body skips the body machinery, and a body already in memory goes out in one copy. On the shared benchmark machine a plaintext request costs about a fifth of the CPU it did and the server serves 3 to 5 times as many. A later round cut about a third more of the work per request, and one isolate now serves more plaintext requests per second than Relic 2. WebSocket bursts go out in a few writes instead of one per frame. Relic 2 is still ahead on JSON, headers, several isolates and WebSocket; the numbers are in packages/dartvel_shelf/doc/shelf-parity.md. A server stopped while a handler was still running no longer frees the buffer that handler writes into.
- Google Analytics and Meta Pixel load after the visitor accepts. The generated client starts the mounted modules before `DV.Analytics`; each module asked at start whether analytics was configured, heard no, and listened to nothing, so Accept all was recorded and no script ever loaded, on that page or after a reload. `DVAnalyticsRuntime.whenStarted(listener)` calls a listener when the runtime starts (or at once if it has), and both modules hear consent through it whichever starts first.
- The consent banner is on screen. It was wrapped around each page under the page's layouts and the page shell's scroll view, so on a page longer than the screen (every real site: header, page, footer) its stack was sized to the content and it was drawn at the end of the page, out of sight; nobody answered it, every default-denied category stayed denied and no analytics module loaded. On a short desktop page it was drawn with its buttons below the screen's edge. The page shell now draws it over the page, outside the scroll view and the layouts, at the bottom of the screen at every width; generated routes no longer wrap the page in it. Not on Studio's canvas or Studio's own screens.
- SSR-first, opt-in: `dartvel.web.ssrFirst: true` shows each page's server-rendered document (the same block crawlers, find and print read, from the one render path the static build and the web server share) as the page from the first paint, instead of the splash: in the app's colours, light and dark, with working links, selection, find, Tab and screen readers while the app downloads, and the loading bar on top. At the first frame the app takes over in place: the document fades out (after a selection in it ends) and goes back to where it always is. A page with no document keeps the splash. Off by default; with it off every page is byte for byte what it was. Measured on sigmadev.digital: see docs/web-performance.md.
- An application that mounts `dartvel_google_analytics` or `dartvel_meta_pixel` builds. The build's declaration check refused both: every secret and host they use was "named at runtime" (DV-MODULE-001), and it asked for a pin on a package released with the framework. The check now reads a `const String` the module declares once with a literal value (bare or as `Class.name`, and `a ? b : c` of two of them) as readable as the literal itself, and still refuses a name declared again anywhere in the module. The two modules declare `capabilities:` (GA4: `GA4_MEASUREMENT_ID`, `GA4_API_SECRET`, `www.google-analytics.com`, `region1.google-analytics.com`; Pixel: `META_PIXEL_ID`, `META_CONVERSIONS_API_TOKEN`, `graph.facebook.com`), and `dartvel add` writes them as the mount's `grant:`. The `apiSecretName` and `accessTokenSecret` settings are gone: the secrets are read by their fixed names, which a grant can name. A first-party module resolved from the same checkout or pub.dev release as the application's `dartvel_core`, at the same version, needs no pin; one from anywhere else still does. dartvel_woocommerce still fails the check: it calls the store address the application configures, which no module can declare.
- Ad conversions, one call each. `DV.Analytics.track(DVViewItem(...))`, `DVAddToCart`, `DVBeginCheckout`, `DVPurchase` (with a transaction id), `DVSignUp`, `DVLogin` and `DVGenerateLead`, with `DVAnalyticsItem` for products, carry Google Analytics' recommended names and parameters and reach every mounted analytics module as they are tracked, not at the next batch flush: `dartvel_google_analytics` sends the recommended event through gtag, `dartvel_meta_pixel` the Meta standard event (`ViewContent`, `AddToCart`, `InitiateCheckout`, `Purchase`, `CompleteRegistration`, `Lead`) in the browser and through the Conversions API with one event id. A value without an ISO 4217 currency is refused when the event is made, since Google Analytics would keep the event and drop the revenue.
- Attribution: `DV.Analytics.attribution` is where the visitor came from, `{firstTouch, lastTouch}`, as plain data to send with a contact form or an order. The landing address is read as the app starts, before a route change takes the campaign out of it: `utm_source`, `utm_medium`, `utm_campaign`, `utm_content`, `utm_term`, `utm_id`, `fbclid` (and its `_fbc` form), `gclid`, another site's referrer and the landing path. First touch stands for 90 days; last touch is replaced by any later campaign or external visit. Kept in localStorage, sent nowhere by the framework. The landing page view carries the campaign to Google Analytics (`campaign_*`) and Meta (`utm_*`), and the Meta module writes the kept click id to the `_fbc` cookie when the pixel loads, so a visitor who accepts the banner on their second page is still attributed to the ad.
- Google Analytics: `page_view` carries `page_path`, and with a consent policy the tag starts under Consent Mode v2 defaults (all four storages denied, then `analytics_storage` granted by the visitor's choice).
- The consent banner asks once. In a browser the consent records and install id are kept in IndexedDB; they were in memory, so the banner came back on every page load. A partial choice (withdrawing one category in Settings) now keeps the other answers after a restart on every platform: only the latest record was read back.
- The consent banner is a compact bottom sheet in the app theme with Accept all, Reject all and Settings drawn alike, and a Close control that records nothing. Its words come from `dartvel.analytics.consent.banner` (`title`, `body`, `privacyUrl`, `privacyLabel`, `acceptLabel`, `rejectLabel`, `settingsLabel`).
- OpenTelemetry: traces, metrics and logs go to any OTLP collector (an OpenTelemetry Collector, Jaeger, Grafana Tempo, Honeycomb, Datadog's Agent) with no code. Write `dartvel.openTelemetry` in pubspec.yaml, or set `OTEL_EXPORTER_OTLP_ENDPOINT` on the deployment, and every generated web, worker and cron process exports from its first request and flushes when told to stop. The standard `OTEL_*` variables are read and win over the pubspec (endpoints, headers, protocol, timeout, service name, resource attributes, sampler, per-signal `none`, batch queue, metric interval, `OTEL_SDK_DISABLED`). OTLP/HTTP in protobuf (the default) or JSON, encoded by Dartvel itself so it runs on every target, the web included; batched on bounded queues that never block a request, retried with backoff on 429/502/503/504 or no answer, and dropped with a count (`dartvel_otel_dropped_total`) when the collector stays away. Spans follow the semantic conventions: one server span per request named by its route template, a client span per SQL statement (literals replaced by `?`, bound values never sent) and per `DV.Http` call, producer and consumer spans for jobs, a span per scheduled run, a render span per server-rendered page, and Studio requests named by screen or action. Metrics: `http.server.request.duration`, `http.server.active_requests`, `db.client.operation.duration`, `process.memory.usage`, `process.uptime`, and every series `/metrics` serves. Every `DV.log` record goes out as an OTLP log record with its trace and span ids. Sensitive fields and credentials are redacted from span attributes as they are from log lines. In code: `DV.ObservabilityAndLogging.useOpenTelemetry(DVOpenTelemetryConfig(...))`, on the server and in an app; `DartvelConfig.openTelemetry` is the same section as a Dart class. Off by default, a request pays a few field reads for it. Spans recorded by the tracing middleware and outbound calls now use the semantic-convention attribute names (`http.request.method`, `url.path`, `http.response.status_code` as an int) instead of `http.method`, `http.path` and `http.status`.

## 3.47.5 — 2026-11-17

- Your own HTML on every web page: `dartvel.platforms.web.document` takes `head`, `bodyStart` and `bodyEnd` lists of inline `html:` or `file: html/...` entries (a Dart config class sets `DartvelConfig.platforms`, with a generated `DVWebFile` per HTML file under html/). The build writes them into the shell every page is made from, copied as written; refuses HTML that would break the page before compiling; and adds their hosts, and their inline scripts' hashes where the policy cannot work them out per page, to `dartvel.security.pageCsp`. Studio has a Platforms screen (`/__studio/platforms/web`) that edits the same setting: into pubspec.yaml on `dartvel dev`, through the GitHub screen on a deployed app, owner only by default (`Studio.editPlatforms`).
- Platform settings group under `dartvel.platforms.<platform>`. `dartvel.web`, `dartvel.android` and the other top-level platform keys keep working as the same objects; where both homes set a key, `platforms` wins. The project graph is version 3 (it carries them for Studio).
- Studio on `dartvel dev --release` opens for the browser holding the development grant. The Studio app asks `<mount>/api/access` before any screen, and only the sign-in path answered it, which a development grant skips, so every Studio page went to the sign-in.
- `dartvel.billing` in pubspec.yaml now configures `DV.Billing` on the server. The generator carries the block into the generated server (every role), and `DV.Billing` builds the declared provider the first time something asks for it, reading its keys through DVSecrets then: a server whose keys are not set still starts, `DV.Billing.isSetUp` is false and checkout says which variable is missing. A block the reader refuses (DV-BILLING-001) fails the build. `DV.Billing` is now in dartvel_core, so backend functions reach it through `package:dartvel_core/dv.dart`, the same object a page reaches. New on it: `providerName`, `isSetUp`, `confirmsOnReturn`, `providerNamed(name)` (a provider built from the same block with its own default keys, for that provider's webhook route), `successUrl`/`cancelUrl`, `checkoutOrder`/`orderStatus` for one-time orders, and `handleWebhook(..., provider:)`. `DVBillingProviderName.confirmsOnReturn` (false for Bachs, which fulfils on its signed webhook only) and `DVBillingProviderName.of(provider)`. Two variables change the block without a rebuild: `DARTVEL_BILLING_PROVIDER` names another official provider (its keys are read from that provider's default variables), and `DARTVEL_BILLING_SITE_URL` moves the declared return addresses to another origin, for a staging copy or a test on a spare port. A provider built from the block sends through DV.Http, over HTTPS, to its own API hosts only.
- Faster first visits on slow phone networks. A page asks for its route's WebAssembly modules (from dart2wasm's deferred map, only in a browser that runs the wasm app, as the module loader fetches them) the moment main.dart.wasm and the renderer have downloaded; they used to be asked for only once the app had run, in waves of round trips. Links preload other pages only once the first frame is on screen: behind the held first frame they fetched other pages' documents, images and modules while the splash was up. The service worker registers after the first frame and no longer 30 s after load, which on Slow 3G started its install while the app was still downloading. The loading bar counts a font only after the renderer has arrived. Measured on sigmadev.digital: see docs/web-performance.md.
- Text that changes by request is no longer frozen at build time. Mark it with `DVModifier().pageSlot('name')` and answer `DVPageData.slots({'name': ...})` from `lib/backend/page_data/index.dart`: the web-server binary serves the captured page with that text written per request and everything else as built. EatingToday's sign-in page kept the menu and date of the day its build ran for as long as that build was live.
- dartvel_shelf: the server library for macOS (arm64 and x64) and windows-arm64 now has the 3.47.4 fix (a plain server started after an HTTPS one in the same process spoke TLS) and the rustls 0.23.45 update from October (#98), which they had also missed. 3.47.4 rebuilt only linux-x64, linux-arm64 and windows-x64. All six copies are now built from one checkout on one Linux machine (macOS with cargo-zigbuild, Windows with cargo-xwin), each carries the source revision it was built from (`aw_source_revision`), and a test fails when any copy in `lib/native/` was built from a different source than `rust/`.
- Two builds of the same site write the same pages. The build reads each route's semantics tree with motion reduced, so sections that rise into view (`DVModifier.revealOnScroll`) are read in place, and it waits for the tree itself to hold still, not only its length. Flutter orders a tree by where things are on screen, and a read taken while sections were still rising put a section's heading before the link that ends the section above it (dartvel.dev's /vs/rails, /vs/laravel and /vs/hasura in 3.47.2 and 3.47.4, and not on a second read).
- A page's image preloads are written sorted by address. They were in the order the responses happened to arrive, so the head changed from build to build with nothing on the page changed.
- A page the web-server binary renders is logged and counted with the status it was sent. The router was given each page first, answered 404 (pages are not routes) and recorded that, so the access log and `http_requests_total` said 404 for pages every visitor received. `Router.measure` records a request once around whatever answers it.
- Imports left unused in 3.47.4 are gone, so pub.dev's analysis shows no warnings.

## 3.47.4 — 2026-11-16

- `DV.run()` takes nothing: `void main() => DV.run();` is the whole of an app's main.dart, in the `dartvel create` scaffold, the examples, the site and every page that teaches it. The process's arguments (a file opened with the app, a dartvel:// link, a command) still reach DV.run: the generator writes `lib/dartvel_client/main.g.dart`, which keeps them and calls your main, and `dartvel build` and `dartvel dev` compile it. An app still written as `main(List<String> args) => DV.run(args)` keeps working.
- Ctrl+C (Cmd+C) with nothing selected on a page leaves the clipboard alone. It wrote an empty string over whatever the reader had copied (seen on dartvel.dev). With text selected it copies as before.
- One render path for data-backed pages: a data model's page or a Studio-published page rendered by the web-server binary now goes through the same function as every other route, so it keeps its hreflang links, robots meta and schema type, is minified, and carries one JSON-LD block (its own). Before, the server dropped the alternates and robots and wrote the JSON-LD elsewhere.
- One way to ask whether a request is signed in: `DVSessionAuthentication.ofRequest(request)`, used by Studio's API, the data-model API, the admin dashboard, the generated backend and `dartvel dev --release`, which each built the call by hand.
- The `securityHeaders` middleware starts from the framework's default headers and adds only `X-Frame-Options: DENY` and `X-XSS-Protection: 0`. It no longer sends HSTS with `includeSubDomains`, which the default refuses on purpose.
- `dartvel prerender` runs the build's own capture (`dartvel build web`) and writes nothing itself. It was a second pipeline with an older page walker that wrote over the build's captures, captured guarded routes, and wrote a sitemap.xml and robots.txt naming `http://localhost:8080` unless told otherwise. Its old flags are accepted and ignored with a note.
- A page's JSON-LD writes every `<` as `\u003c`, so text people type into page data can never end the script block early.
- A guarded page asked for while signed out is sent to sign-in by one rule (`dvHostedSignInLocation`), shared by the deployed server and the preview, which each had their own copy.
- `dartvel build android|ios|macos --brownfield` copies the project's top-level files into the staged module and links only folders, so Flutter tidying a file such as `analysis_options.yaml` can no longer change the project itself.
- The web splash and Studio's splash use the same picture file names.
- A server started after an HTTPS one in the same process speaks plain HTTP. The native server library kept the first TLS setup for the whole process, so every later server answered plain visitors with a TLS handshake. The library is rebuilt for Linux (x64 and arm64) and Windows x64; the macOS and Windows arm64 copies need their own machines and still behave the old way.
- On Linux the app key goes to the Secret Service only when one really answers. A server with a session bus but no keyring was picked, and the first read of the key failed; the key file under the home is used instead.
- `dartvel build --cloud` for a project inside a folder that a parent git repository ignores (a home directory kept in git, for example) sends the project, not the parent repository's files.

## 3.47.3 — 2026-11-16

- One download per boot file. The splash preloaded `main.dart.mjs` and `main.dart.wasm` by their plain names while `flutter_bootstrap.js` asked for them at `?v=<build>`, so every Blink visitor downloaded the app twice. The build now gives the inline splash script's boot-file names the same `?v=<build>` as the loader; page text is untouched.
- A `@DVBoot` body keeps its file's imports, the generated client barrel and double-quoted imports included. A boot function that called a generated client function analysed clean and then failed the web build with "Undefined name".
- `dartvel build` shows the compiler's errors when the web app does not compile (`file:line:col: Error: message`, as they happen and again at the end with the source line) under "The app does not compile". A failed wasm build said only "ProcessException ... exit code 254".
- Route prefetch never prefetches the page that is already open (a link to the open page fetched its HTML again seconds after it loaded).
- `DV.Billing` takes one-time orders: `DVOneTimeCheckout` turns an order the application priced (reference, lines in minor units, buyer email, return addresses) into the provider's hosted page, and `orderStatus` asks the provider, with `DVBillingOrderStatus.paidInFull` true only for the exact total and currency. Webhook results name the order. New providers: `DVPaystackBillingProvider` and `DVFlutterwaveBillingProvider` (`dartvel.billing.provider: paystack | flutterwave`); Bachs checks out raw amounts with an idempotency key per order.
- Page guards wait for the start-up session restore. A guarded page opened directly (a reload, a link from an email, the return from a payment page) reached its guard before `DV.Auth` had restored the session and sent a signed-in person to sign in; every generated guard chain now awaits `dvPageAuthSettled()` first.
- dartvel.dev: the 13 failing site tests fixed (copy, Agent Driver status, partial count 81, long docs pages read after scrolling).
- Server state on pages, the first slice of the accepted Server State spec. `@DVFunctionalWidget(initServerState: getDashboard)` on a function page, or `DVClassWidget<T>.initServerState()` on a class page, runs the backend function through its generated client function before the page shows (with the page's `.loading` and `.error` companions); the page reads `context.serverState` and can call `context.refreshServerState()`. It runs again when the route's params or query change, not on a rebuild. The in-process web-server render is next.
- WebMCP from `@DVAITool`. In a browser that implements WebMCP (`document.modelContext`, a W3C Web Machine Learning Community Group draft), a Dartvel web app registers every AI-tool backend function with the browser's agent. The tool calls the generated client function the app itself calls, so the function's policy, CSRF and rate limits decide. Feature-detected: browsers without it and other targets are unaffected.
- The splash and its loading bar on every platform, not only the web. On a device the launch screen stays until Flutter's first frame and cannot move; `DV.run` now draws the same splash (colours and picture, carried in the generated code) with the bar along the top in `dartvel.splash.progressColor`, filled as the `@DVBoot` steps finish, then the app. Screen readers hear the percentage. `splash.progress: false` keeps the old behaviour.
- `dartvel build android|ios|macos --brownfield` builds what an existing native app embeds, through Flutter's own add-to-app: an AAR (a Maven repository) on Android, XCFrameworks on iOS and macOS, in `build/brownfield/<target>` with a `HOST.md` saying how the host adds it. The project is staged as a Flutter module under `build/brownfield/module` and never changed. The host starts `dartvelEmbeddedEntry_<package>` (or `main`), which boots the Dartvel runtime as `DVEntry.embedded`: no single-instance lock and no launch negotiation, because the host owns the process. The web, Linux and Windows are refused with the reason (exit 69) until their slices land. iOS and macOS need a Mac.

## 3.47.2 — 2026-11-15

- First-party modules, published with every release from `modules/`: `dartvel_meta_pixel` (Meta Pixel in the browser and the Conversions API from the backend, one event id so Meta counts each event once), `dartvel_google_analytics` (gtag in the browser, the Measurement Protocol from the backend and devices) and `dartvel_woocommerce` (a typed WooCommerce REST v3 client, checkout through the store's own payment gateways by `payment_url`, a signed webhook with a polling fallback, and a `commerce.purchase` topic the two analytics modules report). `dartvel add meta-pixel | google-analytics | woocommerce` writes the dependency and the mount. All three are tested against faked vendor hosts only; no real browser run, store or vendor call has been made yet (see each README).
- What a module can bring with it, for every module: `dartvel.module.csp` adds the origins its third-party scripts need to the application's `dartvel.security.pageCsp` (origins only, never a keyword); `dartvel.module.start` names a function called with the registered module in the client and the server; `dartvel.modules.<id>.config` settings reach `DV.Modules.<id>.config`; `DV.Modules.publish`/`subscribe` carry topics between modules that do not import each other; `DVModuleRpc.request` is the request a carried operation arrived on; and the page shell reports each page shown to `DVPageViews`.
- `dartvel upgrade --project` moves a project whose constraints already admit the release but whose `pubspec.lock` is behind it (`^3.47.0` locked at 3.47.0, with 3.47.1 out). It said "Nothing was changed"; it now runs `pub upgrade` on the Dartvel packages.

## 3.47.1 — 2026-11-14

- `dartvel build` checks that the project's Dart sources parse before it generates anything. Every Dart file under `lib/` that the project wrote (generated files excepted) is parsed, and a syntax error stops the build with its file, line and column (exit 65) instead of failing minutes later inside the compiler or as generated code that does not compile. `dartvel doctor` lists the same errors. The errors are the Dart analyzer's own, word for word.
- The first Rust port of Dart in a shipped Dartvel build. The CLI binaries (npm, GitHub release, Homebrew) carry a Rust port of the Dart analyzer's scanner, parser and `parseString` (`rust/`, ported from dart-lang/sdk `ceea75dd2b82`) and ask it first which files are clean; a file it flags or declines, or every file if it is missing or misbehaves, is parsed by `package:analyzer`, and only the analyzer's findings are shown, so it makes the check faster and cannot change what it says. It runs as a separate program written to `~/.dartvel/native/` on first use and checked against a SHA-256 compiled into the CLI before every run. `dart pub global activate dartvel_cli` and `dart run` carry none and parse in Dart, with the same result. `DARTVEL_SYNTAX_ENGINE=dart` turns it off.
- Home apps (`dartvel.android.launcher: true`) hear Home and Recents as they happen rather than on the next resume, and `DV.Platform.apps.homeAppSignals` carries everything the system tells a home app. `dartvel.android.recentsService: true` adds an opt-in accessibility service for phones whose Recents button never reaches a third-party home app; the person turns it on in Accessibility settings, and `DV.Platform.apps.isRecentsServiceOn` says whether they have.
- `dartvel add` writes `dartvel_core: ^<this release>` into the module it generates. It wrote `^0.9.0`, which stopped below 0.10.0 and so admitted no Dartvel released since. A module already generated keeps its files and still matches its lock; `dartvel add --refresh <id>` regenerates it with the new constraint, and the lock then pins a new wrapper hash (that changed line is the only difference).
- `dartvel upgrade --project` leaves a module `dartvel add` generated as it is and names `dartvel add --refresh <id>`: its lock pins every generated byte, so editing its pubspec would read as a hand edit (DV-MODULE-016).

## 3.47.0 — 2026-11-14

- The version now follows Flutter's. From this release a Dartvel version is `<Flutter major>.<Flutter minor>.<Dartvel release>`: 3.47.0 is the first release numbered on Flutter 3.47, and the last number counts Dartvel's own releases on it. The release before this one was 0.13.51. Every published package, the CLI, the npm packages and the Homebrew formula carry the same version.
- Moving from 0.13.x: a caret does not cross the line (`^0.13.51` stops below 0.14.0), so `pub upgrade` alone keeps a project on 0.13.51. Install the 3.47.0 CLI (`npm install -g dartvel_dev@latest`, `dartvel update` or `brew upgrade dartvel_dev`) and run `dartvel upgrade --project` in the project.
- One sign-in across an application's hosts. When `dartvel.hosts` declares hosts that share a registrable domain (by the Public Suffix List, never "the last two labels"), the session cookie is `__Secure-dv_session` with `Domain=<that domain>` (still HttpOnly, Secure, SameSite=Lax), so signing in on example.com signs in on tools.example.com and `*.tools.example.com`, and signing out on one signs out on all of them. An app with one host keeps `__Host-dv_session` exactly as before. A redirecting host, or a host on another registrable domain, keeps a host-only cookie of its own. `dartvel.auth.sessionScope: host` keeps a session per host; `dartvel.auth.sessionDomain` names the domain and is refused at build time (and again at start) when it is a public suffix or not a parent of every host. Where `dartvel.hosts` is declared, a state-changing request whose `Origin` is not one of the app's own hosts (or an origin `dartvel.server.cors` names) is refused with 403. People signed in on the old `__Host-` cookie stay signed in: the next response moves the same token to the new cookie, and sign-out, revoking this device and account deletion clear both.
- `DV.Auth.currentUser` is the signed-in person from the start, in a browser after a reload as on a device: the generated runtime calls `DV.Auth.restore()` (one `GET /auth/session`, which now also answers `user`), and a 401 or no network leaves the app signed out quietly. `DV.Auth.user` is the same as a signal (`DV.Auth.user.watch(context)`), with `DV.Auth.restored` and `DV.Auth.restoring`; the generated guards wait for it, so a signed-in person reloading a guarded page is not sent to sign in.
- Links from a mounted host. With `dartvel.hosts`, a mounted host shows only its mount of the route tree, and a page served there linked the rest of the site by paths that host does not have: every navigation and footer link on a subdomain answered 404. The web-server binary and `dartvel dev --release` now serve those links as URLs on the host that owns the route, and in the running app `DV.Navigation.navigate`, `push` and `context.navigateToPage` open such a route on its own host. One rule, `DVHosts.linkFrom`, is used by the server and the client, so a link reads the same before and after Flutter takes over. Not covered: a relative URL typed or already indexed on a mounted host still answers 404, and links in Studio-published pages are not rewritten.
- `dartvel upgrade --project` moves a project's Dartvel packages, and those of its local modules, to the CLI's release and resolves them.

## Unreleased

- **Studio's records list: a page at a time, sorted, searched, filtered, and several deleted at once.** Studio read every record of a model in one reply and searched them in the browser, with no sort, filter or paging and no way to delete more than one record. The Data screen now shows 50 records a page with where they are in the whole (`1–50 of 120`); each column header sorts by it and a screen reader is told which way; the search and a filter by a field's value are answered by the server; a box on each row and one in the header choose records, and Delete asks before deleting them. The list is in the address (`/__studio/data/User?sort=name&order=desc&filter=tier:paid&q=ada&page=2`), so a filtered list is a link and Back undoes a sort. The records API takes `q`, `filter`, `sort`/`order` and `offset`/`limit` (at most 500) and answers `total`; `POST .../records/delete` deletes several, each checked as one delete is. A sensitive field is never searched, sorted or filtered by.

- **Fix: a server whose database is down at start starts again.** Reading module state (since 3.50.9's module switching) stopped it with the database's error. The modules now come up as their declarations say, `DV.Modules.stateProblem` and a warning say why, and the state is read again on the next start; a change someone asks for while the database is down still reports that it was not kept.

- **Fix: a backend with no database starts again.** Since the module state store (#455) the generated server read `dartvel_module_state` from a database that did not exist and stopped with "DV.Database has no configured adapter". With no database, module state is kept in memory for the run, and a warning says it is lost on restart.

- Removed the first-frame picture from the framework. Since 0.13.22 a web build captured each public route in Chrome and the page showed that picture, with an invisible text layer, until the app loaded. It looked finished but did nothing when pressed, so visitors took the site for broken. Now the page shows the splash (logo, pulsing "Loading…" line, loading bar) at every window width until the real app has drawn its first frame, then the app. The build no longer captures pictures (no `dv-first-frame/` files, no picture styles or script in the page, no `firstFrames` in the server manifest), and a web-server binary built earlier renders its pages without the picture. A pubspec that still sets `dartvel.web.firstFrame` (true, false or a map) builds, with one warning that the key is ignored and can be deleted. Removed from the public API: `DVFirstFrame`, `DVFirstFrameText`, `dvFirstFrameHtml` and `DVRoutePage.firstFrames`.
- Web splash: a small pulsing "Loading…" line under the logo, in the splash's colours for light and dark, still under reduced motion (`dartvel.splash.loadingText` sets the words, `false` removes it); Studio's splash shows it too. The head preloads the splash logo before the app, and the loading bar stays above the splash until the app has loaded.
- Web builds are WebAssembly by default: `flutter build web --wasm`, so Chromium browsers with WasmGC run skwasm and every other browser gets the dart2js and CanvasKit app. Pages are code-split (dart2wasm deferred loading), Studio's modules stay out of the public files, and a web-server build sends `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: credentialless` so skwasm draws on a worker thread, unless the build finds something those headers would break (it says what). On a throttled phone viewport, main-thread time while scrolling fell about 3x and the first Flutter frame on 4G came about 4 s sooner. `dartvel.web.wasm: false` and `dartvel.web.crossOriginIsolated` opt out.
- Web fonts download a fraction of what they did. Every `web` and `web-server` build serves static weights from a variable font of the same design when it draws them all, drops families nothing in the app names, subsets text fonts to Latin (Yoruba, Igbo and Hausa letters included), common symbols and the characters the project's own code and content use, writes them as WOFF2 under content-hashed names (sent as immutable), and serves Roboto from the Flutter SDK's copy so the engine no longer fetches it from fonts.gstatic.com. The build prints the saving; sigmadev.digital's fonts went from 1.3 MB to 387 KB on the wire. `dartvel.web.fonts: false` turns it off; `dartvel.web.fonts.characters` keeps more.
- The service worker makes a second visit load from the phone and always applies a release. Pages ask for the app's code at `?v=<build>`: a page of a newer build than the worker's gets the network and the worker replaces itself (fresh HTML paired with the previous build's cached code is what kept a released app running its old build), an open tab of the previous build keeps its own files, and a page of the worker's build is served from the cache with no network. Precaching no longer fails the install when one file 404s, a release copies every file whose content did not change instead of downloading it again, Google's renderer and fallback fonts are kept by their versioned URL, and the page hands the worker what its first visit downloaded. The worker registers after the app's first frame, and a first visit saves at most `dartvel.pwa.precacheRoutes` pages (25 by default).
- Web: clicking or tapping a button no longer draws the browser's blue focus ring or tap highlight around its text. Dartvel builds the semantics tree on every page, which made its elements focusable DOM that Chrome decorated; plain Flutter builds it only for a screen reader. The browser ring now shows only while the user navigates with the keyboard.
- `dartvel --version | head -1` (or any command piped into a reader that stops early) ends quietly instead of printing an unhandled broken-pipe exception and exiting 255.

## 0.13.16 — 2026-10-22

- A backend now compiles when the app has a data model with its own pages (the default). The pages' static-path lookup named `DV.Database`, which a backend compiled without Flutter does not have, so `dartvel build web-server` failed for any such app. Found by the new browser conformance test.
- `dartvel_documents` compiles for the web: PDFium sits behind a conditional import, and on the web `DVDocuments.open` answers `DVDocumentUnavailable` with the reason. Its first version imported `dart:ffi` from the public library, which broke Media-Bits' web build.
- New package `dartvel_documents`: PDFs drawn by a bundled, sha256-pinned PDFium (every desktop and mobile target), presentations converted with LibreOffice where installed; `DVDocuments.open`, `renderPage`, `DVDocumentPage`. Verified on Linux x64; other targets bundle it but are not yet run. Built for Media-Bits' PowerPoint and PDF items.

## 0.13.15 — 2026-10-22

- `DVMediaController.play()` after the end starts again from the start, as a browser's video does. On Linux a finished video stayed on its last frame and Play did nothing. Found in Media-Bits' transport.
- Linux file and message dialogs belong to the window the person is using (transient for it, modal, centred on it), never to a window opened with `takesFocus: false`. With no owner the window manager placed them where it liked; with a projector filling another display that was behind the projector, and nothing seemed to happen. Found in Media-Bits on a two-display desk.

## 0.13.14 — 2026-10-22

- Native scaffold cleanup retains Flutter's resolved plugin metadata, so a fresh development build can name the JNI and other native plugins in its shell manifest. Counter-app tests and IDE artifacts are still removed.
- An armed `.draggable(...)` refreshes its outgoing payload on rebuild and clears it on removal.
- Drop zones and draggables retain their names as `title` and `aria-label` in the server document, including names derived from their text, through the existing semantics renderer.
- Drag and drop on one widget and out of the app: `DVModifier().dropTarget(onDrop: ...)` takes files, links and text dropped on it (the smallest target under the drop wins, else the window), and `.draggable(DVDragPayload(...))` carries them to a drop target in the app or, in a browser, out to other tabs and applications. `DVDropEvent` gains `urls`, and its `files` are `DVIncomingFile`s read with `await file.readBytes()` whether the platform gave a path, an Android content URI or a browser `File`; `DVDragDrop.draggingOver` still reports a drag over an accepting window. Drop zones and draggables are named like every hoverable control (their words or `.tooltip(...)`), enforced at run time and by the tooltip lint. `dartvel build android` writes a JNI-reached `OnDragListener` bridge and `dartvel build ios` a `UIDropInteraction`/`UIDragInteraction` bridge. Verified: widget and window delivery in tests, and in headless Chrome a file, link and text dropped through Chrome's own drag pipeline plus a drag out of a `.draggable()`. Not yet run on an Android or iOS device; desktops have no drag out to other applications yet.
- Breaking: `DVDroppedFile` is replaced by `DVIncomingFile`. Its synchronous `bytes` is now `await file.readBytes()`, and `mimeType` is nullable instead of an empty string.
- `dartvelDefaultTheme` names its bundled Manrope by asset path (`packages/dartvel_flutter/Manrope`) instead of passing `package:`. Flutter hands a theme's package on to every style merged into it, so a widget naming an installed font loaded with `DV.Platform.fonts` asked for `packages/dartvel_flutter/<font>` and was drawn in Manrope. Found in Media-Bits' font picker on Linux, where every font previewed the same.

## 0.13.13 — 2026-10-21

- `DV.Platform.fonts`: the installed font families and faces (`families()`, `faces()`), and `load(family)` to render a picked family through FontLoader. Linux via fontconfig (the list matches `fc-list`, verified in a running app) and the web via the Local Font Access API (verified in headless Chrome); Windows (registry), macOS (CoreText) and Android (`/system/fonts`) written and unit-tested, not yet run there; iOS and other browsers answer an empty list with the reason.
- `DVWindowOptions(takesFocus: false)`: a projector or stage-display window that never takes the keyboard from the operator's window, when it opens, when it is clicked, or through a widget inside it. Built on Linux (GTK accept-focus and focus-on-map off) and verified with two windows under openbox on a two-monitor X server; elsewhere the window opens with `DV-WINDOW-016` on its `codes`.
- A native folder generated by `flutter create` or a vendor embedder's `create` (tizen, elinux, webos, tvos) leaves nothing else in the project, also when the command fails: no counter-app `test/widget_test.dart`, `.metadata`, `.iml`, `lib/main.dart` or empty `test/`. 0.13.10 covered only a successful `flutter create`.
- File associations: `dartvel.fileAssociations` (or `DartvelConfig.fileAssociations` in a Dart config class, same parser and messages) is registered by `dartvel build` on every target: web manifest `file_handlers`, a Linux/Sony eLinux desktop entry and shared-mime-info package, a per-user Windows registry script, macOS/iOS document types and UTIs, Android intent filters, Tizen app controls. Opened files arrive on `DV.Platform.associations.opened` on every target, with `pick()` as the fallback; per-type icons on web, Linux and Windows. Verified on Linux (a file opened through `gio open` reaches the running app, a second file is handed to the same instance) and on the web (manifest handlers and `launchQueue` delivery in headless Chrome). Android, iOS, macOS, Windows and an installed PWA are generated and unit-tested, not yet run there; Tizen delivery is not wired; no MSIX is produced.
- Build cache: `dartvel build web` / `web-server` reuse Flutter's web build and each route's semantics capture when their inputs' contents are unchanged (`.dartvel/cache`, `--no-cache` to bypass). A warm rebuild of a fresh `dartvel create` app took 73 s instead of 263 s with byte-identical output, server binary included; a backend-only edit recompiles Flutter but reuses every capture. The Flutter web step now starts from an empty `build/web`.
- `SOURCE_DATE_EPOCH` fixes the service worker's build id, so two builds of the same sources can be compared byte for byte.

## 0.13.12 — 2026-10-21

- App icon quick actions (`dartvel.appShortcuts`, `DVAppShortcut`) declared once and written by the build for every target: the web manifest's shortcuts, Android `shortcuts.xml`, iOS `UIApplicationShortcutItems`, Linux desktop actions. Each opens its route.
- `DVContextMenu`: a per-element menu opened by right-click, long-press, the menu key or Shift+F10, and by screen readers as custom actions. On the web it adds "More" for the browser's menu and leaves Shift+right-click to the browser; it steps aside for selected text so Copy and Select all still open; every item's tooltip is its label.
- Android media: `dartvel build` writes a Media3 (ExoPlayer) player, media session and CameraX camera bridge behind the existing `DVMediaController` and `DVCameraController` contracts, with device selection, permissions and one native event decoder shared with Apple targets. Built and unit-tested; not yet verified on a device. Apple players and cameras are not implemented yet.

## 0.13.11 — 2026-10-21

- A web-server binary built without Studio answers `/_dartvel/pages` with an empty list instead of a 404 on every page load.


## 0.13.10 — 2026-10-21

- Linux video, cameras and screens through GStreamer: frames drawn into Flutter, webcams and capture cards (`DVCameraDevice`, `DVBox.camera(device:)`), each display as a screen (`DVCameraLens.screen`; also the web's `getDisplayMedia`), JPEG photos and MP4 recording; the first audio output or microphone that opens.
- `DVWidgetRecorder` and `DVBox.recorded`: record part of the screen to MP4 or stream it over RTMP. `loop:` on media boxes; one camera or player shared by several boxes.
- `dartvel.startRoutes` (the page an installed target opens on); the build shows the generator's error; `dartvel_windowing` builds for the web, with `showInWindowDialog`.


## 0.13.9 — 2026-10-20

- Ordinary pages carry request-time data in their first document: export `dartvelRoutePageData` (route pattern -> resolver) from `lib/backend/page_data/index.dart`; `DVPageData.document` holds typed headings, paragraphs and links (`DVDocumentBlock`), escaped, with unsafe link schemes written as text. The file may not import Flutter (`DV-PAGE-010`).
- A backend function returning a model, or a model holding models, encodes (`dvToEncodable`); the server registers the application's models at startup. Before, `jsonEncode` failed on the generated extension `toJson`.


## 0.13.8 — 2026-10-20

- CSV import reads what export writes: a quoted value keeps its commas, quotes and line breaks (`dvParseCsv`, `dvSplitCsvRecords`), and resumable CSV chunks are cut by record. An app's own `exportCsv` file with a note like "first, second" could not be imported back.
- Fields typed `List<T>`, `Map<String, T>` or another model are rebuilt from JSON element by element (nested models through their own parser) instead of a cast that threw on decoded JSON.


## 0.13.7 — 2026-10-18

- `DVModifier.maxWidth`/`maxHeight` hold inside a column that stretches its children: the bounded box sits at the start edge instead of being forced to the full width (a lead paragraph capped at 680 ran 1,270 pixels). Under loose constraints nothing changes; `.centered()` still centres.
- `@DVBoot` bodies are lowered outside `abstract final class DV`, into a top-level `_dvBootSteps` list, so an app name that matches one of DV's statics (`Session`) resolves to the app's own.


# Changelog

All notable changes to this project will be documented in this file.

Dartvel is pre-1.0. Minor versions may contain breaking changes; breaking
changes are called out explicitly below.

## 0.13.6 — 2026-10-17

- `DVIconButton` is removed: an icon-only control is `DVBox(Icon(...), DVModifier().tooltip(...).onTap(...))`, with `.minimumTapTarget(width: 48, height: 48)` for touch. It stretched to fill whatever held it (an eye icon filled a password field).
- `DVAuthAppearance.frameBuilder` draws an app's own sign-in screen around the framework form; `signInTitle`/`signUpTitle`; `dartvel.auth.forgotPassword` links the sign-in form to the app's reset page; narrow screens show the brand.
- `DVBox.row` honours an explicit `crossAlign: .stretch`; an unset row still centres.


## 0.13.5 — 2026-10-17

- `@DVBoot` runs in every entry its code can run in: the app, and the web server, worker and cron processes, through one runner in dartvel_core (`DVBootStep`, `dvRunBoot`). A hook in a file that imports Flutter stays in the app; naming `server` from one is refused (`DV-RUN-008`).

## 0.13.4 — 2026-10-17

- Generation copies enums only from `lib/models` files that declare a data model; another file there keeps its own enums, so importing it beside the barrel compiles again.
- The prebuilt auth pages show a `dartvel.pwa.icon` (or `dartvel.auth.heroImage`) from the `web/` folder on the web, instead of a silent 404 on `/assets/web/...`.

## 0.13.3 — 2026-10-17

- An `@DVAppRoot` may wrap the project's own `@DVFunctionalWidget` (the application entry imports the generated widgets).

## 0.13.2 — 2026-10-15

**Breaking (alpha):** `@DVModel(generatePublicPages: ...)` is now `generatePages`. A generated model page was never necessarily public: the model's `view` policy decides who may open it, so a model's pages can be private and auth-guarded. `dartvel migrate-code` rewrites old code.

- Every page's scrollbar stays on screen and draggable whatever theme the app brings. Before, only apps on Dartvel's default theme got it; an app's own scrollbar colours are kept.

## 0.13.1 — 2026-10-15

- Fix: 0.13.0's host routing replaced every page's own meta description with the site-wide one, in every app. Host routing is reimplemented (below) and pages keep their descriptions.
- One web-server binary can serve several hostnames: `dartvel.hosts` maps each host onto a part of the route tree (`docs.example.com` is `/docs`, `*.apps.example.com` is `/apps/{label}`), with canonical URLs and a sitemap and robots.txt per host, `301`s from a route's old location to its host, and a Flutter web client that routes by the host after hydration. Without `dartvel.hosts` nothing changes. See docs/web-server-binary.md.

## 0.13.0 — 2026-10-15

**Breaking (alpha):** application entry is now one line in every app, `void main(List<String> args) => DV.run(args);`. Startup work goes in a private `@DVBoot()` function; an existing Flutter root goes in `@DVAppRoot()`. `DV.run` negotiates the launch (terminal, single instance) before the app runs.

- Middleware is the `middleware:` field of `@DVPage` and `@DVBackendFunction`.
- Backend functions are typed end to end: a function that takes or returns a data model gets the model, not JSON. `dartvel create` scaffolds a typed backend function and a plain index page.
- `dartvel doctor --conventions` and `dartvel build --strict` check an app against Dartvel's conventions (rules DV-CONV-001 to 011).
- Web-server builds route by inbound host (`dartvel.hosts` in pubspec.yaml): exact and wildcard hosts, trusted-proxy `X-Forwarded-Host`, per-host SEO, canonical links, robots.txt, sitemap.xml and cache keys, and 301s for legacy tool URLs.
- Web drag and drop delivers file bytes (`DVDropEvent.files`, `draggingOver`), and `DV.Platform.media.readCapture` reads a capture.
- Fix: the JS minifier kept a regex with quotes from corrupting a following template literal.
- Fix: a pure-Dart server with a data model compiled again (the backend no longer imports Flutter unless a function names a model).
- CLI release binaries for macOS (arm64, x64) and Windows build on Codemagic from a version tag.

## 0.12.2 — 2026-10-14

- Fix: a web-server binary's backend saw no pages. `DVSitePages.load()` read `dartvel_routes.json` from disk, but a web-server binary serves its site from the pack inside it, so every page-reading backend (a site search, an llms.txt) got an empty list; dartvel.dev's search answered every query with a 500 for two days. The manifest is now read through the site's registered asset source.
- Every password field in every Dartvel app now has the same show/hide control, including Studio's sign-in, its first-run setup and its record editor's write-only fields, which had none. It is one toggle button named "Show password" (also its tooltip) with a pressed state: `aria-pressed` on the web, the toggled state elsewhere. **Changed:** it no longer renames itself "Hide password" once pressed, so a test that looked for that label should look for the pressed state instead. In Studio's sign-in, Tab from the password now reaches the eye before Sign in, as it already did in forms.
- The server-rendered HTML now carries a page's form fields: each captured text field is a labelled `<input>` (or `<textarea>`) with `data-dv-field`, and a password input carries the eye as a real `<button aria-pressed>` that works before Flutter has loaded. Studio's sign-in and setup documents carry their fields too. When Flutter takes over, a field keeps what was typed into the document and whether it was revealed, and the document's input is emptied. With scripting off the document's eye is hidden, since it cannot work there.
- **Security:** `GET /metrics` is private by default. It answers callers on loopback or a private network whose request no proxy forwarded, and anyone sending `Authorization: Bearer` with the server's `DARTVEL_METRICS_TOKEN`; everyone else gets a `404`. It used to serve request counts, route timings and uptime to anyone (dartvel.dev did). `dartvel metrics --token` (default `DARTVEL_METRICS_TOKEN`) sends the token. A scraper on the internet needs the token now.

## 0.12.1 — 2026-10-14

- Adding a data model field with a declared default now reads older missing or null values through that default, preserving existing zero, false and empty values. Primary constructor defaults, classic optional constructor defaults and field initializers are retained; generated SQL migrations backfill literal defaults. Required fields without a default fail with the data model, field and record key in the error. Encrypted fields never receive plaintext SQL defaults.

## 0.12.0 — 2026-10-12

- Fix: a control with both `.semanticButton()` and `.onTap()` was announced as two nested buttons, the outer one with no name. The tap control now carries the name and the button role alone. The `dartvel build` accessibility audit caught it on the docs pages' "On this page" entries.
- **Breaking (accessibility):** everything hoverable now has a tooltip, and the tooltip is the control's name. Anything made with `.onTap()` / `.onPressed()` shows a tooltip on mouse hover, keyboard focus and long press, reads the same words to a screen reader, and (on the server-rendered page) carries them as `title` and `aria-label` on every link and button. A control with text takes it from its text; a control that is only an icon needs `.tooltip('...')` on its `DVModifier` (or `.semanticLabel()`), or must be a new `DVIconButton(icon:, label:, onPressed:)` whose `label` is required. An icon-only control with no name now throws in a debug build naming the file and line, and `dartvel build` fails (and `dartvel doctor` reports) on the same rule read from the source: `IconButton`, `FloatingActionButton` and `PopupMenuButton` without `tooltip:`, icon-only `DVModifier` controls, and icon-only `InkWell`/`GestureDetector` with no `Tooltip` around them. The generated page HTML for links and buttons gains `title`/`aria-label` attributes, so a build that diffs exact markup will see them.
- Paid target `mcu`: a microcontroller with no Linux (ESP32-S3) gets C that draws with LVGL and an ESP-IDF project, compiled from the app's pages. The app has to be built entirely from Dartvel primitives (DVBox, DVText, DVModifier and signals); anything else stops the build with its file and line. On a free install `dartvel build mcu` explains the target and how to get it.
- **Breaking (paid targets):** the build targets Flutter does not officially support now need a paid Dartvel Cloud plan, and their code has left this repository: `visionos`, `horizon`, `chrome-extension`, `firefox-extension`, `vscode`, `telegram` (`dartvel build telegram` and `dartvel dev telegram`), the terminal targets (`linux-cli`, `macos-cli`, `windows-cli`, `fuchsia-cli`, each also `-tui`) and `fuchsia`. On a free install `dartvel build <target>` exits 69 with what the target is, `dartvel build <target> --cloud` and `dartvel targets add pro` (which adds the private `dartvel_targets_pro` package as a dev dependency); `dartvel doctor --target` answers the same way, and `dartvel build all` builds only free targets. `dartvel engine --os fuchsia` is gone with the Fuchsia target, and a `web` or `web-server` build of a project that declares `dartvel.telegram` no longer loads Telegram's SDK. Free targets are unchanged: Android, Fire OS, iOS, web and web-server, Windows, macOS, Linux, Sony eLinux, tvOS, Tizen and webOS. The runtime APIs that go with them are paid too: see the next entry. Dartvel 0.11.5 and earlier built every one of these targets in the open and remain MIT licensed.
- **Breaking (paid runtimes):** the runtime APIs behind those targets now need a paid Dartvel Cloud plan from the next release, and their code has left this repository for the private `dartvel_runtimes_pro` package: `DV.Platform.telegram`, `DVTelegramFrame` and the rest of the Telegram host API, Telegram sign-in (`DVTelegramAuthProvider`, `DVTelegramInitDataValidator`), Telegram Stars purchases (`DVTelegramStarsAdapter`), `DVTelegramConfig`, the XR runtime behind `DV.Window` (`DVXR`, `DVSpatialSession`, `DVSpatialCapability`, `DVXRConfig`, `DV.Test.fakeXR` and the rest of `xr/`), `DVTerminalSurface` with terminal size and graphics negotiation (`DV.Platform.terminal`) and `DVBrowserExtension` (`DV.Platform.browserExtension`). They plug into new public extension points that stay MIT: `DVPlatformHost` (`DV.Platform.registerHost`), `DVWindowSpaceBackend` (`DVWindowManager.registerSpaceBackend`, with `DVWindowOptions.space` and an opaque `DVWindowingCapability.spatial` replacing the XR-typed options and capability), `DVAttachedSurface` (`DV.Platform.useRenderSurface(surface, attached: ...)`, `DV.Platform.attachedSurface`), `DVWindowSharedStore.reserveNamespace` and the `dartvel_runtimes.yaml` manifest the generators read. With no package, a volume or immersive window is a page that says `DV-WINDOW-014`/`015`, the browser-extension flags are false, and `dartvel.telegram` stops generation with exit 69; `dartvel targets add runtimes` (or `add pro`) adds the package. A `dartvel:` section that configures a runtime may not hold a key that reads as a secret. `DVStore.telegram` and the `telegram` / `telegramStars` product fields stay as the identifiers of an invoice-writing store. Dartvel 0.11.5 and earlier shipped all of this in the open and remain MIT licensed.
- Fix: the MySQL TLS upgrade never completed against a real server since the 2026-08-29 TLS change. The socket connection cancelled its listener before `SecureSocket.secure`, which tears down the raw socket, so every `prefer`/`require`/`verifyCa`/`verifyFull` connection died with `HandshakeException: Connection terminated during handshake`. It now pauses the listener, and a connection whose handshake fails is discarded instead of left set (the next call used to report `StreamSink is closed` instead of the real error). `mysql_adapter_test.dart` now runs against a real MariaDB (`DARTVEL_TEST_MYSQL_PORT`, see CONTRIBUTING.md) and checks `Ssl_cipher` for each mode.
- Billing: a Bachs provider (`DVBachsBillingProvider`, bachs.io): checkout sessions with the price checked against Bachs's product first, subscription change, cancel, resume and pause, the customer portal, and webhooks verified from `X-Bachs-Signature-V2` with every current signing secret accepted during a rotation. A `sk_sandbox_` key talks only to the sandbox. `dartvel.billing` in pubspec.yaml and `DVBillingConfig` choose Stripe, Paddle or Bachs and name the secrets that hold the keys (`BACHS_SECRET_KEY` and `BACHS_WEBHOOK_SECRET` by default); a pasted key is refused. Paddle invoices now carry the tax Paddle charged.
- **Breaking (paid targets):** the build targets Flutter does not officially support now need a paid Dartvel Cloud plan, and their code has left this repository: `visionos`, `horizon`, `chrome-extension`, `firefox-extension`, `vscode`, `telegram` (`dartvel build telegram` and `dartvel dev telegram`), the terminal targets (`linux-cli`, `macos-cli`, `windows-cli`, `fuchsia-cli`, each also `-tui`) and `fuchsia`. On a free install `dartvel build <target>` exits 69 with what the target is, `dartvel build <target> --cloud` and `dartvel targets add pro` (which adds the private `dartvel_targets_pro` package as a dev dependency); `dartvel doctor --target` answers the same way, and `dartvel build all` builds only free targets. `dartvel engine --os fuchsia` is gone with the Fuchsia target, and a `web` or `web-server` build of a project that declares `dartvel.telegram` no longer loads Telegram's SDK. Free targets are unchanged: Android, Fire OS, iOS, web and web-server, Windows, macOS, Linux, Sony eLinux, tvOS, Tizen and webOS. The runtime APIs (`DV.Platform.telegram`, the XR runtime behind `DV.Window`, `DVTerminalSurface` and the `dartvel.terminal` opt-in, `DVBrowserExtension`) stay in the free framework for now. Dartvel 0.11.5 and earlier built every one of these targets in the open and remain MIT licensed.
- `package:dartvel_cli/build_targets.dart`: the public extension point for targets the CLI does not build itself. A `DVBuildTarget` either builds itself or rides a free platform's pipeline through `DVPlatformVariant` (extra Flutter arguments, steps left out, hooks before and after the Flutter build); a package names its targets in `dartvel_targets.yaml` and the CLI runs the build through the package's executable. `dartvel targets` lists what an install can build.
- Google Play purchases: `DVPlayStoreAdapter.fromSecrets(DVPlayStoreConfig(...))` builds the adapter from DV Secrets (`PLAY_SERVICE_ACCOUNT_JSON`, or `PLAY_SERVICE_ACCOUNT_EMAIL` and `PLAY_SERVICE_ACCOUNT_KEY`) and `dartvel.purchases.play` (`packageName`, `pushAudience`, `pushServiceAccount`; a misspelt key stops the build). The adapter used to throw on its first call unless the application supplied an HTTP transport, and a push was refused unless it was also given its audience; it now sends over DV.Http to Google's hosts only. A credential read from a secret is never repeated in an error.
- `dartvel store data-safety` writes the Play Console Data safety import CSV and a worksheet from the pubspec, and `dartvel build android --format aab` writes both beside the bundle. It derives only what Dartvel's own data flows fix (crash reports to the backend, analytics, purchase receipts, account ids); permissions, SDKs and everything else are TODO questions. See `docs/data-safety.md`.
- Static web: `dartvel build web` writes the `.htaccess` and a new `_headers` (Netlify, Cloudflare Pages) for every site. Before, a site without `dartvel.seo.siteUrl` got no `.htaccess`, so its deep links 404'd on Apache. Both now send the same `X-Content-Type-Options`, `X-Frame-Options` and `Referrer-Policy` as the Dartvel server, keeping any the host sets.
- **Breaking (Android):** a release build of `android` or `fireos` (and of the paid `horizon`) needs a release key and is refused, before anything is generated, when there is none: set `dartvel.android.signing.keyProperties` or the `DARTVEL_ANDROID_KEYSTORE`, `DARTVEL_ANDROID_KEYSTORE_PASSWORD` and `DARTVEL_ANDROID_KEY_ALIAS` variables (`DARTVEL_ANDROID_KEY_PASSWORD` when it differs). Release used to be signed with the debug key. The key reaches Gradle only through the environment; the generated Gradle block fails a release build without one instead of falling back. Debug and profile builds are unchanged.
- Security: Android release builds are safe by default. The main manifest declares `INTERNET` (Flutter put it only in debug and profile, so a release build could not reach its backend; `dartvel.android.internet: false` opts out); `allowBackup` is off, with data extraction and backup rules that also stop device-to-device transfer (`dartvel.android.allowBackup: true` allows backup but still excludes the databases, the session token and the offline store); cleartext is refused through a generated network security config except to `dartvel.android.cleartextHosts` (debug and profile also reach localhost and the emulator host); and R8 keeps `dev.dartvel.**`. Before, R8 removed `DartvelActivityBridge` from a release APK and renamed the other bridges' methods, so the first permission request from Dart failed on a device.
- Security: the native server and client libraries move to rustls 0.23.45 (RUSTSEC-2026-0285, TLS 1.3 handshake messages accepted across encryption levels) and h2 0.4.20 (RUSTSEC-2026-0258, unbounded empty DATA frames on HTTP/2). PEM certificates and keys are read with rustls-pki-types instead of the unmaintained rustls-pemfile (RUSTSEC-2025-0134); `rustls-native-certs` 0.8. Rebuilt for linux-x64 and windows-x64; the windows-x64 library had predated request body limits and was refused by `serve()`. linux-arm64 and macOS still carry the September build until they are rebuilt on their own hosts.
- Security: every response from `serve()` now carries `X-Content-Type-Options: nosniff`, `X-Frame-Options: SAMEORIGIN` and `Referrer-Policy: strict-origin-when-cross-origin`, plus `Strict-Transport-Security` when the server terminates TLS. Before, only Studio's pages had them, so an application's pages could be framed by any site. A header a handler sets wins; `serve(securityHeaders: {})` turns them off. The `securityHeaders` middleware now sends `X-XSS-Protection: 0` instead of enabling the legacy filter.
- Telegram Mini Apps (the build target and the runtime are paid, see above): `dartvel build telegram` and `dartvel dev telegram` use the shared web pipeline. `DV.Platform.telegram` exposes host controls, live theme/viewport signals and storage. Configured generated backends verify Telegram initData before issuing Dartvel sessions; bot tokens stay server-side.
- `DV.log` is one structured log stream on every target: a tag and fields on every record, a method per level, the platform log mirrored over FFI (logcat, the Apple unified log, journald, the browser console), a capped rotating log file on each device with `DV.log.export()`, `share()` and `clear()`, warnings as crash breadcrumbs, and opt-in shipping to the application's own backend under `dartvel.logging.ship`. Sensitive data model fields, credential-shaped values and resolved secrets are redacted before any destination sees a record.
- **Breaking (Flutter):** `DV.log` takes `level: DVLogLevel.warn` rather than a string and returns nothing, the same as on the server; drop the `await`. It no longer sends every line to product analytics as an event, and neither does `DV.ObservabilityAndLogging.error`.

## 0.11.5 — 2026-10-09

- Web-server binaries cache public pages. A public GET route is rendered once and served from a bounded in-process cache with an `ETag` (and `304` on revalidation) until content changes: an OTA update, a Studio save or publish, or a new binary clears it. Guarded routes, requests with a cookie or authorization, responses that set a cookie or are not `200`, and routes with a data resolver are never cached; a route opts out with `cache: false`. NaijaLife's sign-in page went from 72 to 1,789 requests a second with byte-identical HTML.

## 0.11.4 — 2026-10-08

- 3D scenes render. New package `dartvel_scene`: `DVBox.scene` draws through Flutter Scene, on Flutter GPU natively and WebGL2 in the browser, with lights, glTF models, and boxes, spheres and planes in JSON PBR materials. `dartvel.scene3d.enabled: true` installs it and `dartvel build` switches Flutter GPU on in each platform's files. A target without Flutter GPU shows the scene's poster with `gpuInitFailed`.
- **Breaking for native hooks:** Dartvel moves to `hooks` 2 and `code_assets` 2 (Flutter Scene needs them). A project with its own build hook on `hooks` 0.20 moves with it; generated FFI and Apple modules now use `native_toolchain_c` 0.19.4.

## 0.11.3 — 2026-10-08

- `dartvel.redirects`: declared redirects answered before routing and the guard, on the web-server binary and the preview server.
- Auth pages and forms: Enter submits, a pending state while submitting, sign-up links, and a wide branded layout with the app's own brand panel.
- Tray menus: separators, headers, check and radio marks, submenus, in-place updates and icon clicks on macOS, Windows and Linux; tray-resident windows (hide/show, close hides) and launch at login.

- A backend function returning `String` reaches the client as that text. The client used to JSON-decode it, so a String holding JSON arrived as a Map and the generated `as String` cast threw.

- `DV.Navigation.push` puts the pushed page's URL in the address bar, so a copied link or a reload opens the page that was pushed, not the one underneath.

## 0.11.2 — 2026-10-07

- Guarded pages are refused on the server: a signed-out request for a guarded route gets a 302 to the sign-in page (or a bare 401 without one), never the guarded screen's HTML.
- A guarded route's old semantics capture is deleted, never served.
- Launcher name and icon come from `dartvel.pwa` on Android, Fire OS, iOS, macOS, Windows and Linux.
- Native folders are ephemeral: `dartvel create` makes none and enables every platform; builds generate the platform folder they need. The default icon is `assets/icon.png`.
- `dartvel upgrade` installs the latest CLI release, repairs PATH and removes the old binary, rolling every step back on failure.

## 0.11.1 — 2026-10-05

- Web-server binaries read bundled assets on request from an indexed pack,
  negotiate precompressed responses, and keep decoded public assets in bounded
  caches. Studio assets remain private and uncached. Linux builds with a
  compatible native library load deferred AOT units from the executable.
- Asset responses support ETags and single byte ranges; oversized decimal
  ranges are ignored instead of causing request errors.

## 0.11.0 — 2026-10-05

Packages: dartvel_core, dartvel_shelf, dartvel_flutter, dartvel_cli and
 dartvel_dev 0.11.0; dartvel_generator 1.4.4.

**Breaking:** Router integrations now use `dartvelNavigator2_0Routes` and
`dvNavigatorPages`; the former `dartvelPages` and `dartvelPageFor` helpers
are removed. Update integrations before moving from 0.10.x to 0.11.0.


- Navigator 2.0: `dartvelNavigator2_0Routes(at:, onLocationChanged:)` returns
  every Dartvel route as `DVNavigatorRoute` entries to spread into an app's own
  route table, with `dvNavigatorPages(location, table)` for its RouterDelegate.
  Replaces the per-location `dartvelPages` and `dartvelPageFor` (removed).
- Every link has a preview: parameter routes preview the concrete path with its
  parameters, and guarded pages and config routes preview a sign-in card with
  their public title instead of building the protected page.
- `dartvel create` and `dartvel init` are one command: in an existing project
  both adopt it (plan first, `--dry-run`/`--yes`, nothing overwritten); where
  there is no project both create one. `create` no longer refuses.
- `DV.Platform.fileStorage` is now `DV.FileStorage` on the device's own disk on every target (Android, iOS, macOS, Windows, Linux, embedded Linux, and the origin private file system on the web), whatever `DV.FileStorage` is configured with, with `.cache`, `pick()`, `pickDirectory()` and `requestAccess()`. Before, it was the app's default adapter (memory unless configured).
- `dartvel.fileStorage` in pubspec.yaml (`access: [photos, media, documents, allFiles]`, `reason`, `shareAppFiles`) declares what the app may reach beyond its own files. `dartvel build` writes it into the AndroidManifest per API level, the iOS/macOS Info.plist and the macOS sandbox entitlements. `DVFileStorageConfig.toDeclaration()` gives back exactly the map it parses.
- Android: an app asking for `allFiles` is taken to its "All files access" switch in Settings, and the answer is read from `isExternalStorageManager()`. A permission two groups both need is declared once.
- Deprecated: `DV.Platform.files`. Use `DV.Platform.fileStorage`; it writes to the same directory on Android and the web.

- Billing: subscription lifecycle on Stripe and Paddle: change plan (with or without proration),
  cancel now or at period end, pause, resume, status, and a customer-portal link, each acting on the
  customer's current subscription.
- Every form is now a keyboard form with nothing added: Tab walks the fields and controls in draw order, Enter moves to the next field and submits from the last one, and every `.onTap()`/`.onPressed()` control is a focusable button with a visible focus ring and a screen-reader name. A refused save is announced in a live region, written under the field it names, and given the focus.
- `DVVisibilityToggle` (sealed: `eye`, `none`, `custom(builder)`) for password/sensitive field visibility toggles. `.input(obscureText: true)` gets the eye by default; `.none` turns it off and `.custom(builder)` replaces it.

## 0.10.0 — 2026-10-02

Packages: dartvel_core, dartvel_shelf, dartvel_flutter, dartvel_cli and
dartvel_dev 0.10.0; dartvel_generator 1.4.3 (constraint only).

### Highlights

- **Studio is part of the application** (details below), and it passes the
  browser check on a real web-server build: sign-in by keyboard, every screen
  server-rendered with its own address, back and forward, deep links, Ctrl+F,
  text selection and copy, Tab order, screen-reader labels, Enter submits the
  sign-in, and no page errors.
- **Typing keys reach text fields on every Dartvel page.** Space, Enter, the
  arrows, Home and End were taken by the page before a focused field saw them,
  so Enter did not submit forms. Fixed in `dartvel_flutter`.
- **Studio:** reusable components in free Studio with an Insert panel, the
  canvas draws a page exactly as the site does, the app's own splash while
  Studio loads, Figma/Bubble/Power Apps keyboard shortcuts, and syncing
  Studio's changes to the repository (file writes in `dartvel dev`, bundled in
  builds, GitHub pull request or push).
- **Sensitive model fields are write-only inputs**, like a password field, in
  `Model.Form()` and Studio's record form.
- **Dartvel Preview**, the app that opens a `dartvel dev` project on a device,
  first slice; `dartvel preview` folds into `dartvel dev --release` and
  `dartvel deploy --preview`.
- **`@DVBackendFunction(aiTool: DVAITool(...))`** makes a backend function an
  AI tool without exposing every backend function.
- **Keyboard shortcuts** (`DVShortcutScope`) and interactive link previews.
- Docs: a `/docs/platform` page for `DV.Platform`, adopting Dartvel in an
  existing native app, and the accepted Server State (`initServerState`)
  design in the spec.

### Deprecated (no breakage)

- `dartvel.webPrerender` is ignored with a warning; it never did anything.
- `DV.Platform`'s capitalised members (`Window`, `Camera`, `DeepLinking`, ...)
  are `@Deprecated` aliases of the lowerCamel ones (`window`, `camera`,
  `deepLinks`, ...) for one release. `Notifications` and `notifications` are
  different members and both stay.
- `dartvel preview` forwards to the new commands for one release.

### Breaking

- `dvAdminAsset`/`DVAdminAsset` and the separately built Studio
  (`dvBuildStudio`) are removed (see Removed below).

### Details

- `dartvel dev --release` serves an existing production web build locally,
  with `--host` and `--port`. It uses the same route renderer as web-server.
- Branch deployments move to `dartvel deploy --preview`, with `--from-pr`,
  `--list`, `--open`, `--logs`, `--destroy` and `--sweep`. Log retrieval remains
  unsupported; `--logs [--follow]` reports that limitation.
- `dartvel preview` is hidden from help and forwards to the new commands
  with a deprecation message for one release.

**Coding agents are set up from one source.** A Dartvel project had no agent
documentation at all, so whichever agent you opened it in inferred the rules
for itself, and eleven tools each wanted a differently named file to be told
the same thing. `dartvel create` and `dartvel init` now write `AGENTS.md`,
`CLAUDE.md`, `GEMINI.md`, `AGENT.md`, `CONVENTIONS.md`, `.cursorrules`,
`.cursor/rules/dartvel.mdc`, `.windsurfrules`, `.clinerules`,
`.kiro/steering/dartvel.md`, `.github/copilot-instructions.md` and
`.aider.conf.yml`, each carrying one block generated from
`docs/agents/rules.md` as it ships with the CLI, and `dartvel dev` replaces
that block so the rules an agent reads match the Dartvel version installed.

Everything between `<!-- dartvel:begin agents -->` and
`<!-- dartvel:end agents -->` is Dartvel's. Everything outside is the project's
and a refresh never touches it: a `CLAUDE.md` written before Dartvel was
adopted keeps all of its text and gains the block below it, a file deleted by
hand comes back, and a refresh that changes nothing writes nothing and prints
nothing. Codex, OpenCode, Devin and ChatGPT read the root `AGENTS.md` and get no
file of their own, which `AGENTS.md` states. The block names the documentation
shipped with the installed CLI, and `dartvel docs` when there is none beside it,
so it never points at a path that does not exist.

**Security: Studio is part of the application, guarded by the server.**
Studio was a second Flutter application, built on its own and served as
files under its mount, and serving files by path is how
`/__studio/index.html` reached a signed-out visitor with the whole Studio UI.
Studio's screens are now routes of the project's own app, at `<mount>` and
`<mount>/login`, and nothing under the mount is ever a file.

### Changed

- **Studio's pages are the application's pages.** The web-server binary (and
  `dartvel preview`) answers `<mount>` and `<mount>/login` with the
  application's own shell, rendered for that route by `dvRenderRoutePage`,
  the function every page is rendered by, with `noindex, nofollow`,
  `no-store` and no framing. `<mount>` goes only to a caller with the Studio
  grant; everybody else is sent to `<mount>/login`, and the app checks the
  grant again on every visit before it builds any Studio section.
- **Studio's code is a deferred library of the application.** Its screens
  and its sign-in are two deferred libraries, so a public page loads none of
  Studio. `dartvel build web-server` compiles Studio in with the
  `dartvel.studio` define, takes the parts only Studio's screens load out of
  the web root, and the binary keeps them in memory and hands them only to a
  session with the Studio grant; to anybody else they are a path that does
  not exist. A build whose Studio code would land in a public file is
  stopped.
- **No Studio where nothing can guard it.** An application with
  `dartvel.admin.enabled: false` has no Studio route generated at all, and a
  static `dartvel build web` never carries Studio: it has no server to guard
  it with.
- **`dartvel dev` runs Studio in the app.** A web app is run with Studio's
  routes, Flutter's development server passes `<mount>/api/` to the
  development backend, and the grant link opens on the app itself.
- Studio reads the project graph through `<mount>/api/graph`, behind the
  grant, instead of as a file.
- **Studio says who is signed in, and signs out properly.** The foot of
  Studio's rail shows the signed-in account and a **Sign out** control;
  signing out ends the session on the server (`<mount>/api/auth/sign-out`)
  and clears the cookie, not only this browser's copy.
- The first-run setup is the third Studio route, `<mount>/setup`, rendered
  from the application's shell like the sign-in; a documentation site with
  `access: studio` sends a signed-out reader to Studio's sign-in, which now
  brings them back to the page they wanted.
- **Cost to public pages:** a public page's JavaScript grows by about 1.2%
  (around 12 KB gzipped on dartvel.dev; `main.dart.js` +40 KB raw). dart2js
  keeps a Flutter framework method in `main.dart.js` once any code calls it
  on a class the page already builds, even when only Studio's deferred code
  does, and Studio's route registration itself lives there. Studio's own
  screens (about 360 KB) are in no public file. Accepted for this release.

### Removed

- The separately built Studio (`dvBuildStudio`), the static admin dashboard
  it replaced, and `dvAdminAsset`/`DVAdminAsset`, which resolved a request
  under the mount to a file on disk (the documentation site, a separate
  compiled app, keeps its own file resolution).

## 0.9.3 — 2026-09-29

**Studio lists every page the application has, and data models can be
designed in Studio.** Pages lists compiled routes from the route
manifest alongside stored pages, marked Code, Studio or Override;
compiled pages open read-only, **Edit this page** creates an override, and
**Restore compiled page** deletes it. In Studio's Data section, data models
(fields, types, validation rules, relations, indexes, access) are created,
edited and served with an instant data API at `/_dartvel/data/<Model>`, and
can be written to `lib/models` as `@DVModel` declarations during development.
**dartvel_shelf gains native WebSockets, upstream Shelf adapter (`fromShelf`),
streaming backpressure and native static file serving.** WebSocket connections
are backed by Axum/tungstenite with event-driven native wakeup callbacks;
`fromShelf()` mounts existing Shelf pipelines onto the native runtime;
response bodies stream with bounded-queue backpressure to prevent native
memory growth; and native static file serving supports byte ranges, HEAD, and
conditional requests.

dartvel_core, dartvel_flutter, dartvel_cli and dartvel_dev go to 0.9.3;
dartvel_shelf goes to 0.9.2; dartvel_generator 1.4.2 is unchanged.

### Added

- **Studio lists every page the application has.** Pages listed only what
  Studio had stored, so a site of fifty compiled pages opened on "0 / No
  stored pages yet". It now lists the compiled routes -- from the generated
  route manifest inside the application, from the build's project graph on a
  served Studio -- with the stored pages, each marked Code, Studio or
  Override, dynamic routes with their parameters; the overview's counts and
  the Site map show the same list. A compiled page opens read-only, as the
  application draws it or as its captured structure; **Edit this page** makes
  an override that takes the route over when deployed, and **Restore compiled
  page** deletes it. `dartvel admin generate` opens `DVStudioInApp` over the
  project's own routes and models, and the router generates
  `dartvelPagePreview`. (dartvel_flutter, dartvel_core, dartvel_cli)
- **Data models are designed in Studio.** A model's name, key, fields and
  their types, rules (smallest, largest, shortest, longest, pattern,
  unique), relations, indexes and who may use its data are made and changed
  in Studio's Data section, stored as a definition beside its records and
  served at once, with records browsed, created, edited and deleted in the
  same place. A designed model has a data API at `/_dartvel/data/<Model>`
  governed by its access, and on `dartvel dev` it can be written to
  `lib/models` as the `@DVModel` that compiles back to the same model.
  `@DVModel.validate(...)`, `@DVModel.uniqueField()` and `@DVModel(indexes:,
  access:)` declare the same rules in code. (dartvel_core, dartvel_flutter,
  dartvel_cli)
- **Upstream Shelf adapter:** `package:dartvel_shelf/shelf.dart` provides
  `fromShelf()` to mount existing Shelf pipelines, cascading handlers, and
  middlewares directly on Dartvel's native server runtime. (dartvel_shelf)
- **Native WebSockets:** `package:dartvel_shelf/web_socket.dart` provides
  `webSocketHandler` and `wsHandler` backed by Axum and tungstenite with
  event-driven native frame delivery callbacks (`aw_register_ws_wakeup_handler`).
  (dartvel_shelf)
- **Response and request body streaming with backpressure:** Bounded-queue
  backpressure prevents unbounded native memory growth when clients read
  slowly; request bodies are pulled chunk-by-chunk. (dartvel_shelf)
- **Native static file serving:** Native static asset handling streams via
  `tower-http` `ServeFile` with byte ranges (`206`, `416`), `HEAD`, conditional
  requests (`ETag`, `If-Modified-Since`), and path traversal protection.
  (dartvel_shelf)

## 0.9.2 — 2026-09-28

**A web page shows something to read, and how far it has got, before
Flutter starts.** The page text the build already writes for crawlers is
the page until the first frame, so the largest contentful paint is text
rather than the splash; a thin bar across the top follows the compiled app,
the renderer and the fonts as they arrive and completes on the first frame;
and `main.dart.js` is preloaded from the head. After the first frame the same
bar is `DvDefaultLoading` on every platform, and **`DV.progress`** shows it
for an application's own work. **Adopting Dartvel keeps the router an app
has:** besides go_router, the generated client mounts into auto_route
(`dartvelAutoRoutes`) and Flutter's Navigator 1.0 (`dartvelOnGenerateRoute`)
and 2.0 (`dartvelPageFor`), and `dartvel init` names any other router with
those three. The specification gains a **Brownfield** section: Dartvel
inside an existing native app, measured against Expo's. Numbers before the
change are in docs/web-performance.md.

dartvel_core, dartvel_flutter, dartvel_cli and dartvel_dev go to 0.9.2;
dartvel_shelf 0.9.1 and dartvel_generator 1.4.2 are unchanged. Nothing to
migrate: a page that wants the old spinner passes its own `loading:`.

## 0.9.1 — 2026-09-28

**Studio signs people in itself, and the web-server binary serves the page
the static build writes.** dartvel.dev now runs on the web-server binary,
and these are what that turned up. dartvel_core, dartvel_shelf,
dartvel_flutter, dartvel_cli and dartvel_dev go to 0.9.1; dartvel_generator
stays at 1.4.2, which already accepts it.

### Added

- **Studio signs people in itself, at `<admin.path>/login`.** It used to answer
  a signed-out visitor as a path nobody serves and leave signing in to the
  application's `/login`, which an application can turn off or replace and
  whose router does not know the mount exists. The sign-in is a Flutter page
  of the Studio app, in Studio's own style, light and dark, phone to desktop:
  it signs in against the application's accounts at `<mount>/api/auth/*`,
  asks for the second factor when the account has one, and then loads Studio
  from the server, which still decides on the `Studio.access` grant. A
  signed-out visit to a Studio page is sent there; Studio's data and API
  still answer a stranger as a path nobody serves. (dartvel_core,
  dartvel_flutter)

### Fixed

- **`dartvel build web` and the web-server binary render a page with one
  function.** The binary rendered routes from plain lines guessed out of the
  page source and never minified them, so a crawler or a reader with
  scripting off got no links, headings or code blocks, and the home page was
  250 lines where the static build wrote 32. Both now render with
  `dvRenderRoutePage` in dartvel_core: the static build for every route at
  build time, the binary on request from the page the build wrote into its
  manifest, `dartvel preview` likewise. The minifier, the static page head
  and the structured data moved into dartvel_core for it. (dartvel_core,
  dartvel_shelf, dartvel_cli)
- **The semantics capture waits out a slow first paint.** One route missing
  puppeteer's 30-second navigation timeout on a loaded machine failed the
  whole build; each route now has 120 seconds and three tries. (dartvel_cli)
- **HEAD on a server-rendered page answers as GET does.** It answered 404
  while GET answered 200, so an uptime monitor or a crawler that asks HEAD
  first saw no pages. (dartvel_shelf)
- **The PWA service worker leaves Studio and API reads to the browser.** It
  served every same-origin GET cache-first until the next deploy, Studio's
  API included, so Studio showed stale records. (dartvel_cli)
- **Signing in with `from=` a path the router does not serve loads it from the
  server** instead of drawing the application's not-found page.
  (dartvel_flutter)
- **Every Dartvel link has its right-click menu, wherever it is.** The menu
  (Open in a new tab, Copy link address, More) belonged to the page shell's
  selection area, so a link with none above it -- the default 404 page's
  "Go to the home page", a page with `selectable: false`, a kiosk with
  selection off -- showed its hover preview and no menu at all, the browser's
  own being off. `DVNavLink` now opens the same menu itself when no page menu
  covers it. (dartvel_flutter)
- **The web server answers a path no route serves with a 404.** It returned
  the application shell with a 200, a soft 404 a crawler indexed as a page.
  The shell is still the body, so the app draws its not-found page, and a
  page published from Studio still answers 200. (dartvel_shelf, dartvel_cli,
  dartvel_core)

## 0.9.0 — 2026-09-28

**Placement follows call sites: a module source reaches more of the
platforms Dartvel builds for, through a carrier per target.** The placement
matrix is in NEW_SPEC.md. A Dart package that needs `dart:io` no longer
throws in the browser: its asynchronous calls cross to a generated backend
route, which runs them behind the policy the application names in
`dartvel.modules.<id>.backendPolicy` -- the call runs with the server's
authority, so the build refuses one with no policy (DV-MODULE-021). C and
Rust compile to WebAssembly for the browser when the module is generated;
functions of numbers are real there and stay synchronous. npm packages and
WebAssembly binaries run on the Linux, macOS and Windows desktops in the
Node `dartvel build` copies into the bundle. A Swift package that imports no
Apple framework runs on Linux, Windows and the backend; one that does names
the import that blocks it. Also **`DVBox.threePane`**, one pane per panel of
a tri-fold, with a live demo on the UI page.

dartvel_core, dartvel_flutter, dartvel_cli, dartvel_dev and dartvel_shelf go
to 0.9.0 and dartvel_generator to 1.4.2. To migrate: a module regenerated
with `dartvel add --refresh` depends on `dartvel_core ^0.9.0`, and one that
carries a call to the backend needs `backendPolicy:` under its mount.

## 0.8.0 — 2026-09-28

Three things that were impossible or missing. **`dartvel add` wraps a package
from any ecosystem as a module:** a Dart package (`pub:`, `git:`, `path:`),
an npm package (`npm:`), a C library or a Rust crate (`c:`, `cargo:`), a
WebAssembly binary (`wasm:`), a JVM library (`maven:`, `jar:`) and a Swift
package or CocoaPod (`swift:`, `pod:`), each reached as `DV.Modules.<id>`
with what every operation does on a device, in a browser and on the backend
declared in the module and checked by the build. On the web, **a link to a
heading opens the page at that heading**, and **password managers save and
fill the prebuilt sign-in and sign-up pages.** Studio gains **a formula bar,
a command palette (Ctrl+K) and Ctrl+D**.

dartvel_core, dartvel_flutter, dartvel_cli and dartvel_dev go to 0.8.0;
dartvel_shelf to 0.8.1 and dartvel_generator to 1.4.1, which only accept the
new core. Nothing to migrate. `dartvel inspect modules [--json]` is new, and
`dartvel build` now refuses a call it can see to a module operation that
cannot run where it is building (DV-MODULE-013, DV-MODULE-014).

## 0.7.1 — 2026-09-28

A fix release. On the web, every page reported Esc handled, so the browser
never saw it, and Esc pressed in the page did not close the find bar. Esc now
reaches the browser unless the page has something open to close. A
dialog opened over a page also lost its keys to the page beneath. Both are
fixed in dartvel_flutter; nothing to migrate.

dartvel_core, dartvel_flutter, dartvel_cli and dartvel_dev go to 0.7.1.
dartvel_shelf stays 0.8.0 and dartvel_generator 1.4.0.

## 0.7.0 — 2026-09-27

`DV.Cache` becomes four calls, every data model gets a public page unless it
opts out, and outbound webhooks can go as CloudEvents or signed the Standard
Webhooks way, with an AsyncAPI 3.0 catalog served beside `openapi.json`.
Change capture and offline data models are declared rather than wired, and
application-facing Dart is written with primary constructors, which raises
the SDK floor to Dart 3.13.0 and Flutter 3.47.0.

dartvel_core, dartvel_flutter, dartvel_cli and dartvel_dev go to 0.7.0,
dartvel_shelf to 0.8.0 and dartvel_generator to 1.4.0 (after 1.3.1; its
0.6.1 and 0.6.2 were numbered with the family by mistake). The package
changelogs list every change; the ones below need action.

### Breaking

- **`DV.Platform.tray.show(icon:)` takes a generated asset.** The icon is a
  `DVAssetRef`, the `DVAsset` value `dartvel routes` generates, instead of a
  path string, so a renamed or unlisted icon is a compile error rather than an
  empty tray slot. Rewrite `icon: 'assets/tray.png'` as `icon: DVAsset.tray`.

- **Every data model gets public pages unless it opts out.**
  `@DVModel(generatePages:)` now defaults to `true`: each record is served
  at `/<plural-kebab-model>/:<slug|id|first String field>` (`Article` at
  `/articles/hello-world`, `BlogPost` at `/blog-posts/42`), rendered statically
  by `dartvel build web` and listed in the sitemap. **Migration:** add
  `generatePages: false` to every `@DVModel` whose records must not have a
  page; the build log names each model that got one by default. What a page
  shows is decided by the model:
  - A `@DVModel.sensitiveField()`, and the field naming the privacy `subject:`,
    are never on a page, in its head, structured data, crawler text, the static
    build or the sitemap, except on the rendered page for a viewer the model's
    new `viewSensitive` policy admits (`DVPolicyAction.viewSensitive`).
  - A record the model's `view` policy refuses answers 404, exactly as a missing
    or unpublished one, and is not enumerated. Server page data and static
    paths are resolved as nobody.
  - Accounts, sessions, credentials and audit records (read from the model's
    name), rows that are their own privacy subject, tenant-scoped models,
    models with a protected or no `String` key, and models whose route an
    application page already serves get no page unless they say
    `generatePages: true`. An explicit `true` that cannot be honoured
    stops the build.

- **`DV.Cache` is four calls: `get`, `set`, `has` and `delete`.** Everything
  else is a named option on them. Rewrite `remember(key, compute, ...)` and
  `staleWhileRevalidate(...)` as `get(key, compute: compute, ttl: ...,
  tags: ..., staleFor: ...)`; `tag(key, tags)` as `set(key, value,
  tags: tags)`; `revalidateTag(tag)` as `delete(DVCacheTag(tag))`; and
  `clear()` as `delete(DVCache.all)`. `delete(key)` is unchanged: `delete`
  takes one positional target, a `String` key, a `DVCacheTag` or
  `DVCache.all`, as `get`, `set` and `has` take the key, and throws an
  `ArgumentError` naming the type of anything else.
- **The cache's machinery left `DV.Cache`.** `lock`, `purgeExpired`,
  `keysForTag`, `tags`, `configure`, `adapter` and the `global*` helpers are
  the framework's `DVCacheRuntime`, exported from
  `package:dartvel_core/framework.dart`. Work only one process may do is a
  schedule, whose occurrences are claimed once across cron processes.
  `DVCacheLock` and its `release()` are gone.
- **The cache's default store is configuration.** Name it in
  `dartvel.cache` (`store: memory | database | redis | memcached`,
  `url: ${REDIS_URL}`, `prefix:`) and the generated server opens it at
  startup. `DV.Cache.withAdapter(adapter)` switches store in code, and the
  adapters are exported for it; `DVRedisClient` and `DVCacheTags` stay out of
  the generated barrel.
- **A cache adapter implements `delete`**, as `DV.Cache` names it; `remove`
  still works for callers, as a deprecated extension.

### Added

- **Webhook deliveries in CloudEvents or signed the Standard Webhooks way.**
  `dartvel.webhooks.format: cloudevents` sends each delivery as a CloudEvents
  1.0.2 event, structured (`application/cloudevents+json`) or with
  `mode: binary` as `ce-` headers; `signature: standard` signs with
  `webhook-id`, `webhook-timestamp` and `webhook-signature`, verifiable by the
  official standardwebhooks libraries. Dartvel's envelope and signature stay
  the default. `DVCloudEvent.fromHttp` reads either mode on the receiving side
  and `DVStandardWebhookSignature.verify` checks the signature.
- **An AsyncAPI 3.0 document for the webhook events an application sends**,
  generated from its `DVWebhookEvent` declarations and served at
  `/api/asyncapi.json` beside `openapi.json`.

- `DV.Cache.has`, and `DV.Cache` in backend code through `DV` from
  `package:dartvel_core/dv.dart` -- the same cache a page reaches.
- `DV-CACHE-001` to `005`: the build refuses a `dartvel.cache` block it cannot
  honour, and the server refuses to start on a store it cannot open rather than
  giving each instance a cache of its own. A Redis store also carries the
  shared rate limit.

### Fixed

- A read-through `get<List<String>>` against a database, Redis or Memcached
  store is a hit. The value came back as `List<dynamic>`, failed the type
  check, and was recomputed on every call.

Change data capture is declared, not wired. `@DVModel(capture: true)` on a data
model and destinations under `dartvel.capture` in `pubspec.yaml` are all an
application writes; the generated server records every write, delivers it on
the job queue with retries, backfills a new destination, reports lag and takes
erased records out of every copy.

### Breaking

- **The change capture machinery is no longer in `package:dartvel_core/dartvel.dart`.**
  `DVCapture`, `DVCaptureConsumer`, `DVCaptureSink`, `DVWarehouseSink`,
  `DVCapturePrivacyAdapter`, the delivery and backfill jobs and the change and
  batch types moved to `package:dartvel_core/framework.dart`. An application
  that built a log, a consumer or a sink, or called `ensureSchema`,
  `configure`, `consumer`, `deliverAll`, `registerJobs` or `dispatchDelivery`,
  declares its destinations instead:

  ```yaml
  dartvel:
    capture:
      retention: 7d
      destinations:
        warehouse:
          type: database
          connection: WAREHOUSE_URL   # the secret's name, never its value
          models: [Order]
          lagThreshold: 10m
  ```

  `DVCaptureWriteError` stays in the application barrel.
- **`Model.backfillTo(consumer)` is no longer generated.** A destination that
  has never been copied to, or a data model newly added to one, is backfilled
  by the server.

- **An offline data model syncs by itself, and its machinery is no longer
  public.** `Model.offlineStore(database)` and `Model.offlineRemote(database,
  validate:)` are no longer generated, and `DVOfflineStore`, `DVOffline`,
  `DVOfflineRemote`, `DVMutation`, `DVReplayResult`, `DVRemoteOutcome`,
  `DVOfflineClock` and `DVOfflineStorePrivacyAdapter` are no longer exported
  from `package:dartvel_core/dartvel.dart`. A data model declaring
  `@DVModel(offline: ...)` is saved, deleted and read like any other: replace
  a store write with `record.save()`, `pending()` with `record.syncState`, and
  delete the replay call and the server-side remote -- the runtime sends the
  queue and the generated backend applies it. `DVSyncState` and
  `DVOfflineQueueFullError` stay public.

### Added

- **Offline data models work offline with nothing wired up.** `save()` and
  `destroy()` write the device's copy at once and queue the change; reads come
  from the device copy; the queue is sent when the app starts, after each
  write, when `DV.Platform.network` says the server is reachable again, and
  on a backoff after a failed send. The device store is a SQLite file on
  phones, desktops and TVs and IndexedDB in a browser. Signing out sends what
  it can and then empties the store.

### Fixed

- **The generated backend's replay route works against a real database and a
  typed policy.** It created none of its own tables, so the first replay
  failed with a server error; and it asked the model's policy with a map,
  which every policy written against the model refused. It now prepares its
  tables, builds the class your server-side policy takes from the record, and
  answers with its time so a device can correct its clock.

### Breaking

- **The SDK floor is Dart 3.13.0 and Flutter 3.47.0.** Dart 3.13
  is the first release with primary constructors
  (`class Point(final int x, final int y);`), which the `dartvel create`
  scaffold, the samples and generated data models are written with; on Dart
  3.12 they are a compile error. Flutter 3.47.0 is the first stable release
  that ships Dart 3.13.0. Raise `environment: sdk:` to `">=3.13.0 <4.0.0"`
  and upgrade Flutter before taking this release.

### Changed

- **Primary constructors everywhere an application sees Dart.** The
  examples, the docs samples, the READMEs, the site, the model `dartvel db
  pull --local` suggests and the generated models, jobs and functional
  widgets declare their classes as
  `class const _Order({required final String id});`, and a `dartvel create`
  project is on Dart 3.13 so its own classes can be too. The
  generator reads inputs written either way, and old-style inputs generate
  exactly what they did.

## 0.6.2 — 2026-09-26

Documentation only: every README installs the CLI with `dart pub global
activate dartvel_cli` first, then Homebrew, the release binaries,
dev_dependencies and npm. dartvel_shelf is 0.7.2.

## 0.6.1 — 2026-09-26

Every published package declares its platforms in `pubspec.yaml`, so pub.dev
lists Android, iOS, Linux, macOS, Web and Windows instead of inferring them
from platform-specific imports, which listed dartvel_flutter as Linux and
Windows only and dartvel_core as supporting nothing. No code changes.
dartvel_shelf is 0.7.1. On main, `tool/pubspec_platforms_check.dart` now
fails when a published package stops declaring them.

## 0.6.0 — 2026-09-25

Studio grows from a record browser into the place a team runs its application
from — records, published pages, flags, the content workflow and data models of
mounted modules — and the application's own backend takes over sign-in, second
factors and sessions. Underneath, records gained history, retention and
erasure, so privacy requests are something `dartvel privacy` can answer rather
than something a team writes by hand.

dartvel_core, dartvel_flutter, dartvel_cli and dartvel_dev go to 0.6.0,
dartvel_shelf to 0.7.0, dartvel_generator to 1.3.1 (it only accepts the new
core). The package changelogs list every change; the ones below need action.

### Breaking

- **`dartvel publish` is removed.** Store submission is `dartvel deploy --store`.
- **`dartvel build <target> --profile development|profile|release`** is the one
  way to choose the build mode (`release` by default). `--release` and
  `--no-release` are usage errors, and `dartvel build dev-client` is gone: a
  development shell is `dartvel build android --profile development`.
- **A generated model built by hand no longer replaces a stored row.** `save()`
  on a model that was not read throws `DVConflictError` (`DV-HISTORY-001`)
  instead of overwriting; replacing without reading is
  `save(onConflict: DVConflict.lastWriteWins)`.
- **Generated models persist through `DVRecordTable`**, so their tables carry
  versions and can be erased and swept. Regenerate the client.
- **`dartvel init` adds Dartvel to an existing project** and is no longer an
  alias of `create`; `create` refuses to scaffold over a project it did not
  create (`DV-ADOPT-005`).
- **`LocalAuthProvider.signIn` no longer says whether an account exists.** An
  unknown e-mail and a wrong password fail the same way.
- **On Android and iOS the application key lives in the platform keyring**, never
  in a file; a device without one refuses rather than falling back.
- **`DVModelAdmin` checks the model's policy** before it offers New, Edit or
  Delete, and again before it writes.
- **`DV.Auth` signs in through the application's own backend**
  (`/auth/sign-in`, `/auth/sign-up`, `/auth/second-factor`, `/auth/sign-out`).
- **dartvel_shelf's committed library and bindings** no longer carry the HTTP
  client symbols that moved to dartvel_core.

### Binaries

This release was cut while GitHub Actions was unavailable for the repository,
so the self-contained binaries attached to it were built by hand: Linux only.
macOS and Windows binaries are added by re-running the CLI release workflow for
v0.6.0; until then `npm i -g dartvel_dev` works on Linux, and elsewhere
`dart pub global activate dartvel_cli` is not an alternative (see
`npm/dartvel_dev/index.js`), so use a Linux machine or wait for the workflow.

## 0.5.0 — 2026-09-11

Everything that makes a page arrive before it is asked for: the page itself,
its code, its images, and the renderer underneath them. Most of it is
NextFaster's playbook, checked in a real browser rather than assumed -- and the
checks are most of what the rest of this release is, because each one found
something that every unit test had passed.

### Added

- **A link fetches what it points at.** It preloads once it has been on screen
  for 300 ms, or as soon as a pointer reaches it: `DVLinkPreload.visible` is
  the default now, because hover is a desktop trigger and no link on a phone
  ever fired. A mouse follows the link when the button goes down rather than
  when it comes up. On the web it also prefetches the route's prerendered HTML
  -- what a new tab, a reload or a shared link opens -- and the images the page
  opens with, then hands each image to Flutter's cache once the browser has it,
  so it is downloaded once rather than twice.
- **Every page is its own bundle again.** Pages were imported `deferred` and
  their bodies copied into the eager router, so dart2js put them in
  main.dart.js: this site built with three of its four pages having no deferred
  part at all. A page's body now goes in a library only its deferred import
  reaches. The site's build went from one part file to nine, and each
  prerendered page preloads its own in its head, so a page opened directly
  downloads them alongside main.dart.js instead of a round trip after it boots.
  The same lists go into `dartvel_prefetch.json` for links to read.
- **Images in the size they are drawn at.** `dartvel build web` writes every
  declared raster image at each configured width, `DVImageView` asks for the
  one its slot needs on this screen, and a web-server build answers
  `/_dartvel/image` for remote images from hosts you list and no others. A link
  prefetches the variant for the visitor's own pixel ratio, under the same
  cache key the widget will ask for: measured in Chrome, a phone-density screen
  fetched the 640 and a 2x screen the 828, each exactly once.
- **A launch splash on every platform**, from `dartvel.splash`, with nothing to
  install and nothing to run: the web shell and every prerendered page,
  Android's launch theme and its API 31 splash, the iOS storyboard with a
  dark-mode colour, the macOS and Linux views. Windows already waits for the
  first frame. With nothing configured it takes the PWA background colour and
  the project icon.
- **The web server can send a page's shell before its data.**
  `dartvel.web.server.streaming: shell` writes the head, its preloads and the
  splash while the data query is still running, then the title and body when it
  answers -- and the route's own deferred parts are named in that first chunk.
  A guarded route still waits and still answers 401 or 404. `dartvel preview`
  streams through the same code, so preview and production cannot drift.
- **The renderer starts downloading while the page is still being parsed.**
  CanvasKit is 7 MB and nothing asked for it until flutter_bootstrap.js had
  arrived and run. Every page now preconnects to where it lives and preloads
  the variant the Flutter loader will choose, tested condition for condition
  against the loader's own check; in Chrome both files are fetched once.

### Changed

**The `build_runner` code-generation path is retired.** Dartvel generates with
`dart run dartvel_cli:dartvel routes` — or with `dartvel build` and `dartvel
dev`, which generate before they run. If your project has `build_runner` and
`dartvel_generator` in `dev_dependencies` for Dartvel's sake, drop both and run
`dart run dartvel_cli:dartvel routes` instead. Keep `build_runner` only for
another package's builders (`drift_dev`, `json_serializable`,
`flutter_vscode`); `dartvel build` and `dartvel dev` still run it when it is
declared.

`dartvel_generator`'s builders still work and now warn on every build, naming
the command that replaces them. They are removed in `dartvel_generator` 2.0.0.
Nothing breaks today: the builders were left in place because
`auto_apply: dependents` runs them in every project that depends on the
package, and a builder that disappears takes the `router.g.dart` it wrote into
`lib/` with it.

Why: `dartvel routes` writes the whole client — the `dartvel_client` barrel
every page imports, the router, each page's body, functional widgets, models,
backend function clients and config. The builders wrote only part of it, so
they could never generate a client from a clean checkout: with no barrel, the
first page's `@DVPage` cannot be resolved and the build stops. Every project on
that path was really running both generators in sequence, and three bugs lived
in the difference between them — page bodies copied into the eager router,
no link preloading, and function pages built with no data scope.

`dartvel create` no longer scaffolds `build_runner`, and the `basic_app` and
`class_widgets_app` examples — the last two applications on the old path —
now generate with one command.
**Two defaults changed.** Links preload on sight rather than only on hover
(`DVLinkPreload.visible`), and a web build that declares raster images now
writes resized variants of each one -- up to twelve files per image, which an
image-heavy application will notice in its build size. `dartvel.images.widths`
sets the list.

**A route's typed target is lowerCamelCase.** `/next_shift` is
`DVRoutes.nextShift`, because `DVRoutes.next_shift` is a name Dart's own style
lint rejects, and a Flutter project's CI fails on it. The old name is still
generated as a deprecated alias, so code written against it keeps compiling;
it goes in the next minor.

### Fixed

- **Client cron schedules ran twice and never stopped.** The timer was started
  when the router was created, owned by nothing: a second router started a
  second timer, and every widget test that built a router ended with "A Timer
  is still pending" -- eight of the example's own tests, which no job ran.
  Schedules now run while a page is on screen and stop with the last one.
- **Generated code failed the analyzer its users run.** `flutter analyze`
  fails on an info, and three things in generated output produced one: an AI
  tool's schema, the sitemap entries, and route targets named after a page
  directory with an underscore.
- **Every page names itself with a level-1 heading.** A page's app-bar title
  is that heading now, on both the Material and Cupertino shells, and a
  generated home-widget page carries one of its own. Without it `dartvel build
  web`'s own accessibility audit refused every page with a bar -- which is why
  the example application had never produced a web build at all. CI builds it
  now.
- **An image variant is never a bigger download than its source.** Re-encoding
  can undo compression the source already had; when it does, the source's own
  bytes are written at that width.

## 0.4.1 — 2026-09-11

A patch for two faults in 0.4.0, both in versions that live in source rather
than in a pubspec, which the release tooling did not know to move.

The 0.4.0 CLI reported itself as 0.3.2, so `dartvel update` offered 0.4.0 to
machines already running it, for ever. And `dartvel create` had been writing
`^0.2.1` since 0.3.0, so new projects resolved Dartvel 0.2.x and none of the two
releases after it. **If you created a project with 0.3.x or 0.4.0, change
`dartvel_core`, `dartvel_flutter` and `dartvel_cli` to `^0.4.0` in its
pubspec.** Both versions are now moved by `tool/bump_version.dart` and checked
by `tool/check_constraints.dart`, which runs before anything is published.

Headless Chrome, which `dartvel build web` uses to capture what crawlers see,
is now one copy per machine instead of one per project.

## 0.4.0 — 2026-09-10

0.3.0 and 0.3.1 shipped without their own entries here, so this covers
everything since 0.2.1. The version is a minor rather than a patch because
`DVFieldCipher`'s constructor changed and because eight hundred commits of
behaviour changed underneath a number that said 0.3.2.

**Android and web stopped being declarations.** Android went from 10 native
bindings to 36 and web from 16 to 41, counted from source by
`dart tool/binding_coverage.dart` rather than written down -- every
per-platform figure in this repository had been wrong at some point, in both
directions.

**A new gate runs the bindings on a real device.** The emulator job asserts
that registration completed, that every name the capability set advertises has
a handler, that nothing is registered which the set omits, that the safe
bindings invoke, and that text survives a clipboard round trip. It found three
bugs in its first three runs, all of which had shipped in 0.3.1: every haptics
binding threw on API 31 and above, and two manifest permissions were never
written. All three were invisible to the unit suites, which call bindings
directly and accept whatever comes back.

That is the shape of most of this release. `dartvel db migrate` printed
success and executed nothing. Declared middleware reached the generated router
and was dropped. Two of three multi-tenancy strategies produced exactly the
queries the shared strategy produces, so every tenant read every tenant's rows
on the two settings chosen to prevent that. A Dartvel copy on Linux took the
X11 clipboard away from the whole session and made every paste on the machine
hang. `DV.Updates.check()` still throws on every platform, and this release
says so rather than implying otherwise.

**Known and stated:** nothing below the Dart layer on Android has been
executed outside the emulator job, `updates.check`/`apply`/`rollback` are
registered by nothing, and twenty-one specification sections remain partial
with their gaps named in `docs/spec-status.json`.


Two tranches of work. The first filled in provider and adapter implementations
for subsystems that had an API surface but no way to reach a real service. The
second built the subsystems the spec named and nothing stood behind — Studio,
GraphQL, model sync and presence, MCP, the generated admin — and then went
looking for the difference between what the documentation claimed and what a
clean checkout could actually do.

### Added

- **AI providers.** `DV.AI` had only the deterministic `LocalDVAIAdapter`.
  HTTP adapters now exist for Claude (`AnthropicDVAIAdapter`), OpenAI,
  OpenRouter, Gemini and Ollama, covering chat, embeddings, structured output
  and transcription. A capability a provider does not serve throws
  `UnsupportedError` naming it, and a rejected request throws
  `DVAIProviderException` carrying the status and body — neither degrades to an
  empty result.
- **Agents and tool calling.** `runAgent` drives the provider's own tool loop
  (Anthropic `tool_use`, OpenAI `tool_calls`) so the model chooses tools, rather
  than firing every requested tool up front. Tools carry a description and JSON
  Schema via `DV.AI.registerTool(..., description:, parameters:)`. A throwing
  tool is reported back to the model as an error result instead of failing the
  run; a loop that never settles throws after `maxAgentIterations`.
- **SQLite database.** `SqliteDVDatabaseAdapter.memory()` and `.file()` execute
  arbitrary SQL, with WAL and foreign keys on by default for file databases.
  `MemoryDVDatabaseAdapter` understood only four statement shapes.
- **Pluggable cache and durable queues.** `DV.Cache` and `DV.Queues` now run on
  adapters, with `DVDatabaseCacheAdapter` and `DVDatabaseQueueAdapter` able to
  share one SQLite file with the application. Durable jobs need a
  `DVJobPayloadCodec`; dispatching or draining a payload with no registered
  codec throws rather than dropping work.
- **Search backends.** `DVSqliteSearchProvider` (FTS5, word matching and BM25
  ranking), plus `MeilisearchProvider`, `AlgoliaSearchProvider` and
  `OpenSearchProvider`. Paging models differ per service and are translated, so
  callers always see the page they asked for.
- **Mail providers.** `SmtpMailProvider` speaks SMTP over a socket, with
  STARTTLS, `AUTH PLAIN`/`LOGIN` and dot-stuffing. HTTP providers cover Resend,
  SendGrid, Postmark, Mailgun and SES, the last signed with the new
  `DVAwsSigV4`.
- **Push and SMS.** `FirebasePushProvider` (FCM HTTP v1), which flags a stale
  device token as `isUnregisteredToken` so callers prune rather than retry, and
  `TwilioSmsProvider` for the `sms` channel.
- **File storage.** `DV.FileStorage` runs on an adapter, with
  `S3FileStorageAdapter` for S3, Cloudflare R2 and MinIO.
- **Authentication.** `DVPasswordHasher` (PBKDF2-HMAC-SHA256, per-password
  salt, constant-time compare) plus `DVOAuth2Client`, an authorization-code
  client with PKCE and constant-time state validation, with presets for Google,
  GitHub, GitLab, Bitbucket and Microsoft.
- **`DV.Navigation`.** The spec makes it the navigation API, with `go_router` an
  implementation detail behind it, but only `context.navigateToPage(...)`
  existed. `DV.Navigation.to(target)` returns a `VoidCallback` for use in
  handlers, so the generated `createDartvelRouter()` hands the live router to
  `DVNavigation.attach`. Navigating with no router attached throws naming
  `createDartvelRouter()`.
- **`DV.Secrets`.** Only `PUBLIC_`-prefixed variables reach the generated
  `env.g.dart`, so nothing else was readable. Secrets resolve from the process
  environment through a conditional import; a web build resolves nothing and
  says to fetch the value through a backend function, because a secret compiled
  into a browser bundle ships to every visitor.
- **`DV.Tenants`.** `DV.currentTenant` is now genuinely an alias for it.
  Tenants resolve from a subdomain, header, path prefix, query parameter or a
  supplied resolver, and `CommonMiddleware.tenant(require: true)` aborts a
  request that names none rather than serving the default tenant's data. The
  `tenant` middleware name previously passed build validation while resolving
  nothing.
- **`DVImage`.** The spec declares `final DVImage? avatar` on a model; the type
  did not exist. It is a value so models can serialize it, with `DVImageView`
  as the rendering half, and `fromJson` accepts a bare URL string.
- **Platform device namespaces.** `DV.Platform.location`, `.NFC`, `.Camera` and
  the rest now carry the names the spec uses, each with a top-level `DV.X`
  proxy. `DV.Platform.fileStorage` and `.Notifications` return the `DV.*`
  surfaces rather than a parallel platform-local copy.
- **Generated jobs.** `@DVJob` was an annotation nothing read. The generator now
  emits the public payload with `fromJson`/`toJson`, a `dispatch()` carrying the
  annotation's queue, priority, attempts and backoff, and `DVJobQueues`
  constants; codecs and handlers register from `configureDartvelRuntime()`.
  Handlers are `@DVJob.handler()`. Generation fails on a handler for a job no
  `@DVJob` declares and on two handlers for one job.
- **Semantic model pages.** `Page.sync` rendered `Model.Card` — the flat field
  dump a list row uses. Pages now compose as featured image, title, main
  content, then the remaining fields, with `@DVModel.featuredImage()`,
  `.pageTitle()`, `.mainContent()`, `.pageOrder(n)` and `.hideFromPage()` as
  overrides. Main content resolves at render time because the largest text block
  depends on the record, not the schema.
- **`dartvel cache` reaches a persistent cache.** `clear` took only in-process
  tag metadata; it now takes `--database`/`--table`, and `cache purge` drops
  expired entries. Tag output says it reflects the CLI process only.

- **Dartvel Studio.** The WordPress-style admin whose page builder sits between
  a free canvas and a page editor, manipulating real widgets rather than a
  canvas facsimile. `DVPageDocument` is the serializable widget tree;
  `DVPageDocumentEditor` is the four operations every builder gesture reduces
  to — insert, remove, move (which refuses a drop into the node's own subtree),
  update. `DVPageDocumentRenderer` instantiates the actual `DVBox`/`DVText`/
  `DVImageView` widgets identically in-editor and in-app, with bound actions
  driving `DV.Navigation`, and `DVPageStore` persists through `DV.Database` —
  saving is publishing, page content is data. The running app serves stored
  pages and reloads them on save, a stored document overrides the compiled page
  rather than the reverse, and pages ship through OTA as versioned bundles.
  Visual backend workflows follow the same shape: a runner, a store, code
  export, and a canvas where steps drag into condition branches with undo/redo.
- **GraphQL.** The spec lists it among the generated APIs and nothing existed.
  This is the executable subset a generated API needs, not a general server
  library: operations, selection sets, arguments, variables, aliases, and named
  plus inline fragments, served at `/graphql`. Error semantics follow the spec —
  a request-level failure returns only errors, while a field-level failure nulls
  that field and appends a named error, so one bad resolver does not take down
  the response. Directives and subscriptions error rather than silently
  no-oping. Models generate their own schema and resolvers, and introspection
  answers `__schema`, `__type` and `__typename`.
- **Model sync, persistence and presence.** The Model Sync and Presence section
  had nothing behind it: no change delivery, and generated models had no `save`,
  `find`, `all`, `watch` or `sync`. `DVModelSync` is the hub the spec's rules
  demand — typed per-model change streams with tenant filtering and policy
  checks applied before delivery rather than in the UI, and a transport seam so
  arriving envelopes re-enter the local streams and remote changes look exactly
  like local ones. `DVPresence` keys channel membership on authenticated
  identity rather than connection, tenant-scoped, expiring on silence because a
  crashed client never sends a departure. Deliberately not a realtime facade;
  the spec forbids one.
- **Generated admin surfaces.** `Model.Admin()` is one call rather than a
  generated screen — the model already knows how to list, save, delete and blank
  itself, so `DVModelAdmin` is the screen around those. Beyond model CRUD: a
  queue and job dashboard with retry and single-job discard, cache/tag and
  route/page explorers showing real state, and outbox, policy/sync, entitlements
  and events surfaces. The admin opens the Studio.
- **MCP, both directions.** `DVMcpServer` serves Dartvel's registered AI tools
  to an MCP client and `DVMcpClient` consumes an external server, with
  `adoptTools()` registering the peer's tools into the same registry so an agent
  run calls a remote tool exactly like a local one. Both speak JSON-RPC 2.0 over
  a transport seam, with a newline-delimited implementation for stdio. The tools
  served are exactly the ones `DV.AI.registerTool` knows about, so a client and
  Dartvel's own agent runs see one surface rather than two registries that
  drift.
- **Databases.** PostgreSQL and MySQL/MariaDB adapters speaking their wire
  protocols directly.
- **Cache and queues.** A Redis adapter with real compare-and-set locks, a
  Memcached adapter, and a Redis-backed durable queue. Cache gained locks,
  stampede protection, stale-while-revalidate, tenant-aware keys and the
  permissioned global helpers.
- **PostgreSQL full-text search.** The index lives in the database rather than a
  separate service: one datastore to operate, and results that cannot go stale
  relative to the rows they came from. Ranking uses `ts_rank` rather than table
  order, and stemming means "learn" finds "learning" — pinned by a test, since
  that is the behaviour a `LIKE` cannot reproduce.
- **Magic links and one-time passcodes.** Two of the four auth providers the
  spec listed with nothing behind them, both the same primitive: a secret issued
  to a channel the user controls, redeemable once, within a window. Only the
  hash is stored, so a dump of the token table does not let anyone sign in, and
  comparison is constant time so a timing difference cannot reveal how much of a
  code was right.
- **Web Push.** `DVNotificationChannel.webPush` was an enum value with nothing
  behind it. A browser subscription cannot be posted to like a device token —
  the push service is untrusted infrastructure, so RFC 8291 encrypts the payload
  end to end against a key only the subscribing user agent holds, and an
  unencrypted body is a protocol error rather than a degraded send. VAPID
  application-server identification ships alongside it.
- **Linux native bindings.** The first native bindings that actually do
  something. Every `DV.Platform` API had thrown "not registered" since the
  bridge existed; eight names now work on Linux desktop through direct libX11,
  libgtk-3 and GDBus calls — `dart:ffi`, not platform channels, per the spec —
  covering clipboard, screen geometry, desktop notifications and window control.
  A binding that cannot be implemented is left unregistered so it still throws
  rather than returning a plausible lie.
- **OpenAPI.** Documents generated for backend functions and served.
- **Middleware.** The `csrf`, `idempotency`, `locale`, `featureFlags` and
  `maintenance` built-ins, which previously passed build validation while doing
  nothing.
- **`context.computed`.** Computed values that stay reactive to their source
  signals, plus a fix for same-type signal collision.
- **SEO and OTA.** Structured data emission, and OTA version gates.
- **New build targets.** `chrome-extension` and `firefox-extension` produce
  loadable MV3 bundles from web output plus a generated manifest and background
  script. `fuchsia` returned as a target on a Dartvel-forked embedder that
  packages an arbitrary Flutter app. `tvos` moved onto the community
  `flutter-tvos` embedder — see *Fixed* for why that matters.
- **Platform scaffold generation.** `dartvel build` generates the platform
  directory an embedder refuses to build without (`tizen/`, `elinux/`, `webos/`,
  `tvos/`) through the vendor's own `create`, rather than failing with a manual
  step. A scaffold that fails partway is removed rather than left to satisfy the
  next run's existence check.
- **Streaming HTTP transport.** `dvStreamHttpRequest` yields a body as it
  arrives and keeps the client open until it ends; `DVHttpResponse.data`
  decodes JSON, returning text when the body is not JSON and null when empty.
- **Page bundles reach installed apps.** `DV.Updates.applyPages(from:)` fetches
  a Studio bundle and applies it, returning a typed `DVPageUpdateResult` rather
  than a bool, because the interesting outcomes are not success and failure: a
  redelivered patch is inert on purpose, a version-locked device declines on
  purpose, and a source with nothing to serve is not an error. It deliberately
  avoids `DVNativeBridge` — page bundles are data, not code, so they need no
  Shorebird patch and no store review. The bundle machinery and the override
  machinery were each already tested; nothing had joined them.
- **The page builder's styling vocabulary.** The renderer honoured two of the
  twenty-one properties `DVModifier` offers and the inspector exposed one of
  those two, so `padding` was applied by the platform with no control able to
  set it. Both now read one `dvStudioProperties` list carrying each property's
  name, how it is edited, and the closure that applies it, which makes the
  drift structurally impossible rather than merely repaired. Twelve controls:
  fontSize, letterSpacing, padding, margin, width, height, rounded, color,
  backgroundColor, fontWeight, align and card. Colours are read from both the
  `0xAARRGGBB` integer the `@DVPage` annotation uses and the `#RRGGBB` string a
  web colour input produces; an unreadable value is ignored rather than guessed
  at, so a typo renders unstyled instead of black.
- **Encrypted model fields.** `@DVModel.sensitiveField(encrypted: true)` used to
  be read by nothing, then refused outright, because there was no server-side
  key to wire it to. `DVFieldCipher` is AES-256-GCM over a keyring read from
  `DARTVEL_FIELD_KEYS` in the server process environment — the key can live
  nowhere the generator reaches, since generated model code is compiled into the
  application bundle too. The generator seals the value before it becomes a
  bound parameter and opens it in `_fromRow`, so the plaintext is never in a
  statement a driver might log; with no keyring the field raises rather than
  falling back to plaintext. The model and column names are authenticated with
  the value, so a ciphertext moved to another column will not open. The ring
  holds several keys, newest first, so rotation does not have to rewrite every
  row before the new key takes over. Refused at generation time: a non-String
  field, and the field generated lookups use, where a randomized ciphertext
  would make `find()` miss and `save()` duplicate the row.
- **`docs/spec-status.json` and its checker.** Implementation status per spec
  section, with two independent labels — `stability` (Draft/Contract) and
  `status` (Designed/Partial/Shipped) — because a frozen contract that is
  deliberately unbuilt is the scope rule working, not a gap. A Partial or
  Shipped entry must cite evidence that exists and Partial must say what is
  absent; `dart run tool/spec_status_check.dart` enforces both and runs in CI.
  It replaces the status paragraph that had been copied across seven agent rule
  files, rather than becoming an eighth copy.

### Fixed

- **Local auth accepted any password.** `LocalAuthProvider.signIn` and
  `DVLocalAuthProvider.signInWithEmailAndPassword` returned a user for any
  e-mail with any password and never stored the password at sign-up. Both now
  keep salted hashes and reject an unknown account or a wrong password. They
  remain development and test adapters.
- **Shipped features were unreachable from applications.** `dartvel_flutter`
  re-exports core through a `show` list, and `DVDatabaseQueueAdapter`,
  `DVJobPayloadCodec(s)`, `LocalAuthProvider` and `AuthProvider` were missing
  from it — the durable-queue feature was unusable despite passing its own
  tests. The focused entrypoints (`package:dartvel/dartvel_ai.dart` and
  siblings) exported only their facade, so no adapter could be passed to
  `configure`. Both surfaces now have tests that import the way an application
  does and fail to compile when a symbol is missing.
- **Sensitive fields reached generated exports.** `@DVModel.sensitiveField()` is
  specified as excluded from generated tables, but CSV and Excel emitted a
  column per field and the JSON/NDJSON exports called `toJson()` rather than
  `toPublicJson()` — `Account.Export.csv(accounts)` produced a file containing
  every tax number. Sensitive columns now require
  `DVExportOptions(includeSensitiveFields: true)`.
- **Sensitive fields reached generated forms.** `showInForms` defaults to false,
  but the generator read only the annotated field's name and never its
  arguments, so every sensitive field got a form getter.
- **A source directory was never committed, so no clean clone could build.**
  `.gitignore`'s bare `build/` matches at every depth, and
  `packages/dartvel_cli/lib/src/build/` is a source directory that happens to be
  named build. Its only file existed solely as an untracked file on the machine
  that wrote it — `git log --all` on the path is empty. Because the import sits
  at the top of `build_command.dart`, ahead of any platform dispatch, *every*
  `dartvel build <target>` failed to compile from a fresh checkout. The ignore
  rule now carves out `lib/` trees, and the file is rebuilt against the test
  that did survive.
- **`dartvel build tvos` built an iPhone app.** The CLI mapped `tvos` onto the
  iOS toolchain and ran `flutter build ios --no-codesign`, so the platform
  matrix reported a green tvOS job for an artifact that was not a tvOS app.
  tvOS now runs through the `flutter-tvos` embedder, which carries its own
  Flutter SDK and origin-signed engine artifacts.
- **A model-less application generated a client that did not compile.** The
  generated runtime calls `registerDartvelModels()` unconditionally, but an
  application with no `@DVModel` inputs got a bare `library` stub — the function
  was discarded with the rest of the buffer. Two of the three example apps were
  broken.
- **The native-asset hook built for the host, not the target.** A macOS
  universal build invokes the hook once per architecture and `lipo`s the
  results, so answering both requests with a host-arch dylib failed the link
  with "have the same architectures". The triple now comes from the requested
  target OS and architecture.
- **The same hook could block forever.** Because a universal build runs it twice
  concurrently, both invocations contended on one `~/.rustup` lock, and the hook
  prints nothing while blocked — a build went silent for five hours and
  fifty-six minutes before CI's own cap killed it. Nothing in the hook can wait
  indefinitely now.
- **Toolchain installed, toolchain not found.** Auto-install extends the PATH
  handed to child processes, but the scaffold step did not receive that
  environment, so the availability check resolved an embedder that the very next
  line could not execute.
- **`dartvel doctor` could not answer for three buildable targets.** The
  allowlist was a hand-written literal that rejected `tvos` outright and made
  the browser-extension arms of the check unreachable. It is now derived from
  the build command's own target sets.
- **The generated client depended on a package nothing declared.** It imported
  `dio`, which meant every Dartvel application depended on a third-party HTTP
  package whether it wanted to or not — and until `dartvel_core` declared it,
  none of them compiled. Requests and SSE streams now go through Dartvel's own
  transport.
- **Entitlements were keyed by `hashCode`, so customers shared them.**
- **`DVForm` threw away every edit it collected**, and form fields drew their
  value as a placeholder.
- **Generated models could not survive a JSON round trip**, and the generated
  client did not compile for common field types.
- **Routes starting with an underscore generated private targets.**
- **The generated admin pages called a modifier that never existed.**
- **The `dartvel_shelf` native build was broken** and streaming responses did
  not work.
- **The Studio inspector overflowed once it had more than four fields.** An
  unbounded label overflowed its row, and the inspector had no bounded height
  to scroll within. Labels are now flexible with accepted values on their own
  hint line, and the three editor panes share the height the toolbar leaves.

### Changed — breaking

- `DV.Cache.revalidateTag` returns `Future<Set<String>>`; it now removes
  entries through the configured adapter.
- `DV.Test.fakeStorage()` returns a `DVMemoryFileStorageAdapter` rather than the
  raw `Map`, and a missing object throws `DVFileStorageException` rather than
  `StateError`.
- `LocalAuthProvider` requires an account to exist before sign-in and raises the
  minimum password length to 8; failures are `AuthException` carrying an
  `AuthFailure`.

### Not implemented

Recorded so the gaps are visible rather than assumed, and corrected as things
ship — an earlier revision of this list went stale and claimed Postgres, MySQL,
Redis, Memcached, PostgreSQL full-text search, Web Push, magic links and OTP
were missing weeks after they landed.

Still absent: MongoDB, Turso, ClickHouse and BigQuery databases; SQS, Pub/Sub,
RabbitMQ and Kafka queues; Azure Blob and Google Cloud Storage; APNS, which
needs HTTP/2; LDAP and SAML; GraphQL directives and subscriptions, which error
rather than silently no-op.

Partial: the `DV.Platform` device APIs. Eight binding names work on Linux
desktop over `dart:ffi`; the other 35 remain unregistered there, and all 43 are
unimplemented on Android, iOS, macOS, Windows and web. An unregistered binding
throws rather than returning a plausible value.

### Verified

Suites, on Linux x64 with Flutter 3.44.5 / Dart 3.12.2:

- `packages/dartvel_core`: 496 passing (6 skipped, needing memcached).
- `packages/dartvel_cli`: 236 passing.
- `packages/dartvel_flutter`: 191 passing.
- `packages/dartvel`, `packages/dartvel_generator`, `packages/dartvel_shelf`:
  4, 2 and 5 passing.
- `examples/`: 16, 1 and 1 passing across the three apps.

Builds, run and inspected rather than inferred:

- `web`, including the Wasm dry run, which is the real check — it fails on
  `dart:ffi` and `dart:io` reachability that plain JS compilation tolerates.
- `linux`, verified by **running** it: the release binary ran headless under
  Xvfb with the hook-built `libdartvel_shelf.so` bundled, and a screenshot
  showed the UI with `DV.Platform` reporting `linux`/`desktop` and signals live.
- `chrome-extension` and `firefox-extension`, with the two manifests confirmed
  to differ rather than one being a copy of the other — Firefox refuses a
  manifest declaring `service_worker`, so a shared one would silently not load.
- `ios`, on a macOS runner: `Runner.app`, 15.4 MB.

`macos` reached Xcode and failed in `lipo`; the fix is in but unverified.
`windows` and `tvos` remain unproven. `sony-elinux` and `webos` are blocked by
Dart version floors in their vendor embedders. See `docs/build-targets.md`,
which records the evidence per target and what each one actually hit.

## 0.2.1 — 2026-07-29

Packages at 0.2.1: `dartvel`, `dartvel_core`, `dartvel_flutter`, `dartvel_cli`.

### Fixed

- Generated private `@DVPage` expression bodies now compile when they reference
  generated client APIs and public source support symbols.
- The Dartvel example app no longer routes through public widget helper
  functions for generated page inputs.
- `dartvel --version` reports the active CLI package version instead of a stale
  fallback.
- CLI `db`, `ai`, `deploy`, plugin, and form generation commands now fail
  honestly or produce concrete artifacts instead of placeholder success output.

### Verified

- `packages/dartvel_cli`: `dart analyze .`, focused generator/version tests.
- `packages/dartvel_generator`: `dart analyze .`, `dart test`.
- `examples/dartvel_example`: `flutter analyze`, `flutter test`,
  `flutter build web`.

## 0.2.0 — 2026-07-26

Packages at 0.2.0: `dartvel`, `dartvel_core`, `dartvel_flutter`, `dartvel_cli`.

### Added

- **Lifecycle signals.** `DV.lifecycle.app` / `.build` and
  `context.lifecycle.page` / `.request` / `.transaction`, as read-only enum
  signals. The framework owns transitions; application code observes them. A
  failing observer cannot break a transition for others.
- **Modules.** `DV.Modules.<id>` registry with per-module lifecycle, immutable
  parent-supplied config, and `resolve()` so module code never hard-codes its
  mount point.
- **Reversible transactions.** `DV.transaction(...)` with
  `context.afterCommit(...)` for irreversible effects and
  `context.compensate(...)` for external effects Dartvel cannot reverse.
  Compensations run in reverse registration order; a failing compensation does
  not stop the rest, and `DVCompensationException` carries the original cause
  alongside rollback failures. Nested calls join the active transaction unless
  `isolated: true`.
- **`@DVStaticPaths()`** is now discovered during generation and emitted to
  `dartvel_client/static_paths.g.dart`, so parameterized routes can be
  statically generated.
- **Toolchain preflight for `dartvel build`.** Checks host support, then
  required tooling, before doing any generation work. Prompts interactively,
  installs unattended under CI so a pipeline cannot hang, and honours
  `--auto-install` / `--no-auto-install`. Tools installed mid-run are added to
  the `PATH` handed to child processes.
- **Embedded and television build targets:** `tizen` (alias `tpk`),
  `sony-elinux` (plus `-iso` / `-img`), and `webos`, each driven by the
  vendor's Flutter embedder through a Dartvel-maintained fork.
- **`@DVModel.sensitiveField()`** redaction: excluded from `toPublicJson()`,
  generated cards, search, logs and AI context, while `toJson()` stays complete
  for persistence.
- `DV.baseUrl` / `DV.api(...)` for application code.
- `DV.currentTenant` is now dynamic, with context scoping and `withTenant`.
- GitHub Actions matrix for the Windows/macOS/iOS/tvOS targets that cannot be
  built on a Linux development machine.

### Changed

- **Breaking:** model-scoped annotations now live under `DVModel`:
  `@DVSensitiveModelField()` → `@DVModel.sensitiveField()` and
  `@DVSearchable()` → `@DVModel.searchableField()`. The old names remain as
  `@Deprecated` aliases and both spellings still generate.
- **Breaking:** `DVBox.wrapLine` is the canonical wrap layout; `DVBox.wrap`
  remains a compatibility alias.
- `go_router` is named as the generated router's engine.
- The licence is now unambiguously proprietary. The previous file declared the
  work private above a fully commented-out MIT grant.

### Fixed

- `dartvel build <platform>` honours the positional argument. It was read only
  from `-p/--platform` (default `all`), so every documented positional form was
  silently ignored and built every platform.
- Desktop targets are no longer claimed to cross-compile. `dartvel build
  windows` reported itself available on Linux and hard-failed instead of
  skipping; Flutter has no desktop cross-compilation.
- Tizen TPKs contain the Flutter payload. Native builds produced a ~15KB
  package holding only the compiled runner — installable, but inert — because
  `tizen package -e` reports success without injecting the payload on Tizen SDK
  CLI 10.x. Fixed in the fork; verified 15KB → 9.3MB.

### Known gaps

- `Model.Page` data-mode rendering (`.async` / `.signal` / `.fromId`) and
  `@DVModel(generatePages: true)` are **not** implemented. The
  `DVModelPageDataMode` enum and both annotation parameters are accepted and
  surfaced as generated metadata, but no generator acts on them.
- `sony-elinux` cannot build a Dartvel app: the embedder's newest Flutter ships
  Dart 3.7.2, below the ≥3.9 floor required by `dartvel_shelf`'s native-asset
  build hook.
- `webos` builds are not yet demonstrated.
- `windows`, `macos`, `ios` and `tvos` are unverified pending a CI run.

See [docs/build-targets.md](docs/build-targets.md) for per-target evidence and
the *Alpha status* section of [README.md](README.md) for what is implemented.

## v0.1 — 2025-08-28

Initial pre-release of dartvel.

Packages at 0.1.0:
- dartvel_core
- dartvel_flutter
- dartvel_cli
- dartvel_shelf

## Unreleased

- **Studio's records list: a page at a time, sorted, searched, filtered, and several deleted at once.** Studio read every record of a model in one reply and searched them in the browser, with no sort, filter or paging and no way to delete more than one record. The Data screen now shows 50 records a page with where they are in the whole (`1–50 of 120`); each column header sorts by it and a screen reader is told which way; the search and a filter by a field's value are answered by the server; a box on each row and one in the header choose records, and Delete asks before deleting them. The list is in the address (`/__studio/data/User?sort=name&order=desc&filter=tier:paid&q=ada&page=2`), so a filtered list is a link and Back undoes a sort. The records API takes `q`, `filter`, `sort`/`order` and `offset`/`limit` (at most 500) and answers `total`; `POST .../records/delete` deletes several, each checked as one delete is. A sensitive field is never searched, sorted or filtered by.

- **Fix: a server whose database is down at start starts again.** Reading module state (since 3.50.9's module switching) stopped it with the database's error. The modules now come up as their declarations say, `DV.Modules.stateProblem` and a warning say why, and the state is read again on the next start; a change someone asks for while the database is down still reports that it was not kept.

- **Fix: a backend with no database starts again.** Since the module state store (#455) the generated server read `dartvel_module_state` from a database that did not exist and stopped with "DV.Database has no configured adapter". With no database, module state is kept in memory for the run, and a warning says it is lost on restart.

- Page and backend-function annotations accept ordered typed `middleware:` lists. `@DVUseMiddleware` remains a deprecated alias; conventions diagnostics point to the field.
- `dartvel doctor --conventions` checks application entry, Flutter widget classes/builders, legacy middleware, manual backend serialization, root pages, scripts and private host documentation. Builds warn by default; `--strict` refuses violations.
