import 'package:material_ui/material_ui.dart';

import '../../components/password_manager_demo.dart';
import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel auth: sign-in, second factor and sessions',
  description: 'Sign people in with email and password, add a second factor, '
      'and let them manage their devices. The account pages are '
      'generated, so you write none of the forms.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsAuthPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsauth,
      lead: <String>[
        'Sign people in with email and password, add a second factor and let '
            'them manage their devices.',
        'Account pages are generated for you, so you write none of the forms.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'appearance',
          title: 'Make account pages yours',
          children: <Widget>[
            DocsText('Account pages carry your app\'s identity with nothing '
                'to write: the name from dartvel.pwa.shortName (or name, or '
                'the package name made readable), the icon from '
                'dartvel.pwa.icon (a monogram of the name when there is none), '
                'the colour from dartvel.auth.brandPanelColor or '
                'dartvel.pwa.themeColor, and the words from dartvel.auth.tagline '
                'and dartvel.pwa.description or the pubspec description. '
                'dartvel.auth.heroImage adds a picture. The headings use the '
                'name too: Sign in to EatingToday, Create your EatingToday '
                'account.'),
            DocsText('On a wide screen the page is split: your brand fills '
                'one side in your colour, the form sits on the other. On a '
                'phone the brand is a band across the top, above the form. '
                'Dartvel never adds copy you did not write.'),
            DocsText('To draw part of the page yourself, set DV.Auth.appearance '
                'to a DVAuthAppearance before the app runs: brandPanelBuilder '
                'replaces the brand side, frameBuilder draws the whole screen '
                'around the form Dartvel hands it (fields, errors, second '
                'factor and password saving stay Dartvel\'s), and signInTitle '
                'and signUpTitle rename the pages. dartvel.auth.forgotPassword '
                'links the sign-in form to your reset page. '
                'Sign-in and sign-up links follow configured account routes '
                'and carry the internal from destination. Pending requests '
                'disable submission and errors are announced.'),
            DocsText('dartvel.auth.landing names your landing page. Somebody '
                'signed out who opens the app\'s address is shown it instead '
                'of the sign-in form; a link to a page deeper in still goes '
                'to sign in and back to that page.'),
            DocsText('There is no public password-reset endpoint yet: '
                'dartvel.auth.forgotPassword links to a reset page you write. '
                'The sign-in and sign-up pages are in the server-rendered page '
                'from the first paint, and what a visitor types there before the '
                'app loads goes into the app\'s field when it takes over.'),
          ],
        ),
        DocsSection(
          id: 'provider',
          title: 'Choose an auth provider',
          children: <Widget>[
            DocsCode('start-configure'),
            DocsText('DVLocalAuthProvider stores accounts in your app for '
                'development. DV.Auth.configure takes any DVAuthProvider.'),
          ],
        ),
        DocsSection(
          id: 'sign-in',
          title: 'Sign in with email and password',
          children: <Widget>[
            DocsCode('auth-sign-in'),
            Bullets(<String>[
              'DV.Auth.currentUser holds the signed-in DVAuthUser, or null.',
              'An account with a second factor throws DVMfaRequired until '
                  'completeSecondFactor succeeds.',
              'DV.Auth also has signInWithProvider, signInWithPasskey and '
                  'signInWithBiometrics. They need a DVAuthProvider that '
                  'implements them: the generated backend\'s provider signs in '
                  'with email and password and throws UnsupportedError for '
                  'the others.',
            ]),
            DocsCode('auth-sign-up-out'),
          ],
        ),
        DocsSection(
          id: 'password-managers',
          title: 'Password managers save and fill the sign-in page',
          children: <Widget>[
            DocsText('The prebuilt sign-in and sign-up pages work with the '
                'browser\'s password manager, and with 1Password, Bitwarden, '
                'iCloud Keychain and Google Password Manager on phones.'),
            Bullets(<String>[
              'The email and password fields are one form, marked as a '
                  'username and a password, so a manager recognises them and '
                  'fills them.',
              'Enter in the password field signs in.',
              'The manager is asked to save the password only after the '
                  'server accepts it. A wrong password is never offered for '
                  'saving, and leaving the page saves nothing.',
            ]),
            DocsText('Try it: if your browser has a saved password for any '
                'site, click the email field below. This demo signs nobody in, '
                'so it never asks to save.'),
            PasswordManagerDemo(),
          ],
        ),
        DocsSection(
          id: 'enterprise',
          title: 'Verify passkeys, SAML, LDAP and Ethereum sign-in',
          children: <Widget>[
            DocsTable(columns: <String>[
              'In dartvel_core',
              'Does',
            ], rows: <List<String>>[
              <String>['DVWebAuthn', 'verifyAssertion checks a passkey '
                  'signature against the stored credential'],
              <String>['DVSaml', 'validateResponse checks a SAML 2.0 response '
                  'and its signature'],
              <String>['DVLdapClient', 'connect, then authenticate a user name '
                  'and password against a directory'],
              <String>['dvVerifySiwe', 'Checks a Sign-In with Ethereum message, '
                  'its signature, domain and nonce'],
            ]),
            Bullets(<String>[
              'These run on the server, where your backend functions call them.',
              'CI runs the LDAP client against a real directory server.',
              'DVLdapClient needs dart:io, so it is not available on the web.',
            ]),
          ],
        ),
        DocsSection(
          id: 'second-factor',
          title: 'Add a second factor',
          children: <Widget>[
            DocsCode('auth-totp'),
            Bullets(<String>[
              'enrollTotp returns a secret and an otpauth:// URI for the QR '
                  'code.',
              'Nothing is active until confirmTotp accepts a code.',
              'completeSecondFactor(recoveryCode: ...) signs in with a recovery '
                  'code.',
            ]),
            DocsText('To ask for the factor before a page or a function, add '
                'mfa: DVMfa.required, or mfa: DVMfa.recent(Duration(minutes: 5)) '
                'for one entered in the last five minutes, to @DVPage or '
                '@DVBackendFunction. A generated call that is refused shows the '
                'challenge and sends the call again.'),
          ],
        ),
        DocsSection(
          id: 'codes',
          title: 'Send a code and ask for it back',
          children: <Widget>[
            DocsText('DV.Auth.code() mints the digits to send: six by '
                'default, from a secure random, with leading zeros kept.'),
            DocsCode('auth-code'),
            DocsText('DV.Auth.askForCode asks for them back, over whatever '
                'is on screen. It answers with what was typed, or null when '
                'it was dismissed; verify checks the code without closing, '
                'so a wrong one can be typed again.'),
            DocsCode('auth-ask-for-code'),
            DocsText('For a flow with a page of its own:'),
            DocsCode('auth-ask-for-code-page'),
            Bullets(<String>[
              'The field takes digits only, as many as the code has.',
              'It offers the code a phone shows above the keyboard. sentBy '
                  'says how the code went out: a mailed code (the default) is '
                  'offered from the mail app on Android, a texted one '
                  '(DVNotificationChannel.sms) from messages; iOS and the web '
                  'fill both from their one-time-code hint. A texted code is '
                  'also read from the message and submitted by itself; see '
                  'Codes sent by text below.',
              'barrierBuilder draws your own barrier behind the modal, such as '
                  'a blur. Tapping outside still dismisses it and a screen '
                  'reader still announces Dismiss, whatever you draw.',
            ]),
          ],
        ),
        DocsSection(
          id: 'sms-codes',
          title: 'Codes sent by text',
          children: <Widget>[
            DocsText('Text a code with the message carrying it as oneTimeCode. '
                'The text then ends with a line for your site, such as '
                '@shop.example.com #482913, which Chrome and Safari read to '
                'offer the code on that site and nowhere else.'),
            DocsCode('auth-sms-code'),
            DocsText('Ask for it with a field of the smsCode kind, or with '
                'askForCode and sentBy: DVNotificationChannel.sms. The field '
                'fills itself from the message and goes on as Enter would.'),
            DocsCode('auth-sms-code-field'),
            Bullets(<String>[
              'Chrome and Edge on Android read it with WebOTP, in the page the '
                  'server sends as well as after the app takes over. What the '
                  'page filled in is kept when the app takes over.',
              'The Android app reads it with the SMS User Consent API: Android '
                  'shows the one message and asks whether the app may read it. '
                  'No SMS permission. `dartvel build android` adds it for code '
                  'that asks for a texted code.',
              'iPhone, iPad and Safari offer the code from Messages above the '
                  'keyboard, which every code field already allows. Nothing to '
                  'add.',
              'Elsewhere it is the plain code field.',
              'The line uses your site address (seo.siteUrl), or the tenant\'s '
                  'own address, never the address a request names. With none '
                  'set, no line is written.',
              'In pubspec.yaml, smsCode: bindToSite: false leaves the line out, '
                  'androidAppHash adds your app\'s SMS Retriever hash, and '
                  'androidConsent: false leaves the Android reader out.',
            ]),
          ],
        ),
        DocsSection(
          id: 'external',
          title: 'Sign in with another site\'s accounts',
          children: <Widget>[
            DocsText('People who already have an account somewhere else (a '
                'partner\'s site, Google, GitHub) can sign in with it. '
                'Register the provider in a server boot step with its OAuth 2.0 '
                'endpoints and the client id and secret it gave you:'),
            DocsText('Google, GitHub, GitLab, Bitbucket, Microsoft, LinkedIn, '
                'Slack and X are ready-made. Give the address your app is '
                'served at; the client id and secret are read from the '
                'secrets GOOGLE_CLIENT_ID and GOOGLE_CLIENT_SECRET (GITHUB_..., '
                'X_... for the others) unless you pass them:'),
            DocsCode('auth-external-presets'),
            DocsText('Register https://app.example/auth/external/google/callback '
                'with Google, and the same with each provider\'s own name. X '
                'and Bitbucket give no e-mail address, so a new person '
                'connects them from an account they already have. Any other '
                'OAuth 2.0 provider is registered with its endpoints:'),
            DocsCode('auth-external-register'),
            DocsText('Your server then serves /auth/external/360/start and '
                '/auth/external/360/callback. Register the callback address '
                'with the provider. The button is a link to the start:'),
            DocsCode('auth-external-button'),
            Bullets(<String>[
              'The first sign-in opens an account here and links it to the '
                  'provider\'s id for the person. The e-mail address is not the link. '
                  'onSignedIn runs every time, with accountCreated on the first.',
              'An address that already has an account here is refused '
                  '(external_error=email_in_use). The person signs in with the '
                  'password, then follows the same link to connect the two.',
              'The person gets the same session cookie as a password sign-in, '
                  'and an account with a second factor still asks for it.',
              'A problem comes back to /login with external_error set to a '
                  'short code: cancelled, state_mismatch, provider_failed, '
                  'email_in_use, no_email. DVExternalSignIn.useSignInPage '
                  'changes the page.',
              'GET /auth/external lists the providers, for a sign-in page that '
                  'draws one button each.',
              'With availabilityUrl set, a provider that does not answer it yet '
                  'sends people back with external_error=provider_unavailable '
                  'instead of to a missing page. DVExternalSignIn.available(id) '
                  'and the list\'s available field let your page show a note.',
              'On a tenant\'s subdomain (grand.example.com) the button works '
                  'with the one callback on example.com: the provider\'s answer '
                  'is sent on to the tenant\'s host, and the person is signed in '
                  'there, with onSignedIn running as that tenant.',
            ]),
          ],
        ),
        DocsSection(
          id: 'sessions',
          title: 'List and revoke sessions',
          children: <Widget>[
            DocsCode('auth-sessions'),
            DocsText('Each DVSession has its device, when it was created and '
                'last seen, and whether it is the current one.'),
          ],
        ),
        DocsSection(
          id: 'verify-email',
          title: 'Confirm an e-mail address at sign-up',
          children: <Widget>[
            DocsText('Under dartvel.auth, a new account is mailed a link, and is tracked as '
                'unverified until it is followed. The mail goes through '
                'DV.Notifications.mail, so a sender and a provider must be '
                'configured, and the link is signed, so a signing key must '
                'be (see the next section).'),
            DocsYaml('yaml-email-verification'),
            Bullets(<String>[
              'optional, the default, sends the mail and blocks nothing. '
                  'required also holds sign-up and refuses sign-in until the '
                  'address is confirmed. off sends nothing and serves '
                  'nothing.',
              'The link opens /verify-email and spends nothing; the button on '
                  'the page does. A mail scanner that fetches every link '
                  'cannot use it up.',
              'Forged, expired, used and edited links are one answer, and the '
                  'resend form answers the same for every address.',
              'Accounts made before this existed read as unverified. Moving '
                  'an app to required asks each to confirm once.',
            ]),
            DocsCode('auth-require-verified'),
            DocsText('A provider that does not track verification passes '
                'requireVerifiedEmail: an app whose provider cannot say '
                'is not locked out.'),
          ],
        ),
        DocsSection(
          id: 'password-reset',
          title: 'Reset a forgotten password',
          children: <Widget>[
            DocsText('The sign-in form links to /forgot-password, which asks for '
                'an address and mails a signed, single-use link to '
                '/reset-password. It is on unless you turn it off, and it '
                'needs the same mail and signing key as e-mail verification.'),
            DocsYaml('yaml-password-reset'),
            Bullets(<String>[
              'Asking says the same thing for every address, sends after '
                  'answering, and is counted per address, so nothing tells '
                  'whether an address has an account.',
              'The page spends nothing when opened. A password the rules '
                  'refuse (too short, in a breach) is refused before the link '
                  'is spent, so a typo is not a dead end.',
              'Every session of the person ends on every device, and none is '
                  'issued: a reset never signs anybody in, so a second factor '
                  'is still asked for at the next sign-in.',
              'A link issued before the last password change is dead, '
                  'however the password changed.',
              'dartvel.auth.forgotPassword still points the form at your own '
                  'page. DVAuthEndpoints.install(passwordResetMail: ...) '
                  'replaces the mail.',
            ]),
          ],
        ),
        DocsSection(
          id: 'events-and-limits',
          title: 'Hear sign-ins, and limit anything',
          children: <Widget>[
            DocsText('Sign-up, sign-in, a lock-out, a password reset and a '
                'confirmed address are announced through DV.Events, so you '
                'can audit, notify or count them.'),
            DocsCode('auth-events'),
            Bullets(<String>[
              'DVLoggedIn is announced once a session can act: after the '
                  'second factor where the account has one.',
              'DVLoginFailed carries the address as typed and where it came '
                  'from. It never carries a password and never says whether '
                  'an account has the address.',
              'DVLockedOut is announced at the attempt that is refused, '
                  'before its password is tried, with when to come back.',
              'The refused sign-in answers 429 with retryAfter in seconds and '
                  'a Retry-After header, and DV.Auth throws a '
                  'DVVelocityRefusal whose message says how long to wait: '
                  '"Too many tries. Wait 15 minutes." An address with no '
                  'account gets the same answer.',
              'The server logs one auth.locked warning when a lock begins, '
                  'never the address, the client address or the password.',
              'A listener that throws is logged by type and never reaches '
                  'the person signing in.',
            ]),
            DocsText('DV.RateLimiter counts anything by a key you choose, '
                'over a sliding window, in your database where there is '
                'one, so the count is the same in every process. The '
                'sign-in limits use the same store. The rateLimit '
                'middleware and the API keys\' rate plans count in it too; '
                'pass limiter: DVRateLimiter.shared to count across '
                'processes.'),
            DocsCode('rate-limiter'),
            DocsCode('rate-limiter-named'),
            Bullets(<String>[
              'A refused attempt is not counted, so somebody who keeps '
                  'asking is let back in when the window slides.',
              'Of simultaneous attempts in one process exactly the limit gets '
                  'through. Across processes the count can overshoot by the '
                  'number of processes racing: an exact limit belongs in a '
                  'database transaction.',
              '@DVBackendFunction(rateLimit: ...) is specified and not a '
                  'parameter yet.',
            ]),
          ],
        ),
        DocsSection(
          id: 'signed-links',
          title: 'Send a link that expires, or works once',
          children: <Widget>[
            DocsText('An e-mail verification link, a password reset, a preview '
                'of an unpublished page, a one-time download: each is a route '
                'plus an expiry plus a signature. '
                'DV.FileStorage.signedRoute makes one for any route of your '
                'app, so you keep no token table and write no cleanup job.'),
            DocsCode('auth-signed-route'),
            Bullets(<String>[
              'Changing the path, any parameter or the expiry breaks the '
                  'signature, and the check compares it in constant time.',
              'once: true records the link as spent in your database, so of '
                  'any number of simultaneous requests exactly one succeeds. '
                  'Another process sees it too.',
              'Page the link opens, then post to confirm: verifySignedRoute '
                  'with consume: false looks without spending, so a mail '
                  'scanner that fetches every link cannot use it up.',
              'A refused link is the same answer whether it was forged, '
                  'expired or already used; the reason is for your logs.',
              'Keys come from DARTVEL_SIGNING_KEYS ("id:secret", at least 32 '
                  'characters; more after commas are retired keys that still '
                  'verify), or the server makes and keeps one in your '
                  'database. Rotate by putting the new key first. If the database is '
                  'down when the server starts, it still starts, with signed '
                  'links off until you restart it or set the variable.',
              'A link lives at most 30 days. The route must be a path on your '
                  'app: a host, //, a backslash or a fragment is refused.',
            ]),
          ],
        ),
        DocsSection(
          id: 'restore',
          title: 'Know who is signed in when the app starts',
          children: <Widget>[
            DocsText('The app asks the server who is signed in as it starts, '
                'in a browser after a reload as on a device. '
                'DV.Auth.currentUser is that person, and DV.Auth.user is the '
                'same as a signal a widget can watch.'),
            DocsCode('auth-signed-in-user'),
            Bullets(<String>[
              'It is one request to /auth/session. Nobody signed in, or no '
                  'network, leaves the app signed out without an error.',
              'DV.Auth.restoring is true until the answer arrives, so a page '
                  'can show neither state, and no "Sign in" flashes up.',
              'Guarded pages wait for it before sending anyone to sign in.',
              'It runs by itself. You do not call it, and calling '
                  'DV.Auth.restore() from boot code is harmless.',
              'A provider you configured yourself is not asked.',
            ]),
          ],
        ),
        DocsSection(
          id: 'hosts',
          title: 'Stay signed in across your hosts',
          children: <Widget>[
            DocsText('When dartvel.hosts serves several hosts on one '
                'registrable domain, such as example.com and '
                'tools.example.com, signing in on one signs in on all of '
                'them, and signing out on one signs out on all of them.'),
            DocsShell(<String>[
              'hosts:',
              '  example.com: {}',
              '  tools.example.com: { mount: /tools, siteUrl: https://tools.example.com }',
              'auth:',
              '  sessionScope: site            # the default; host gives each host its own',
              '  # sessionDomain: example.com  # optional, checked at build time',
            ]),
            Bullets(<String>[
              'The cookie is __Secure-dv_session for that domain, still '
                  'HttpOnly, Secure and SameSite=Lax. An app with one host '
                  'keeps __Host-dv_session.',
              'The domain comes from the Public Suffix List, so co.uk or '
                  'github.io is never used. A host on another domain, or one '
                  'that only redirects, keeps a cookie of its own.',
              'sessionScope: host gives every host its own session. '
                  'sessionDomain names the domain; the build refuses one that '
                  'is a public suffix or not above every host.',
              'A change sent from a host you do not list is refused, even '
                  'under the same domain.',
              'People already signed in stay signed in: the old cookie moves '
                  'to the new one on their next request.',
              'Every site under the domain receives the cookie. If someone '
                  'else runs a site there, use sessionScope: host.',
            ]),
          ],
        ),
        DocsSection(
          id: 'session-store',
          title: 'Choose where sessions live',
          children: <Widget>[
            DocsText('With no setting, sessions are kept in your database when '
                'the server has one and in memory when it has none. Several '
                'backend processes behind one address share sessions through '
                'the database or through Redis, so signing out on one signs '
                'out on all of them.'),
            DocsShell(<String>[
              'sessions:',
              r'  driver: redis        # memory | database | redis',
              r'  url: ${REDIS_URL}    # redis only, read from the environment',
              '  prefix: "shop:"      # redis only, default dartvel:',
            ]),
            Bullets(<String>[
              'The build refuses a driver it does not have, a Redis driver '
                  'with no url, and a password written into pubspec.yaml.',
              'The server does not start when it cannot reach the store. It '
                  'never falls back to sessions of its own, which would sign '
                  'people out whenever they reached another process.',
              'Redis holds only the hash of each token. Every record expires '
                  '90 days after it was last written, and using a session '
                  'renews it.',
              'A database driver names a table with table:.',
            ]),
          ],
        ),
        DocsSection(
          id: 'account-pages',
          title: 'Use the generated account pages',
          children: <Widget>[
            DocsTable(columns: <String>[
              'Route',
              'Page',
            ], rows: <List<String>>[
              <String>['/login', 'Sign in'],
              <String>['/sign-up', 'Sign up'],
              <String>['/account/profile', 'Profile'],
              <String>['/account/security', 'Password and second factor'],
              <String>['/account/sessions', 'Signed-in devices'],
              <String>['/account/delete', 'Delete the account'],
            ]),
            DocsYaml('yaml-auth-pages'),
            Bullets(<String>[
              'false leaves a page out. A path serves it somewhere else.',
              'pages: false removes the pages only: your own sign-in pages '
                  'still call the endpoints, so they stay.',
              'auth: false is an app with no accounts: no account page, and '
                  'every /api/auth/ route answers 404. Studio still signs '
                  'people in on its own address.',
              'signUp: false keeps sign-in and leaves out sign-up, page and '
                  'endpoint, when accounts are made some other way.',
              'deletionGraceDays, 0 to 29, is how many days a deleted account '
                  'waits before it is erased.',
            ]),
            DocsText('Every page except sign-up needs a session. Place one '
                'inside your own page with the DV.Auth widgets.'),
            DocsCode('auth-pages'),
          ],
        ),
        DocsSection(
          id: 'cross-origin',
          title: 'Send credentials to an API on another origin',
          children: <Widget>[
            DocsText('The session cookie is __Host-dv_session with SameSite=Lax, '
                'or __Secure-dv_session when your hosts share it. '
                'When the web app and the API are on different origins, allow '
                'both sides.'),
            DocsCode('auth-credentialed-origin'),
            DocsYaml('yaml-cors'),
            Bullets(<String>[
              'With allowCredentials, a wildcard origin, method or header is '
                  'refused.',
              'The content-type and CSRF headers are allowed for you.',
              'Native apps send a bearer token and need none of this.',
            ]),
          ],
        ),
        DocsSection(
          id: 'status',
          title: 'Status',
          children: <Widget>[
            DocsStatus('Authentication'),
            DocsStatus('Sessions and Account Management', missing: <String>[
              'No avatar, no way to change the name on the profile page, and passkeys are not a second factor yet.',
              'No per-tenant MFA policy.',
              'session.location is never filled in.',
            ]),
          ],
        ),
      ],
    );
