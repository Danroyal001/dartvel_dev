# Studio parity: Figma, Webflow, Bubble, Power Apps

**What this file is.** A feature-by-feature comparison of Dartvel Studio against the four
tools it is measured by, with the evidence for every verdict. It exists because the honest
answer to "how far along is Studio?" is a list, not a sentence.

**How to read a verdict.**

| Verdict | Meaning |
| --- | --- |
| **Done** | Usable today in free Studio, from a browser, on a build from this repository. The evidence names the file that carries it. |
| **Partial** | Something real exists and something real is missing. The missing half is named in the same row. |
| **Missing** | Nothing. No file, no screen, no partial. |

"Partial" is the common verdict on purpose. A row that reads Done means somebody can do
the thing, not that it works the way the tool it is compared to does it.

**Evidence.** Every row names a Dart source file under `packages/`, or a screenshot under
`docs/studio/`. A row with no file is a row that is not built. Claims here are checked
against the source, not against a demo, and a screenshot is only evidence for the screen
it shows.

**What "free Studio" means.** Studio is free: it ships in
every `web-server` binary with no cloud account. Features marked *Pro* are not in this
repository and are not counted as Done anywhere below.

**Scope.** Free Studio as served by `dartvel build web-server`. Not counted: Studio Pro
(Figma import, team review transport, enterprise SSO), and the in-application
`dartvel admin generate` build, which mounts the same sections without the server and is
deprecated (removed after 3.53): its outbox, policy and telemetry views are now the Outbox,
Policies and Entitlements screens below.

---

## The honest summary

Free Studio today is **a page builder that draws the real page**, plus a **data and
backend surface for the project**, plus **access control for people who may use it**. It
is not a design tool, it is not a visual site builder in the Webflow sense, and it is not
an application platform in the Bubble or Power Apps sense.

Concretely, the four biggest gaps against these tools:

1. **No visual design primitives** the way Figma has them: no hugging/filling auto-layout rules or linked-edge presets, no constraint solver, no components with typed
   variants and properties bound to a component set, no prototyping links, no design
   tokens or styleguide management, no Figma import.
2. **No responsive design surface**: breakpoints exist in the document model and a device
   switcher changes the artboard width, but there are no breakpoint rails, no per-breakpoint
   container behaviour, and no way to see two widths side by side.
3. **No collaboration**: no presence, no cursors, no comments on a canvas, no live
   multiplayer. The review workflow exists (draft, review, approved, scheduled, published)
   but it is a state machine, not a conversation.
4. **No no-code logic surface that is not code-shaped**: workflows are built from steps
   (that part is real), but there is no visual condition builder over page data, no
   reusable rules library, no scheduled triggers UI beyond a publish slot.

The pages Studio builds are **Dartvel pages**, which is a deliberate difference and not a
gap: what comes out is a real Flutter widget tree, runs on every platform Dartvel targets,
and is readable and editable as source. The cost is that Studio cannot offer anything the
Dartvel widget set does not already have.

