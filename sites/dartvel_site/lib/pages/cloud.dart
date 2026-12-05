import 'package:material_ui/material_ui.dart';

import '../components/docs.dart';
import '../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel Cloud',
  description:
      'Host your Dartvel web app on Dartvel Cloud: built from your upload or '
      'GitHub, served at its own address, deployed with no downtime. Plans from '
      '\$45 a month.',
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
              'Host your Dartvel web app: upload it or name a GitHub repository, and Cloud builds it and runs it.',
              level: 1,
            ),
            Bullets(<String>[
              'Your app is built on our machines and served at its own address, '
                  '<app>.cloud.dartvel.dev, over HTTPS.',
              'Each deploy starts beside the live one and takes traffic only once it '
                  'answers. Roll back to the release before with one press.',
              'Build log, app log and this month\'s usage on each app\'s page. Firm '
                  'limits, paid up front, nothing billed afterwards.',
            ]),
            DVBox.wrapLine(<Widget>[
              PrimaryLink('Start with Cloud', 'https://cloud.dartvel.dev/sign-up'),
              GhostLink('Sign in', 'https://cloud.dartvel.dev/sign-in'),
            ], spacing: 12),
          ],
        ),
        const Section(
          tint: true,
          children: <Widget>[
            Eyebrow('CLOUD BUILDS · NOT OPEN YET'),
            Heading('Builds for Android, iOS, Apple TV, Samsung TVs and more from any computer.'),
            Bullets(<String>[
              'Add --cloud to `dartvel build`: it packs your app, follows the log and '
                  'downloads the result, checked against its SHA-256.',
              'Our build machines do not take these builds from customers yet. '
                  'Hosting, above, builds and runs web apps today.',
            ]),
            CodeBlock(<String>[
              'export DARTVEL_CLOUD_TOKEN=...',
              '# a signed TPK, no Tizen Studio here',
              'dartvel build tizen --cloud',
              '# on a macOS worker',
              'dartvel build tvos --cloud',
              '# the extension and its web build',
              'dartvel build vscode --cloud',
              '# on a macOS worker',
              'dartvel build ios --cloud',
            ]),
          ],
        ),
        const Section(
          children: <Widget>[
            Eyebrow('SUBMIT'),
            Heading(
              'Build and upload to Google Play or the App Store in one step.',
            ),
            Bullets(<String>[
              'Google Play gets an App Bundle, and the App Store a signed IPA.',
              'Your iOS build is signed on a Mac with the certificate you keep in '
                  'Cloud.',
            ]),
            CodeBlock(<String>[
              'dartvel deploy --store play --cloud',
              'dartvel deploy --cloud \\',
              '  --store testflight',
              '# the same IPA on your own Mac, free',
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
              'Cloud serves your patches, and devices check for them without a '
                  'token.',
              'You can also serve patches from your own web-server binary, for '
                  'free.',
            ]),
            CodeBlock(<String>[
              'export DARTVEL_UPDATES_TOKEN=\\',
              '\$DARTVEL_CLOUD_TOKEN',
              'u=https://cloud.dartvel.dev/updates',
              'dartvel updates patch \\',
              '  --patch-source \$u/<account>/<app>',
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
            Heading('Run your web-server binary on Cloud, or on your own server.'),
            Bullets(<String>[
              'On Cloud: upload the project or name its GitHub repository; Cloud builds '
                  'the binary and runs it, with its data kept between releases.',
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
            Eyebrow('WORKFLOWS'),
            Heading('Chain the build and the upload in one run.'),
            Bullets(<String>[
              'A cloud build publishes when it succeeds.',
              'Runs on every push are planned.',
            ]),
            CodeBlock(<String>[
              '# the worker prints the upload',
              'dartvel deploy --cloud --dry-run \\',
              '  --store firebase-app-distribution',
            ]),
          ],
        ),
        const Section(
          children: <Widget>[
            Eyebrow('WHERE IT STANDS'),
            Heading('What exists today and what is still planned.'),
            DVBox.grid(<Widget>[
              SiteCard(
                'The --cloud options',
                '`dartvel build`, deploy and key cloud pack your app, follow the '
                    'log and download the result.',
                built: true,
              ),
              SiteCard(
                'Ten targets built end to end',
                'Android, Fire OS, iOS, Apple TV, Tizen, Sony eLinux, terminal apps, '
                    'and Chrome, Firefox and VS Code extensions, each built by a '
                    'worker in our CI and checked when it came back.',
                built: true,
              ),
              SiteCard(
                'macOS, Windows, Linux and web on Cloud',
                'Cloud takes these builds. Our CI has not built them end to end yet.',
                built: false,
              ),
              SiteCard(
                'Hosted build machines',
                'The service and its workers are written and run in our CI. No '
                    'machines take customer builds yet.',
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
                'The App Bundle and an unsigned iOS archive build today. No '
                    'build has been signed for or uploaded to a store from our '
                    'machines yet.',
                built: false,
              ),
              SiteCard(
                'OTA patches on Cloud',
                'A patch source for each app, with your Cloud token to publish.',
                built: false,
              ),
              SiteCard(
                'Hosting and a dashboard',
                'Upload a project or name a GitHub repository; Cloud builds it, runs '
                    'it at its own address, deploys with no downtime and rolls back.',
                built: true,
              ),
              SiteCard(
                'Plans and payment',
                'Sign up, confirm your e-mail, pay by card, bank transfer or USSD in '
                    'naira or dollars, and your plan starts. Receipts on your account.',
                built: true,
              ),
            ], columns: 3, spacing: 16),
            UpstreamCredits(
              ids: <String>['tvos', 'tizen', 'elinux', 'flt', 'vscode'],
            ),
          ],
        ),
        const Section(
          tint: true,
          children: <Widget>[
            Eyebrow('STUDIO PRO'),
            Heading('Studio Pro is planned for Dartvel Cloud plans.'),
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
            children: <Widget>[
              Eyebrow('PLANS'),
              Heading('Pay for what your app can use, up front.'),
              Body(
                'Pro: \$45 a month, or ₦61,500. One app with half a CPU, 512 MB '
                'of memory, 2 GB of storage, 100 GB of bandwidth a month and 100 '
                'build minutes a month.',
              ),
              Body(
                'Business: \$499 a month, or ₦680,500. Five apps, each with 2 CPUs, '
                '4 GB of memory, 20 GB of storage and 1 TB of bandwidth a month, '
                'and 1,000 build minutes a month.',
              ),
              Body('Enterprise: by contract.'),
              Body(
                'There is no free tier and nothing is billed afterwards: at a limit '
                'builds wait or the app pauses until next month or a bigger plan. '
                'Pay for 1, 3, 6 or 12 months by card, bank transfer or USSD. '
                'Prices are before VAT; customers in Nigeria pay 7.5% VAT on top.',
              ),
              DVBox.wrapLine(<Widget>[
                PrimaryLink('Start with Cloud', 'https://cloud.dartvel.dev/sign-up'),
                GhostLink('Sign in', 'https://cloud.dartvel.dev/sign-in'),
              ], spacing: 12),
            ],
          ),
        ),
        const Section(
          tint: true,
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
