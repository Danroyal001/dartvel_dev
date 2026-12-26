# Authentication and form UX

Prebuilt email/password sign-in, sign-up, second-factor and account pages carry the application's own identity, taken from what `pubspec.yaml` already declares. Nothing has to be written for them to look like the app:

| What the page shows | Where it comes from (first one set wins) |
|---|---|
| Name, in the brand and the headings ("Sign in to Harvest", "Create your Harvest account") | `dartvel.pwa.shortName`, `dartvel.pwa.name`, `dartvel.seo.siteName`, the package name made readable (`bank_app` is "Bank App") |
| Logo | `dartvel.pwa.icon`; with none (or a missing file), a monogram of the name |
| Brand colour | `dartvel.auth.brandPanelColor`, `dartvel.pwa.themeColor`, the theme's primary colour |
| Tagline (the largest words) | `dartvel.auth.tagline` |
| Description | `dartvel.pwa.description`, the pubspec `description` (the scaffold's "A new Dartvel project" is ignored) |
| Picture | `dartvel.auth.heroImage` |

Dartvel adds no copy of its own: an app that declares no tagline or description shows its name large instead of filler words.

At 720 logical pixels and wider the page is a split hero: the brand fills one side, the whole height of the window, in the brand colour (a gradient with soft drawn shapes), with the logo, name, tagline, description and picture; the form sits on the page colour on the other side. Narrower, including watch-sized windows, the brand is a band across the top (logo, name, tagline) and the form follows. Both sides use the app's theme, light and dark.

```yaml
dartvel:
  pwa:
    name: Harvest — the neighbourhood food co-op
    shortName: Harvest
    icon: assets/harvest.png
    themeColor: '#21664B'
    description: Order from local growers and collect on Saturday.
  auth:
    tagline: Good food, together.
    heroImage: assets/garden.png
    landing: /welcome
```

Images are Flutter assets (include them in `flutter.assets`) or files in `web/`. `brandPanelColor` accepts six-digit RGB hex. `auth.pages` continues to configure or disable account routes. Generated sign-in and sign-up links follow those configured routes and preserve the `from` query. Both pages validate the return destination as an internal path.

## A landing page for signed-out visitors

`dartvel.auth.landing` names the app's landing page. Somebody signed out who opens the app's address (`/`) behind a guard is sent there instead of to the sign-in form, by the client's guard and, on a web-server build, by the server before any page is sent. A link to a page deeper in still goes to sign in and back to that page, because whoever followed it came to use that page. The landing page itself opens signed out even under a `_guard.dart` that covers every page. With no landing page declared, the front door is the branded sign-in page.

## Drawing part of the page yourself

Two hooks on `DVAuthAppearance`, set on `DV.Auth.appearance` before the app runs (import your generated `dartvel_client/dartvel_client.dart` barrel). An application-supplied appearance wins over the generated one, so carry the name and words over as well:

```dart
DV.Auth.appearance = DVAuthAppearance(
  name: 'Harvest',
  tagline: 'Good food, together.',
  brandPanelBuilder: (context) => const HarvestWelcomePanel(),
);
```

`brandPanelBuilder` replaces the brand side of the wide layout; it owns its whole box. On a phone the frame still shows the logo, name and tagline band above the form.

`frameBuilder` draws the whole screen. Dartvel hands it the form (fields, errors, buttons, second factor, password-manager saving) and which screen it is; the layout, art and copy are yours:

```dart
DV.Auth.appearance = DVAuthAppearance(
  name: 'Harvest',
  signInTitle: 'Welcome back to the farm',
  signUpTitle: 'Join the harvest',
  frameBuilder: (context, screen, form) => HarvestSignInScreen(form: form),
);
```

`dartvel.auth.forgotPassword: /forgot-password` in `pubspec.yaml` puts a "Forgot your password?" link under the password field, pointing at your own reset page.

Email fields use email keyboards and autofill hints. Passwords distinguish current and new passwords, with a reveal control. Next moves through the fields; Done submits the last field. Multiline data-model fields keep Enter as a newline.

`Article.Form()` creates; `article.Form()` edits. Both save automatically. The shared form awaits asynchronous saves, shows progress, prevents another submission or reset while pending, keeps edits after a failure, and announces the error. Auth requests likewise show disabled pending buttons and live error messages; provider exceptions are not displayed verbatim.

There is no public forgot-password/reset endpoint in the current framework. The security page lets a signed-in person change their password; that is not account recovery.

## Current server-rendering limitation

The existing shared renderer captures semantics into a fallback document. It does not yet capture interactive form actions or the full Material layout. These runtime UX changes do **not** establish Enter submission before Flutter loads, themed server/Flutter visual parity, or a flash-free handoff. Those requirements need changes to the shared rendering contract and browser verification. Do not describe this slice as production-ready until that work is verified.