Two foundations have improved. Studio used to be a second Flutter application,
served as files under the mount, with no URL for any screen but the mount itself and an
empty `<body>` the app painted over. It is now routes of the application, on the same render
path as every public page, each with its own address and a document behind it, described in
[A URL for every screen](#a-url-for-every-screen-and-what-it-is-read-by).

And Studio's own controls used to be pictures of controls: a `GestureDetector` around a
`Container`, which a mouse can press and nothing else — Tab skipped every button, Enter and
Space did nothing, and a screen reader heard the words on a control without ever being told
it was one. Shared controls now carry keyboard and semantic behaviour
(`DVStudioIconButton`, `DVStudioControl`, `DVStudioSwitch`). Coverage of those widgets
and the main screens does not prove every editor, dialog or setup step accessible.
Full accessibility remains **Partial** until those flows are verified too.

---

## Against Figma

| Figma feature | Studio | Evidence |
| --- | --- | --- |
| Visual canvas with direct manipulation | **Done** | `packages/dartvel_flutter/lib/src/studio/studio_editor.dart`, `studio_screen.dart:1887` (workspace, artboard, viewport controls at `:2431`) |
| Drag from a palette into the canvas | **Partial** — insert by tapping a palette entry or the command palette; there is no drag-and-drop gesture | `studio_screen.dart` `_leftColumn` `:2228`; `studio_operations.dart` `dvStudioShortcuts` |
| Layer tree with nesting, rename, reorder | **Done** | `studio_screen.dart` layers panel, `studio_editor.dart` node tree helpers |
| Select on canvas, edit properties in an inspector | **Done** | `studio_screen.dart` right pane `_paneBar` `:2002`, formula bar `studio_formula_bar.dart` |
| Undo / redo | **Done** | `studio_editor.dart:24` (`_undo`/`_redo`), `:265` `undo()`, `:274` `redo()` |
| Multiplayer cursors and presence | **Missing** | no presence code in `packages/dartvel_flutter/lib/src/studio/` |
| Comments and pins on the canvas | **Missing** | no comment or pin model in the editor |
| Components / libraries with instances | **Done** — components with props, `Ctrl+Alt+K` to make one from a selection | `studio_components.dart`, `studio_components_section.dart`, screenshot `docs/studio/nocode/components.png` |
| Component variants (boolean, enum, instance-swap properties) | **Missing** — props exist, variant sets do not | `studio_components.dart:47` `DVStudioComponentProp` (text, picture, colour, action only) |
| Auto layout (Figma's own algorithm, per-side padding/gap, wrap, alignment matrix) | **Partial** — Flutter's flex/grid/wrap/stack layouts with padding, gap, alignment, aspect ratio, on a per-node property chain; Figma-style *auto*-sizing and hugging/filling rules are not modelled | `packages/dartvel_flutter/lib/src/studio/page_document.dart:1424` `dvStudioLayouts`, `dvStudioNodeProperties` |
| Constraints (left/right, scale, centre) | **Missing** — no constraint fields in the node property map | `page_document.dart` node properties |
| Styles, stylesheets, styleguide, design tokens | **Missing** — no style table in the document model | `page_document.dart` |
| Grid and layout views, section/frame containers | **Partial** — a `grid` layout and a `wrap` exist as node layouts; no layout-grid, no section container, no component set | `page_document.dart:1424` |
| Responsive design (breakpoint rails, per-breakpoint overrides) | **Partial** — `DVBreakpoint` values `mobile/tablet/desktop/wide` with per-node property overrides exist and export to Dart; the editor has a device switcher (Desktop 1280, Tablet 834, Phone 390), not breakpoint rails | `packages/dartvel_flutter/lib/dartvel_flutter.dart:5058` `DVBreakpoint`, `studio_screen.dart:469` `_DVStudioDevice`, `page_document.dart:71` |
| Prototype flows, smart animate, overlays | **Missing** — a node action can navigate (`action.type == 'navigate'`, `page_document.dart:581`), which is a link, not a prototype | `page_document.dart:174`, `:581` |
| Interactions and animations | **Missing** | no animation fields in the node model |
| Vector editing, pen tool, booleans | **Missing** | no vector node type; the palette has Text, Image, Button, Spacer, Divider (`page_document.dart:890` `dvStudioLeafTypes`) |
| Placeholder images, unsplash, assets panel | **Partial** — the Media screen (`<mount>/media`) is the assets panel: upload, search, alt text, copy link and delete over `DV.FileStorage`, each file at `<mount>/media/<key>`; the image node's inspector has "Choose from Media", which sets the picture to the file's public address and its alt text. There is no stock or placeholder-image library (Unsplash) | `studio_media.dart` (`DVStudioMediaSection`, `dvStudioPickMedia`), `studio_editor.dart` (`src` control), `packages/dartvel_core/lib/src/admin/studio_media.dart` |
| Export to code | **Done** — every node type carries `source`, and a page exports as a `@DVPage` Dart file | `page_document.dart:890` (`source:` on each leaf), `studio_editor.dart` export |
| Import from Figma | **Missing in free Studio** (Studio Pro) | not in this repository |
| Dev mode / inspect a live page | **Partial** — the captured structure of a compiled page is opened in the editor (`studio_structure`), which is a tree, not Figma's inspect mode | `packages/dartvel_core/lib/src/admin/studio_site.dart:170` `dvStudioPageContentIn` |
| Version history and restore | **Done** — numbered versions, compare, restore | `studio_review.dart`, screenshot list in `dartvel capture studio` gallery |

## Against Webflow

| Webflow feature | Studio | Evidence |
| --- | --- | --- |
| Visual site builder with boxes | **Done** | `studio_editor.dart`, `page_document.dart:1424` |
| Box model: margin, padding, sizing, per-side borders, radius | **Partial** — padding, gap, alignment, sizing, radius, background, border sides are in the node property chain (`page_document.dart:1444` border sides); numeric per-side padding and margin fields are now present; linked-edge presets and the broader box-model design surface remain partial | `page_document.dart` node properties, `studio_formula.dart` |
| Flexbox and Grid | **Done** — row, column, wrap, grid, stack as node layouts, exported as Flutter layouts | `page_document.dart:1424` |
| Breakpoints and responsive design mode | **Partial** — device switcher and per-node breakpoint overrides, but no breakpoint rails, no separate breakpoint canvases, no element-visibility-per-breakpoint UI | `studio_screen.dart:469`, `dartvel_flutter.dart:5058` |
| Reusable components (symbols) with fields | **Done** — components with props and an Insert panel | `studio_components_section.dart`, screenshot `docs/studio/nocode/insert-panel-components.png` |
| CMS: collections bound to page lists | **Partial** — data models and records exist (`DVStudioModelsSection`, records through the API), and the formula bar completes model fields, but a page cannot be bound to a collection as a repeater/list from Studio | `studio_server.dart:975` `dvStudioDataSection`, `studio_formula.dart:425` |
| Blog (Webflow CMS blog template: posts, categories, RSS) | **Partial** — `dartvel add blog` mounts a blog module: posts with category, tags, author, drafts and scheduled publishing, a page per post, category, tag and author (server-rendered first, app theme), RSS and Atom, live posts in the site's own sitemap. Posts go through the content workflow in Studio's Data screen: draft, review by someone else, publish or schedule, with version history. Posts are written in Studio's Data screen as `BlogPost` records, which is a plain record form: no rich-text editor, no visual editing of the post template, and the body is paragraphs of plain text | `modules/dartvel_blog/`, `packages/dartvel_core/lib/src/web/mounted_page_data.dart` |
| Photo galleries (Webflow's CMS gallery and lightbox, Bubble's image repeating group) | **Partial** — `dartvel add gallery` gives albums and photos edited in Studio's Data screen, with an album list, a responsive album grid (1 to 4 columns), all server-rendered first with sized `<img>` pictures. Each photo's own page is a full-screen lightbox (arrow keys, swipe, Escape, focus kept and returned, screen-reader labels) so every photo keeps its URL. Studio uploads are resized by the server: the no-JS `<img>` carries `srcset`/`sizes` and the app fetches the width its slot needs; picking from Media fills width and height. Photos and albums are dragged into order in the Data table (`@DVModel.sortOrder()`, keyboard and screen reader too). Missing against Webflow and Bubble: zoom, slideshow/autoplay, AVIF/WebP for JPEG uploads, and placing a gallery inside a page built on the canvas | `modules/dartvel_gallery/lib/src/widgets.dart` (`GalleryLightbox`), `packages/dartvel_core/lib/src/media/image_variants.dart` (`srcset`, `media`), `packages/dartvel_shelf/lib/src/image_endpoint.dart`, `packages/dartvel_flutter/lib/src/admin/data_table.dart` (`DVDataReorder`) |
| Interactions and animations | **Missing** | no animation model in the document |
| Interactions: scroll-triggered effects | **Missing** | — |
| SEO per page | **Partial** — a Studio page carries a route and a title, and the title becomes the route's title and its `<title>` (`page_document.dart:363` `DVPageDocument`). There is **no description, no social image, no SEO panel with a preview**, and no robots or sitemap UI in Studio; the framework's `DVRoutePage` carries all of them (`packages/dartvel_core/lib/src/web/route_page.dart:132`), but nothing in Studio sets them for a page a person built | `page_document.dart:363`, `route_page.dart:132` |
| Hosting and publishing | **Done, and different** — Studio publishes into *your own* web-server binary; there is no Dartvel-hosted site. Deploy is in the editor toolbar with a platform menu | `studio_screen.dart` `_actions` `:2499`, `studio_server.dart` |
| 301 redirects (site settings) | **Partial** — the Redirects screen (`<mount>/redirects`, one redirect at `<mount>/redirects/<old address>`) adds, changes and removes redirects kept in the database and answered with no rebuild: moved for good (301), moved for now (302), 307, 308 and gone (410), a note, visit counts, CSV import and export, "where does this address end up?", and refusal of loops and of Studio's own addresses. `dartvel.redirects` entries show read-only, and a stored one wins for the same address. Missing against Webflow: **wildcard and pattern redirects** (`/blog/(.*)` to `/news/%1`); every redirect here names one exact address | `studio_redirects.dart` (core: store, cache, checks; flutter: `DVStudioRedirectsSection`), `studio_api.dart` `_redirectsAt`, `ssr_helper.dart` |
| Custom code (embeds, before/after) | **Partial** — site-wide head, body-start and body-end code (Webflow's "custom code" in site settings) is the Platforms screen, saved to `dartvel.platforms.web.document`; a page made in Studio exports as Dart source you can edit; there is no per-page code and no embed block in the palette | `studio_platforms_section.dart`, `page_document.dart:890` |
| App icon per platform | **Partial** — the App icon page (`<mount>/platforms/icon`) previews the icon as every platform shows it (Android round, squircle, themed, legacy, TV; iOS; macOS; Windows; Linux; web maskable and favicon; Apple TV; webOS; Tizen), drawn by the build with the code that ships the icons. Read-only: Bubble and Power Apps let you upload the icon and pick its background in the editor; here it is changed in `dartvel.icon` | `studio_platforms_section.dart`, `studio_document.dart` (`_iconDocument`), `studio_api.dart` (`_iconAt`), `app_icon.dart` (`dvIconPreviews`) |
| Interactions with forms and submissions | **Partial** — a contact form is one module (`dartvel add contact`, page at `/contact`): server-checked, rate-limited, its submissions an inbox in Studio's Data screen (`ContactMessage`, status unread/read/answered/archived) and mailed to the owner, like a Webflow form with its submissions list or a Bubble form writing to a data type. It sends with JavaScript off too (a server-rendered form, `DVDocumentBlock.form`, with the same checks and the form proof), landing on a thank-you page at `/contact/sent`. There is still no form builder: the fields are fixed, and Studio's palette has no way to add or configure a form (`DVForm<T>` from a data model exists in code only) | `modules/dartvel_contact/`, palette list `page_document.dart:890` |
| Form spam protection (Webflow: reCAPTCHA toggle and spam filtering in site settings) | **Partial** — every form the app draws (`Model.Form()`, the sign-up and sign-in pages) has a signed two-second stamp and a honeypot by default, and `dartvel.forms.challenge` adds Cloudflare Turnstile, hCaptcha or reCAPTCHA v2/v3 to them, checked on the server. Since 29 Dec Studio's Forms screen (`<mount>/forms`) changes it without a rebuild (protection on or off, the least time, the captcha by provider, site key and the environment variable holding the secret), kept as one Studio settings record; and Studio's own sign-in sends and checks its stamp and honeypot. **Missing:** the captcha is web-only: a native app (a Flutter build off the web) draws none, because the providers' widgets run only in a web page and Dartvel bundles no WebView, so a server that requires a challenge refuses a native form; Studio-made pages have no form element to protect | `packages/dartvel_core/lib/src/edge/form_protection.dart`, `captcha_providers.dart`, `forms_config.dart`, `packages/dartvel_flutter/lib/src/widgets/form_spam_guard.dart` |
| Site map and page settings | **Partial** — the Site map section lists every compiled and stored route and opens one in the editor; a page's route and title are editable on the canvas. There is **no page-settings panel**: no description, no image, no social card, no unpublish | `studio_server.dart:984` `dvStudioSiteMapSection`, `page_document.dart:363`, `studio_screen.dart:1159` `_overview` |
| Site templates (Webflow/Bubble starter sites) | **Partial** — `dartvel create` offers three templates: `app` (one page, the default), `site` (the blog, gallery, contact and comments modules mounted, a home page and a menu built from what they contribute, the account pages and Studio on) and `blank` (a page with only its title, no sample content); an interactive run with no `--template` asks which. No template gallery with previews, and no picker in Studio: Studio has no new-project flow (it runs inside a project that already exists), and Cloud's New app screen registers an app that was already made with `dartvel create` rather than making one | `packages/dartvel_cli/lib/src/templates/site_template.dart` |
| Multi-page templates, symbol pages | **Partial** — components are page fragments, not whole-page templates | `studio_components.dart` |
| Site activity log (who published, changed settings, signed in) | **Partial** — the Activity screen (`<mount>/activity`) lists every write Studio's API accepts (pages published or removed, data models, functions, settings, modules, access given or taken away, GitHub sends) and the application's sign-ins, refused sign-ins and sign-outs, newest first, filtered by who, what, object, words and dates in the address (`?kind=sign-in`), each entry at `<mount>/activity/<id>` linking to the object, CSV and JSON export of the filtered view, retention in days (90 by default, owner-only). Not recorded yet: the review workflow's draft/approve/schedule steps (DVContentWorkflow transitions, which keep their own version history) and writes the application's own code makes through its data models (those are in the record's history when the model keeps one, worked out by the same differ); a sign-in an outside provider (OAuth, SAML) refuses is not recorded, only refused passwords and lock-outs are | `packages/dartvel_core/lib/src/admin/studio_activity.dart`, `studio_api.dart` `_noting`/`_activityAt`, `packages/dartvel_flutter/lib/src/studio/studio_activity.dart`, `test/studio_activity_test.dart` |
| Localization: locales, translated interface text, per-locale CMS content | **Partial** — the Translations screen lists every language with what is missing, shows each text beside the default language's at `<mount>/translations/<locale>`, edits one at `<mount>/translations/<locale>/<key>`, adds languages, and exports/imports a language as ARB. Each save is a published version of the language's catalog in the content workflow (author, history), served without a rebuild: the server render applies it and writes it into the page, the app applies it before its first frame, and `/_dartvel/i18n/<locale>.json` (ETag) serves a language switch. A change that drops or renames a placeholder is refused. **Missing:** per-locale CMS content (translating a field of a data model per record), machine translation, and per-locale URLs/SEO settings from Studio (hreflang comes from `dartvel.i18n` in pubspec) | `studio_translations_section.dart`, `packages/dartvel_core/lib/src/i18n/interface_text.dart`, `studio_api.dart` `_translationsAt`, `studio_document.dart` `_translationDocument` |

## Against Bubble

| Bubble feature | Studio | Evidence |
| --- | --- | --- |
| Data types with fields and types | **Done** — the model designer writes a model and its fields, with types, validation and defaults | `studio_model_designer.dart`, `packages/dartvel_core/lib/src/admin/studio_model_schema.dart` |
| Records: list, create, edit, delete | **Done** — records through `DVStudioApi`, with versioning and conflict detection; a field referring to another data model is picked from that model's records by title (`@DVModel.pageTitle()` or the first text field), searched by title or id, as Bubble and Airtable show linked records by their primary field | `packages/dartvel_core/lib/src/admin/studio_api.dart:712` `_models`/`_recordsOf`, `model_data_api.dart` |
| Records list: numbered paging, sort, search, filter, column picker, bulk delete/publish/set/download | **Partial** — 50 a page with position, a sortable header per column (announced as sorted ascending/descending), search and filters answered by the server, multi-select with select-all and a confirmed bulk delete, and the whole list state in the address (Back undoes a sort, links open on a filtered page). Since 28 Dec also numbered pages, a Columns menu kept per signed-in account on the server, and actions on the ticked records: Download as a spreadsheet (the ticked ones, or the whole filtered list), Publish/Unpublish (a yes-or-no field named `published`) and Set a yes-or-no or fixed-value field. Since 29 Dec a model with a `@DVModel.sortOrder()` field is listed in that order and its rows are dragged into place by a handle, or moved with the up and down arrow keys or a screen reader's Move up/Move down (Bubble's and Webflow's drag-to-sort of CMS items); only changed records are written. A field that refers to another data model shows the related record's title, as the relation picker does. Also since 29 Dec the search, filters, order and page are one database query (and a count), filters take is, is not, less than, more than, contains and is one of (offered by the field's type, numbers by value), all of them applying at once, each removable on its own; saved views per signed-in account; and the server-rendered page of `<mount>/models/<Model>` carries the page of records its address names (with page links and the open record), so the list reads and pages with no app. **Missing** against Bubble: OR across filters, relative dates ("in the last 7 days"), sharing a saved view with the team, case-insensitive sort on SQLite | `studio_api.dart` `_list`/`_deleteMany`, `studio_api.dart` `_updateMany`/`_csv`/`_preference`, `admin/data_table.dart` `DVDataTable`, `studio_server.dart` `_recordList`/`_reorder`, `studio_document.dart` `_recordsHtml`; tests `studio_record_list_test.dart`, `studio_records_query_test.dart`, `studio_records_document_test.dart`, `studio_table_actions_test.dart`, `studio_content_list_test.dart`, `studio_reorder_test.dart` |
| Moderation queue (WordPress comment moderation, Bubble's list of things to approve) | **Partial** — a data model with `@DVModel.statusField(waiting:, actions:)` is counted beside its name ("2 waiting"), has a Waiting filter with the count, and its declared actions (the comments module's Approve and Reject) are one click on each row and on ticked rows. No screen of its own: it is the records table, and the record's context (the post a comment is on) is a field, not a preview | `studio_server.dart` `_countWaiting`/`_recordList`, `admin/data_table.dart` `DVDataRowAction`/`DVDataQuickFilter`, `status_field.dart`; test `studio_status_actions_test.dart` |
| Records with review before they go live (Webflow CMS drafts and scheduled publishing) | **Partial** — `@DVModel(workflow: true)` puts a data model's records through the content workflow: the Data screen lists them with their State first, and the record editor has Save draft, Preview (the record's own public page with the draft in it, in a new tab, a signed link good for an hour, never cached or indexed), Submit for review to a reviewer picked from the Studio team (notified), Request changes with a note the author reads, Approve, Schedule with a date and time picker in the person's time zone, Cancel schedule, Publish and Withdraw (each refused with the workflow's reason when not allowed, approving one's own edit refused), a field-by-field diff against the published record and the version history; a version lacking a field its model cannot do without, or breaking its `@DVModel.validate` rules, is refused at save, submit, approve, schedule and publish, each problem under its field, and is not put live at a scheduled slot; a direct save through Studio, the data API or the model's own `save()`/`destroy()` in app code is refused. **Missing:** a diff between two older versions (always against the published record), comments threaded on a field | `packages/dartvel_core/lib/src/admin/model_workflow.dart`, `studio_api.dart` `_workflowAt`/`_reviewOf`, `data/record_preview.dart`, `studio_server.dart` `_workflowPanel`/`_workflowSteps` |
| Data API for other apps (Bubble's Data API, Webflow's CMS API) | **Partial** — the model data API (`/_dartvel/data/<Model>`), with paging and a total, filters, sorting and an OpenAPI 3.1 document; opened to other sites and apps off by default, with switches on a data model's settings ("Other sites and apps": read with a key, anyone may read, keys may write), so code models are served too and the same handler answers at `/api/v1/<Model>`. Keys are made, scoped (read or read and write, every opened model or one) and taken back on the API screen (`<mount>/api-keys`), stored hashed and shown once; each on a platform API rate plan, and visitors without a key rate limited. Since 29 Dec number fields compare and sort by value, `cursor` pages by place (`meta.nextCursor`), and a key can be made to expire (30 days, 90 days, a year) with its expiry shown. Missing against Bubble: key usage from Studio, per-record privacy rules | `packages/dartvel_core/lib/src/admin/model_data_api.dart`, `packages/dartvel_core/lib/src/admin/data_api_access.dart`, `packages/dartvel_flutter/lib/src/studio/studio_data_api.dart` |
| Privacy rules per field and per action | **Partial** — authorization exists in the framework (`DV.Auth.authorization`, `@DVModel.sensitiveField()`), and every Studio write goes through the API, but there is **no privacy-rule editor in Studio** | `packages/dartvel_core/lib/src/auth/`, no privacy UI in `packages/dartvel_flutter/lib/src/studio/` |
| Workflows: visual trigger/action steps | **Done, for backend functions** — the function builder is a step list with runs, conditions and variables, saved server-side | `packages/dartvel_flutter/lib/src/studio/functions/functions.dart`, `studio_server.dart:906` `dvStudioServerSections`, `dvFunctionStudioSections` |
| Page workflows (on page load, button action chains) | **Partial** — a node's action is a navigation; there is no page-load workflow editor or chained action list | `page_document.dart:174`, `:581` |
| Roles and permissions in the UI | **Partial** — the Team section grants and lists access by address, but there is no role editor with per-action permissions | `studio_server.dart:966` (`access` → "Team") |
| First owner of a fresh deployment (Bubble, Webflow and Power Apps are hosted: the account that creates the app owns it) | **Done** — a self-hosted binary has no account that made it, so on its first start with no owner it prints a one-time setup code (140 bits, only its hash kept); the person who reads the log claims Studio at `<mount>/setup` by signing in or signing up and typing it, and the page then says Studio already has an owner. Rate limited, CSRF-checked, same-origin only, never reissued while anybody holds a grant; `dartvel admin setup-code` prints a new code when the log is lost. No e-mailed invitation for the first owner (there is no address to send it to until somebody claims) | `packages/dartvel_core/lib/src/admin/studio_claim.dart`, `admin_server.dart` `_claimRoutes`, `studio_first_run.dart` `_claimForm`; tests `studio_claim_test.dart`, `studio_claim_server_test.dart`, `studio_claim_screen_test.dart` |
| Responsive and mobile preview | **Partial** — device switcher, and Dartvel pages are responsive Flutter layouts; no mobile preview UI of its own | `studio_screen.dart:469` |
| API connector (Bubble calls outside services) | **Partial** — there is no visual API connector; Dartvel's backend functions, written in Dart or built as workflows, and the page client is generated | `packages/dartvel_cli/lib/src/generators/backend_generator.dart` |
| Plugins and marketplace | **Partial** — installed modules are managed like plugins: an On/Off switch, which also takes the module's links and cards out of the server-rendered pages (as WordPress drops a deactivated plugin's menu entries from the page it serves), Remove (naming the data it deletes, behind a confirmation), the registry's refusal when a dependency blocks it, and a settings form per module at `<mount>/modules/<id>`, owner-only by default. Adding one is still text to paste into `pubspec.yaml`, and there is no marketplace to install from | `studio_modules.dart`, `packages/dartvel_core/lib/src/admin/studio_api.dart` `_modulesAt`, `packages/dartvel_core/lib/src/admin/studio_modules.dart` |
| Debugger / logs | **Partial** — Operations has service levels, alert rules, incidents and a status-page preview; there is no request log or workflow run log viewer | `studio_operations.dart`, `studio_incidents.dart` |
| Logs: who changed what, when | **Partial** — every Studio edit and every record created, changed or deleted through Studio or the data API of a Studio-designed model is an Activity entry with the account, a truncated address and, for a change, each field's old and new value (a sensitive field only as changed). Bubble's server logs of workflow runs and the application's own saves in code are not in it (see Debugger / logs) | `studio_activity.dart`, `studio_api.dart` `_changesBetween` |
| Scheduled triggers | **Partial** — a publish slot can be scheduled (`studio_review.dart:1468`), and queues and jobs exist, but there is no trigger editor | `studio_review.dart`, `studio_server.dart:932` (Jobs → "Tasks") |
| Version control and deploy | **Done, and different** — writes to the repository and opens a GitHub pull request, and Deploy publishes into the running binary | `studio_repository_section.dart`, `studio_screen.dart:2499` |
| Search index | **Partial** — models have `searchableField()`; there is no search-index configuration screen in Studio | `packages/dartvel_core/lib/src/annotations/annotations.dart` |
| File storage | **Done** — the Media screen lists every file in `DV.FileStorage` (catalogued ones with name, type, size, picture size, alt text, uploader by email and date; files code put there are listed too), uploads with a size limit and a type check on the bytes, deletes after naming the pages that use a file, and serves uploads at `/_dartvel/media/<key>`. A data model's picture or file text field (`photo`, `coverImage`, `attachment`...) offers "Choose from Media" in the record form. Fields typed `DVImage` are not yet editable in Studio | `packages/dartvel_core/lib/src/admin/studio_media.dart`, `studio_api.dart` `_mediaAt`, `packages/dartvel_flutter/lib/src/studio/studio_media.dart` |
| Languages (app text per language, translations tab) | **Partial** — the app's own texts per language are edited in Studio and served without a rebuild, with placeholder checks and ARB import/export; Bubble also translates database content per language, which Studio cannot yet (no per-record translations) | `studio_translations_section.dart`, `interface_text.dart` |

## Against Power Apps

| Power Apps feature | Studio | Evidence |
| --- | --- | --- |
| Data sources connected to an app | **Done** — the project's own database through the generated API; models listed with their records | `studio_server.dart:975`, `studio_api.dart:712` |
| Forms and galleries over that data | **Partial** — a form exists per model (`Model.Form()`) and records are editable in Studio, but Studio has no gallery/form *layout* surface to place them on a page | `packages/dartvel_core/lib/src/annotations/annotations.dart` (`@DVModel`), no form palette entry `page_document.dart:890` |
| Formula bar over selected fields | **Done** — the formula bar edits the selected node's field with typed formulas, completions, validation and Esc to revert | `studio_formula_bar.dart`, `studio_formula.dart`, screenshots `docs/studio/formula-bar.png`, `docs/studio/formula-bar-error.png` |
| Power Fx expressions | **Partial** — a Dart expression evaluator over the field's kind, not the Power Fx language; no user-defined functions or relative references | `studio_formula.dart` |
| Conditions and branching logic | **Partial** — conditions exist in backend function steps; no condition builder for page data | `functions/functions.dart` |
| App lifecycle (Start, Update, Fix data) | **Missing** | no lifecycle editor in Studio |
| Connectors and APIs | **Partial** — backend functions, Dart FFI, and HTTP clients exist in the framework; Studio has no connector gallery | `packages/dartvel_core/lib/src/http/`, `NEW_SPEC.md` |
| Environments (dev/test/prod) | **Partial** — `dartvel dev` writes to the repository and Deploy publishes to the running binary; there is no environment switcher with separate data | `studio_repository_section.dart` |
| Roles and security (per app, per screen) | **Partial** — grants exist (Team); no per-screen or per-field security editor | `studio_server.dart:966` |
| Notifications and approvals | **Partial** — the content workflow has approval states and a publish schedule (for pages, scenes, interface text, and data model records with `@DVModel(workflow: true)`); `DV.Notifications` exists in the framework, with no Studio screen to configure it | `studio_review.dart`, `packages/dartvel_core/lib/src/notifications/` |
| Comments and moderation (WordPress comments, Bubble forum plugins) | **Partial** — `dartvel add comments` puts comments under any record (under every blog post by itself), with one level of replies, members-only commenting, hold-all / guests-only / no moderation and a length limit, all set in Studio's Modules screen. The moderation queue is Studio's Data screen on the `Comment` model: a table where a moderator sets `status` to approved, rejected or spam. Missing against WordPress: a dedicated queue screen with one-click Approve / Spam / Reply, a pending count in the rail, email to the moderator, per-person rate limits and comment search beyond the table | `modules/dartvel_comments/`, `packages/dartvel_flutter/lib/src/modules/module_slots.dart` (`DVRecordSections`), `packages/dartvel_core/lib/src/modules/record_documents.dart` |
| Governance: solution checker, managed environments | **Missing** | — |
| Auditing (Dataverse audit log, sign-in activity) | **Partial** — the Activity screen is an append-only audit of Studio writes, data changes made through Studio, sign-ins and sign-outs, with per-field changes, filters, export and retention. Unlike Dataverse auditing it does not cover writes the application's own code makes through its data models, and turning it off per table is not offered | `studio_activity.dart`, `studio_activity_table.dart` (erased with the account) |
| Keyboard/command shortcuts | **Done** — a Shortcuts section writes an app's keyboard shortcuts without code, plus Figma/Bubble/Power Apps shortcuts on the Ctrl+/ sheet | `studio_app_shortcuts.dart`, `studio_shortcuts` section `studio_screen.dart:186`, screenshot `docs/studio/nocode/shortcuts.png` |
| Localization (LanguageCode, translated labels) | **Partial** — instead of Power Apps' translation table looked up in formulas, each text has a typed key, and Studio edits its text per language with the change served without a rebuild; no per-record (Dataverse) translations of data fields yet | `studio_translations_section.dart`, `interface_text.dart` |
| Accessibility of Studio and its output | **Partial** — shared controls (`DVStudioControl`, `DVStudioIconButton`, `DVStudioSwitch`) provide roles, labels, keyboard activation and focus rings (`studio_style.dart`). The browser probe on a real web-server build (2026-10-02, `docs/studio/evidence/2026-10-02/results.json`) passes all 25 checks with no page errors: keyboard sign-in, Enter submits it, every screen server-rendered, back/forward, deep links, Ctrl+F, Tab, screen-reader buttons, and drag-select-and-copy in the workspace. Fixed for that run: text beside the rail and list panes could not be drag-selected (`DVSelectionColumn`), Space/Enter/arrows/Home/End never reached a text field on any page so no form submitted with Enter (`editing_focus.dart`), and a reshaped selection area crashed a release build on a screen switch (`DVBrowserMenu.nativeMenuOn`). Before Flutter takes over (2026-12-29), every Studio screen document is set in the app theme the shell carries, light and dark, through the same `dvInSsrFirstTheme` wrap as every other page: the app's fonts, text colours and reading column, form controls, tables and the section rail (a row of links on a phone, a column beside the screen from 900 px); screens fill the window and sign-in/setup sit in a centred column (`data-dv-layout="window"`), as the app lays them out, rather than in the reading column measured from the app's pages; the layout is the document's, not a pixel copy of Flutter's card. Setup, dialogs, component editing and full assistive-technology flows remain unverified; the row stays Partial. | `page_data.dart` (`dvInSsrFirstTheme`), `ssr_first_layout.dart`, `test/studio_cold_start_theme_test.dart`, `studio_style.dart`, `studio_routes.dart`, `selection_column.dart`, `editing_focus.dart`, `test/studio_selection_test.dart`, `test/selection_column_test.dart`, `test/typing_keys_test.dart`, `test/browser_menu_selection_test.dart`, `docs/studio/evidence/2026-10-02/results.json` |

---

## Studio's own screens, and what each is for

| Section | What it does | Verdict against the others |
| --- | --- | --- |
| Pages | Site overview, page list with thumbnails, the canvas editor, layers, insert panel, inspector, formula bar, deploy, review, export | The closest to Figma's canvas and Webflow's builder. Partial. |
| Components | Reusable parts with props, an Insert panel, `Ctrl+Alt+K` | Done for the symbol case; variants missing (Figma) |
| Shortcuts | The app's keyboard shortcuts, without code | Done (Power Apps has none) |
| Data | Models, records, the model designer | Done for Bubble's data types; no privacy-rule editor |
| Site map | Every compiled and stored route | Done |
| Redirects | Old addresses kept in the database with their kind, note and visits, the ones from `dartvel.redirects` read-only, a path tester, CSV import/export | Partial: Webflow's 301 redirects, without wildcards or patterns |
| Frontend / Backend | Function builders, steps and runs | Done for Bubble workflows on the server; missing for page-level workflows |
| Modules | Each module's state with an On/Off switch, Remove, and its settings form; what to paste into `pubspec.yaml` to add one | Partial: managing installed ones matches a WordPress plugins page; no store to install from (Bubble plugins, Webflow custom code) |
| Translations | Every language with what it is missing, each text beside the default language's, a change saved without a rebuild (placeholders checked), languages added, ARB export and import | Partial: interface text done; per-record translations of data model fields missing (Webflow Localization, Bubble languages) |
| Tasks | Background jobs from the project graph | Done (list only) |
| Queue / Cache | Queue names and cache entries | Partial |
| Outbox | Subjects and recipients of mail and notifications the in-memory providers kept; says when a hosted provider keeps no record here. No resend, no body preview | Partial |
| Entitlements | Who holds which entitlement under the local billing provider, and the last 50 events the local analytics provider recorded; says when a hosted provider keeps them. Read-only: no grant or revoke | Partial |
| Policies | Every registered permission rule and the data models that sync. Read-only: no rule editor, no "who may do X" tester | Partial |
| Backups | The database and every stored file: back up now, check a backup restores, put one back after a confirmation (switched in at the next start, restart button under systemd), schedule and how many are kept; one URL per backup | Done for one server (Bubble and Power Apps restore points are hosted and point-in-time; Studio has no point-in-time recovery and no off-host copy) |
| GitHub | Diff, pull request or push of the project's `studio/` folder | Not in any of the four; unique to Dartvel |
| Team | Grants by address | Partial (no roles editor) |
| Activity | What was done and by whom, filtered in the address, one entry per address, CSV/JSON export, retention | Partial: the review workflow's draft/approve/schedule steps and writes made by the application's own code are not recorded |
| Flags / Operations | Feature flags with rules, service levels, alert rules, incidents, status preview | Not in the four; unique to Dartvel, and real |

### A URL for every screen, and what it is read by

Every screen above is at its own address under the mount: `<mount>` is Pages,
`<mount>/<screen>` is that screen, and `<mount>/<screen>/<object>` opens one
thing inside it. Nothing in the rail is a state of the page it is on, so a
Studio screen can be linked, bookmarked and reloaded, and the browser's Back
button goes back through it. Nothing is a `#fragment`, and nothing is an
application that fetches its own pages from the server.

The client opens a screen by navigating to its address, not by pushing a
route the browser is never told about: `go_router`'s `push` keeps an
imperative match to itself and, by default, leaves the location bar where it
was, which is what made a selection change the body while the address still
read Pages. `_openStudio` navigates (`studio_routes.dart`), so the location
bar follows, each screen and object is a history entry of its own, and Back
returns through them -- checked against the navigation channel in
`packages/dartvel_flutter/test/studio_routes_test.dart` and a report sent the
way the web engine sends it in
`packages/dartvel_flutter/test/studio_selection_test.dart`.

The three cases that are not screens are named too, and what each is for is
said in the document it is served with:

| Address | What it is | Where it comes from |
| --- | --- | --- |
| `<mount>` and `<mount>/pages` | Pages, the first screen | `studio_document.dart` `dvStudioScreens` |
| `<mount>/<screen>` | The screen, with its own heading and the rail | `dvStudioScreenFor`, `dvStudioDocumentFor` |
| `<mount>/<screen>/<object>` | One model, route, function, task, queue or module, named in the document as its `<h1>` | `_objectDocument` |
| `<mount>/activity?kind=…&who=…` | A filtered Activity view: the query is part of the address for a screen whose `DVStudioScreenSpec.query` is true, so a view can be bookmarked; the server renders it filtered and the client opens it filtered | `dvStudioActivityReport`, `studio_routes.dart` `_queryScreenIds` |
| `<mount>/login` | Studio's sign-in, for anybody, carrying no project | `dvStudioSignInScreen`, `_noProjectDocument` |
| `<mount>/setup` | The first-run setup, the same: claiming Studio with the one-time setup code the server printed (sign in or sign up, then the code), "Studio already has an owner" once claimed, or the printed-password setup of a minted first owner. The document names its state in `data-dv-studio-setup` | `dvStudioClaimScreen`, `dvStudioOwnedScreen`, `dvStudioUnclaimedScreen`, `dvStudioSetupScreen` |
| `<mount>/flags`, `<mount>/operations` | Flags and Operations, **client-side only** | not in `dvStudioScreens`: a server cannot know whether the project declared a flag runtime or an alerting engine, so it never prints a link to them. A project that has them opens them from the address bar | `studio_screen.dart:193`, `:203` |

Every screen is served as the application's own shell rendered by
`dvRenderRoutePage`, like every public page, carrying a document built from
the same data Studio's API reads: names, counts, kinds and field schemas, and
never a record's values or a grant. That is what a printer, a crawler, a
reader with scripting off and the browser's own Ctrl+F read. `flags` and
`operations` have no server-side document for the reason in the row above.

The list of screens and the sections Studio actually puts on its rail are held
to each other by `packages/dartvel_flutter/test/studio_sections_drift_test.dart`,
so a screen cannot be printed by the server and missing from the client, or
appear on the rail with no address.

## How this file stays honest

Studio inherits the application’s effective Material theme. New projects use
`dartvelDefaultTheme(.light)` and `dartvelDefaultTheme(.dark)`, shared with the
Dartvel site, including its bundled Manrope font. Full theme parity is still
partial: Studio’s control colour tokens now resolve against the application’s colour
scheme. Complete browser-flow and server-rendered first-frame parity remain
unverified.

A web-server build of this branch and the browser probe (`docs/studio/evidence/2026-10-02/`, 2 October 2026) pass every check with no page errors: the guarded-mode server documents, keyboard sign-in with Enter, URLs and deep links, back and forward, Ctrl+F, Tab, screen-reader buttons, and drag-select-and-copy. Theme parity is in this build (`18891f15`).

Readable aliases are supported for `/__studio/data`, `/__studio/sitemap` and
`/__studio/team`; existing `/models`, `/routes` and `/access` links remain valid.
`/__studio/data/Product/p-1` opens the record form. Selecting and closing a record
updates its address; a missing model or record is reported instead of silently
opening a different one. Tests: `studio_selection_test.dart` and
`admin_server_test.dart`. Settings do not yet have a dedicated screen hierarchy.

### Next parity slices, in order

1. Finish accessibility and URL coverage for setup, dialogs, new-object forms and
   component editing; verify keyboard, copy, browser history and assistive tree in
   the production server build for each flow.
2. Complete linked-edge presets and breakpoint overrides in the numeric box-model
   inspector. Per-side padding/margin are present; verify browser save/reload/export
   and narrow viewports before extending the surface.
3. Add data-model galleries and forms to the page palette, with policy-aware data
   binding. Verify a real create/edit flow and denied access in two projects.
4. Add a page condition/action builder over typed data-model fields, then reusable
   component variants. Verify invalid expressions and export/runtime parity.
5. Add comments and review threads before multiplayer cursors or concurrent edits.
   Verify authorization and conflicting writes before calling collaboration Done.

These are proposed slices, not shipped capabilities or commitments to a release date.

Sign-in regression coverage: `test/studio_sign_in_test.dart` now checks Tab
from password followed by Enter, and the password's submit action. The Tab
test failed with the old gesture-only action and passes with
`DVStudioControl`; sign-in fields now expose their labels. This widget test
does not establish browser parity for every Studio control.

- Every verdict names a file. A row without one is not built.
- "Partial" is used whenever part of the feature exists and part does not; the missing half
  is named in the row.
- When a row changes, the change is made here in the same commit as the code, and a
  feature is never described as Done because a demo of it exists.
- The definition of done for anything added here is the one in `~/AGENTS.md`: one render
  path, its own URL, Ctrl+F/selection/Tab/screen reader working, generic for every
  Dartvel project, checked in a real browser on a web-server build, with the docs updated
  in the same change.

### Per-side outer spacing

The numeric inspector now exposes margin on all four edges alongside padding.
A named margin edge overrides the uniform margin; an explicit zero is retained.
The page document, renderer and exported `.marginOnly(...)` use the same values.
Failing-first regression coverage: `studio_margin_edges_test.dart` (three failures
on the preceding implementation), alongside padding and inspector regressions.
Production-browser verification is pending; the broader box-model verdict remains Partial.

Compact numeric inspector fields now expose complete assistive names (for example,
“Margin top” rather than only “T”). Failing-first widget evidence is in
`studio_inspector_labels_test.dart`; production-browser evidence remains pending.

The Studio frame now binds its control colour tokens to the app’s effective
`ColorScheme`, including projects with custom light and dark themes. Failing-first
coverage in `studio_app_theme_test.dart` reproduced the fixed-palette mismatch in
both appearances. This does not establish complete first-frame theme parity.

Layers now expose named selection actions with Tab/Enter/Space, focus outlines
and keyboard expand/collapse controls. Palette tiles expose keyboard insertion,
with read-only insertion/drag disabled. Failing-first regressions are in
`studio_layers_keyboard_test.dart` and `studio_palette_keyboard_test.dart`;
34 editor/panel/component/accessibility tests pass. Production-browser coverage
is still pending, so the overall accessibility verdict remains Partial.
