import 'package:material_ui/material_ui.dart';

import '../components/docs.dart';
import '../dartvel_client/dartvel_client.dart';

// What this page says Cloud does is what Cloud does today. The builds band
// lists the targets Cloud really takes (its own docs: web, web-server, Android
// and Linux in a sandbox on our Linux machine; iOS, macOS and the Apple TV
// simulator on rented Macs) and names the ones it refuses (Windows is built
// and switched off; Tizen, Sony eLinux, the extensions and VS Code are
// refused before a build is queued). It never says Cloud uploads to a store:
// the API refuses a publish and says to download the artifact. Studio Pro is
// built and is part of Cloud plans, and Cloud does not deliver it yet; the
// same sentence is on /studio, and test/studio_page_test.dart holds both.
@DVPage(
  title: 'Dartvel Cloud',
  description:
      'Host your Dartvel web app on Dartvel Cloud: built from your upload or '
      'a public GitHub repository, served at its own address, deployed with '
      'no downtime. Plans from \$45 a month.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _cloudPage(BuildContext context) => DocsAnchors(
  // The CLI sends an account with no plan to #plans.
  ids: const <String>['plans'],
  builder: (BuildContext inner, Map<String, GlobalKey> keys) => ScrollToFragment(
    child: SiteScroll(<Widget>[
      const Section(
        grain: true,
        children: <Widget>[
          Eyebrow('DARTVEL CLOUD'),
          Heading(
            'Host your Dartvel web app, and build Android, Linux, macOS and web apps without setting up the toolchain.',
            level: 1,
          ),
          Bullets(<String>[
            'Upload your project or name a public GitHub repository and branch. '
                'Cloud builds it on our machines and serves it at '
                '<app>.cloud.dartvel.dev, over HTTPS.',
            'Each deploy starts beside the live one and takes traffic only once it '
                'answers. Roll back to the release before with one press.',
            'Build log, app log and this month\'s usage on each app\'s page. Firm '
                'limits, paid up front, nothing billed afterwards.',
          ]),
          Objection(
            'Is there a free plan?',
            'No. Cloud is paid up front. Building, deploying and hosting on '
                'your own machine and your own server stay free.',
          ),
          DVBox.wrapLine(<Widget>[
            PrimaryLink(
              'Start with Cloud',
              'https://cloud.dartvel.dev/sign-up',
            ),
            GhostLink('Sign in', 'https://cloud.dartvel.dev/sign-in'),
          ], spacing: 12),
        ],
      ),
      const Section(
        tint: true,
        children: <Widget>[
          Eyebrow('CLOUD BUILDS · OPEN ON PAID PLANS'),
          Heading('Build on our machines when yours cannot.'),
          Bullets(<String>[
            'Open today: web, web-server, Android (APK and App Bundle) and '
                'Linux desktop builds, run in a sandbox on our Linux machine, '
                'one build at a time.',
            'iOS, macOS and Apple TV simulator builds run on Macs. Their '
                'results are unsigned, so a device or the App Store needs '
                'your own Apple signing.',
            'Not open yet: Windows, Tizen, Sony eLinux, the extensions and VS '
                'Code. Build those on your own machine.',
          ]),
          CodeBlock(<String>[
            'export DARTVEL_CLOUD_TOKEN=...',
            'dartvel build android --cloud',
            'dartvel build web-server --cloud',
            '# on a Mac in Cloud',
            'dartvel build ios --cloud',
            '# packs the app, follows the log,',
            '# checks the download\'s SHA-256',
          ]),
        ],
      ),
      const Section(
        children: <Widget>[
          Eyebrow('SUBMIT'),
          Heading('Upload to the stores from your own machine.'),
          Bullets(<String>[
            'Cloud hands back an App Bundle or an unsigned iOS build. Uploading '
                'to Google Play or the App Store from Cloud is not open.',
            'Download the build, then run `dartvel deploy --store` on your own '
                'machine. A signed IPA needs a Mac with your Apple credentials.',
          ]),
          CodeBlock(<String>[
            'dartvel build android --cloud \\',
            '  --format aab',
            '# then, from your own machine',
            'dartvel deploy --store play',
            '# a signed IPA, on your own Mac',
            'dartvel build ios --format ipa',
          ]),
        ],
      ),
      const Section(
        tint: true,
        children: <Widget>[
          Eyebrow('UPDATES'),
          Heading('Push a fix to phones without waiting for store review.'),
          Bullets(<String>[
            'Cloud hosts signed patches for each app, with channels, staged '
                'rollout, pause and rollback.',
            'A patch is accepted only when it is signed with the key its '
                'release was built with. The private key stays on your machine.',
            'You can also serve patches from your own web-server binary, for '
                'free.',
          ]),
          CodeBlock(<String>[
            'export DARTVEL_UPDATES_TOKEN=\\',
            '\$DARTVEL_CLOUD_TOKEN',
            '# u is your app\'s update address',
            'dartvel updates release \\',
            '  --patch-source \$u \\',
            '  --public-key public.pem',
            'dartvel updates patch \\',
            '  --patch-source \$u \\',
            '  --private-key private.pem',
          ]),
        ],
      ),
      const Section(
        children: <Widget>[
          Eyebrow('CREDENTIALS'),
          Heading('Keep your keystore and signing keys off your laptop.'),
          Bullets(<String>[
            'Each key is sealed for one app, and only the machine building that '
                'app opens it.',
            'Passwords go in through standard input, so they stay out of your '
                'shell history.',
          ]),
          CodeBlock(<String>[
            'dartvel key cloud \\',
            '  android-keystore upload.jks',
            'printf %s "\$KEYSTORE_PASSWORD" |',
            '  dartvel key cloud \\',
            '  android-keystore-password -',
            '# lists what is kept, never values',
            'dartvel key cloud',
          ]),
        ],
      ),
      const Section(
        tint: true,
        children: <Widget>[
          Eyebrow('INTERNAL DISTRIBUTION'),
          Heading('Send testers a link and a QR code.'),
          Bullets(<String>[
            'A development build prints an install page and a QR code your '
                'tester scans.',
            'Android installs this way. iOS test installs need signed builds '
                'first.',
          ]),
          CodeBlock(<String>[
            'dartvel build android --cloud \\',
            '  --profile development',
          ]),
        ],
      ),
      const Section(
        children: <Widget>[
          Eyebrow('HOSTING'),
          Heading(
            'Run your web-server binary on Cloud, or on your own server.',
          ),
          Bullets(<String>[
            'On Cloud: upload the project or name a public GitHub repository and '
                'branch; Cloud builds the binary and runs it, with its data '
                'kept between releases.',
            'On your own server it is the same one file, free, with SQLite created '
                'beside it.',
          ]),
          CodeBlock(<String>[
            '# one binary: web app, admin Studio,',
            '# SQLite on first run',
            'dartvel build web-server',
          ]),
        ],
      ),
      const Section(
        tint: true,
        children: <Widget>[
          Eyebrow('WHERE IT STANDS'),
          Heading('What exists today and what is still planned.'),
          DVBox.grid(
            <Widget>[
              SiteCard(
                'The --cloud options',
                '`dartvel build`, deploy and key cloud pack your app, follow the '
                    'log and download the result.',
                built: true,
              ),
              SiteCard(
                'Hosting and a dashboard',
                'Upload a project or name a public GitHub repository; Cloud builds '
                    'it, runs it at its own address, deploys with no downtime and '
                    'rolls back.',
                built: true,
              ),
              SiteCard(
                'Web, web-server, Android and Linux builds',
                'Run in a sandbox on our Linux machine. The result is a web '
                    'folder, the server binary, an APK or App Bundle, or a Linux '
                    'app.',
                built: true,
              ),
              SiteCard(
                'iOS, macOS and Apple TV simulator builds',
                'Run on Macs we rent by the minute. A macOS app and an iOS app '
                    'come back unsigned.',
                built: true,
              ),
              SiteCard(
                'Hosted OTA patches',
                'Signed patches with channels, staged rollout, pause and '
                    'rollback, and metered against your plan.',
                built: true,
              ),
              SiteCard(
                'Windows builds',
                'Written and switched off. Build Windows apps on a Windows '
                    'machine for now.',
                built: false,
              ),
              SiteCard(
                'Tizen, Sony eLinux and extension builds',
                'Cloud refuses these before it starts. They build on your own '
                    'machine.',
                built: false,
              ),
              SiteCard(
                'Managed iOS signing',
                'Certificates and profiles issued from your App Store Connect key, '
                    'tested against a stand-in for Apple.',
                built: false,
              ),
              SiteCard(
                'Store upload from Cloud',
                'Cloud returns the build and does not upload it. No build has '
                    'been signed for or uploaded to a store from our machines.',
                built: false,
              ),
              SiteCard(
                'Builds on every push',
                'A build that starts when you push to GitHub.',
                built: false,
              ),
              SiteCard(
                'Plans and payment',
                'Sign-up, e-mail confirmation and the checkout page are built. '
                    'Live payments wait on the payment provider\'s account review, '
                    'so a plan may not be buyable yet.',
                built: false,
              ),
            ],
            columns: 3,
            spacing: 16,
          ),
          UpstreamCredits(
            ids: <String>['tvos', 'tizen', 'elinux', 'flt', 'vscode'],
          ),
        ],
      ),
      const Section(
        children: <Widget>[
          Eyebrow('STUDIO PRO'),
          Heading(
            'Studio Pro is built and comes with Dartvel Cloud plans, but Cloud does not offer it yet.',
          ),
          Bullets(<String>[
            'Figma import, revision history and team approval. Components '
                'and the frontend and backend function builders are free, in '
                'the Studio your own binary serves.',
          ]),
          GhostLink('See Studio and Studio Pro', '/studio'),
        ],
      ),
      KeyedSubtree(
        key: keys['plans'],
        child: const Section(
          tint: true,
          children: <Widget>[
            Eyebrow('PLANS'),
            Heading('Pay for what your app can use, up front.'),
            Body(
              'Pro: \$45 a month, or ₦61,500. One app with half a CPU, half a '
              'gigabyte of memory, 2 GB of storage, 100 GB of bandwidth a month '
              'and 100 build minutes a month.',
            ),
            Body(
              'Business: \$499 a month, or ₦680,500. Five apps, each with 2 CPUs, '
              '4 GB of memory, 20 GB of storage and 1 TB of bandwidth a month, '
              'and 1,000 build minutes a month.',
            ),
            Body('Enterprise: by contract.'),
            Body(
              'There is no free tier. Pay for 1, 3, 6 or 12 months at once, in '
              'naira or dollars, on the payment provider\'s checkout page. A plan '
              'does not renew by itself, so nothing is charged when it ends. '
              'Naira prices are before VAT: 7.5% VAT is added when you pay in naira.',
            ),
            Objection(
              'Can a plan surprise me with a bill?',
              'No. Every limit is firm and nothing is billed afterwards. At a '
                  'limit builds wait or the app pauses until next month or a '
                  'bigger plan.',
            ),
            DVBox.wrapLine(<Widget>[
              PrimaryLink(
                'Start with Cloud',
                'https://cloud.dartvel.dev/sign-up',
              ),
              GhostLink('Sign in', 'https://cloud.dartvel.dev/sign-in'),
            ], spacing: 12),
          ],
        ),
      ),
      const Section(
        children: <Widget>[
          Eyebrow('TODAY'),
          Heading('Build, deploy and patch from your own machine for free.'),
          CodeBlock(<String>[
            'dartvel build android',
            'dartvel deploy \\',
            '  --store firebase-app-distribution',
            'src=https://example.com/updates',
            'dartvel updates patch \\',
            '  --patch-source \$src',
          ]),
          Objection(
            'Will I need Cloud to ship my app?',
            'No. Local builds, store uploads, OTA from your own binary and '
                'hosting your app yourself stay free, and Cloud never gates them.',
          ),
          DVBox.wrapLine(<Widget>[
            PrimaryLink('Create your first app', '/docs'),
            GhostLink('See what works today', '/features'),
          ], spacing: 12),
        ],
      ),
    ], spacing: 0),
  ),
);
