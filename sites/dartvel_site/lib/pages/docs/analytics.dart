import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

// Analytics and consent as one flow: declare consent, turn on counting, mark
// what matters, send conversions to vendors, read the counts, erase a person.
// Every key and name below is read from packages/dartvel_core/lib/src/analytics
// (consent.dart, interactions.dart, interactions_store.dart,
// analytics_runtime.dart, product_analytics.dart) and CHANGELOG.md.
@DVPage(
  title: 'Analytics and consent',
  description:
      'Count visits and clicks on your own server, with the visitor consent.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsAnalyticsPage(BuildContext context) => const DocsArticle(
  page: DVRoutes.docsanalytics,
  lead: <String>[
    'Count visits, clicks and referrers on your own server, only after '
        'the visitor agrees. Before that nothing is stored or sent, and that '
        'includes a session entry.',
    'This page follows one flow, from the consent policy to the counts '
        'in Studio and the erasure of a person\'s data.',
  ],
  sections: <DocsSection>[
    DocsSection(
      id: 'consent',
      title: 'Declare consent before counting anything',
      children: <Widget>[
        DocsShell(<String>[
          '# pubspec.yaml',
          'dartvel:',
          '  analytics:',
          '    consent:',
          '      version: "2026-12-04"',
          '      categories:',
          '        essential: { required: true }',
          '        analytics: { default: denied }',
          '        marketing: { default: denied, tracking: true }',
          '      banner:',
          '        title: We value your privacy',
          '        body: We count visits to improve this site.',
          '        privacyUrl: /privacy',
        ]),
        Bullets(<String>[
          'The build refuses `dartvel.analytics` with no consent policy, '
              'and a policy with no version. A changed version makes the '
              'banner ask again, because a choice made under another '
              'version is not consent to this one.',
          'A category is denied until the visitor grants it. A required '
              'category is always granted and never asked, so it cannot '
              'default to denied. `tracking: true` marks a category that '
              'follows people across other companies\' apps and sites. On '
              'iOS it is granted only when App Tracking Transparency '
              'allows it.',
          'The generated app shows a compact consent banner at the bottom '
              'of every page, in your theme, with Accept all, Reject all '
              'and Settings drawn alike, and a settings page. The '
              'banner\'s title, body, privacy link and button labels are '
              'yours. A choice is remembered, so the banner asks once.',
          'Each choice is an append-only record of the install, the '
              'user, the policy version, what was asked and what was '
              'answered. A grant that cannot be written is not applied. '
              'A withdrawal that cannot be written still stops '
              'collection.',
        ]),
      ],
    ),
    DocsSection(
      id: 'hosts',
      title: 'One choice across hosts',
      children: <Widget>[
        DocsText(
          'A browser keeps consent per origin, so a visitor who '
          'accepted on example.com would be asked again on '
          'tools.example.com. Set `consent.domain` and the latest '
          'choice also travels in a first-party `dv_consent` cookie '
          'for that domain.',
        ),
        DocsShell(<String>[
          'dartvel:',
          '  analytics:',
          '    consent:',
          '      domain: example.com',
        ]),
        Bullets(<String>[
          'The cookie is Secure over https, SameSite=Lax and lasts a '
              'year. Each host adopts it into its own consent records as '
              'it loads.',
          'The newest choice wins, so a withdrawal on one host reaches '
              'the others. A choice under another policy version is not '
              'consent, and a category the policy does not declare is '
              'dropped.',
          'A public suffix such as co.uk is refused when the app is '
              'generated.',
        ]),
      ],
    ),
    DocsSection(
      id: 'interactions',
      title: 'Count visits, clicks and referrers',
      children: <Widget>[
        DocsShell(<String>[
          'dartvel:',
          '  analytics:',
          '    interactions:',
          '      retentionDays: 395   # daily counts',
          '      # sampleCap: 500, category: analytics, pageViews: true,',
          '      # clicks: true, respectDoNotTrack: true,',
          '      # googleAnalytics: true, exclude: [/admin]',
        ]),
        Bullets(<String>[
          'Every page the shell shows is a page view. Every DVNavLink '
              'and every control with `.onTap()` is a click, named by its '
              'tooltip or its words, with the page it was on and where it '
              'goes. The first page of a session also carries the '
              'referring site and the utm_source, utm_medium and '
              'utm_campaign of the link, once.',
          'Nothing is counted until the visitor grants the category '
              '(`analytics` unless you name another, and the policy must '
              'declare it). Withdrawing '
              'drops the queue and the session at once. Do Not Track and '
              'Global Privacy Control count as no; '
              '`respectDoNotTrack: false` turns that off.',
          'Routes lose their ids and links lose their query. A mailto:, '
              'tel: or sms: link keeps only its scheme. A name holding '
              'an email address or a phone number is dropped. Form '
              'contents are never read.',
          'Counting never holds up a visitor. A press on a booking or '
              'outbound link opens its destination inside the tap, and '
              'the count is queued and sent afterwards.',
        ]),
        DocsText(
          'Mark what matters on the control. A page can override '
          'the app.',
        ),
        DocsShell(<String>[
          "DVText('Book on WhatsApp').onTap(openWhatsApp).track('book_whatsapp');",
          "DVNavLink.external(whatsappLink, track: 'book_whatsapp', child: ...);",
          "DVText('Delete account').onTap(confirm).untracked();",
          '@DVPage(analytics: DVPageAnalytics.off)       // counts nothing',
          '@DVPage(analytics: DVPageAnalytics(clicks: false)) // only the view',
        ]),
        Bullets(<String>[
          'Batches go to `<api>/_dartvel/analytics/collect`, by '
              'sendBeacon when the page is hidden. The server cleans '
              'them again and budgets each client.',
          'They are kept as daily counts by route, element, destination '
              'and referrer for `retentionDays` (395 by default), plus a '
              'capped raw sample (`sampleCap`, 500 a day by default) for '
              'at most 30 days.',
          'A count of distinct rows is capped per day, so a client that '
              'invents a route per request folds into one row.',
        ]),
      ],
    ),
    DocsSection(
      id: 'events',
      title: 'Track typed events and conversions',
      children: <Widget>[
        Bullets(<String>[
          'An event is a class that extends DVAnalyticsEvent and '
              'declares its name, its consent category and its '
              'properties. `DV.Analytics.track(event)` drops it at the '
              'call when the category is denied, so granting later does '
              'not send it.',
          'An event that names a `@DVModel.sensitiveField()` is refused '
              '(DV-ANALYTICS-004). Each event name is capped per session '
              'by `dartvel.analytics.sessionCap`, 1000 by default.',
          'Standard events carry Google Analytics\' recommended names: '
              'DVViewItem, DVAddToCart, DVBeginCheckout, DVPurchase, '
              'DVSignUp, DVLogin and DVGenerateLead. A value needs an ISO '
              '4217 currency, and a purchase needs a transaction id.',
          'Where a visitor came from (utm_source, utm_medium, '
              'utm_campaign, utm_content, utm_term, utm_id, fbclid, '
              'gclid, the referring site and the landing path) is kept '
              'as `DV.Analytics.attribution`, a first touch for 90 days '
              'and a last touch. With a consent policy it is held in '
              'memory until the category is granted and removed on a '
              'refusal.',
        ]),
        DocsShell(<String>[
          "DV.Analytics.track(DVGenerateLead(leadSource: 'contact form'));",
          'await sendContactForm(form, attribution: DV.Analytics.attribution);',
        ]),
      ],
    ),
    DocsSection(
      id: 'vendors',
      title: 'Send the same events to Google Analytics and Meta',
      children: <Widget>[
        Bullets(<String>[
          'The dartvel_google_analytics and dartvel_meta_pixel modules '
              'listen to `DV.Analytics.track`. Each waits for its own '
              'consent category, and Google Analytics starts under '
              'Consent Mode v2 with every storage denied until the '
              'category is granted.',
          'With the Google Analytics module mounted, the clicks above go '
              'to GA4 too, as click, outbound_click (with link_domain) '
              'and each named event under its own name. '
              '`googleAnalytics: false` under interactions stops that.',
          'Module setup, secrets, the origins each one adds to your page '
              'policy and a checkout example are on the Modules page.',
        ]),
        GhostLink('Modules', '/docs/modules'),
      ],
    ),
    DocsSection(
      id: 'read',
      title: 'Read the counts',
      children: <Widget>[
        Bullets(<String>[
          'Studio has an Analytics screen at /__studio/analytics: '
              'visits, page views, clicks, named events per 100 visits, '
              'top pages, top clicks, referrers and each day, for the '
              'last 7, 30 or 90 days.',
          '/__studio/api/analytics/export downloads the counts as JSON.',
          '`DVInteractionSettings.privacyNotice()` writes the paragraphs '
              'for your privacy page from the settings in force: what is '
              'counted, for how long and where.',
        ]),
        GhostLink('Studio guide', '/docs/studio'),
      ],
    ),
    DocsSection(
      id: 'erase',
      title: 'Export, erase and turn it off',
      children: <Widget>[
        Bullets(<String>[
          'The privacy calls (`DV.Privacy`) export and erase a person\'s '
              'typed events, their unsent events and their consent '
              'records. Consent records are kept under a pseudonym with '
              'their personal fields removed, as evidence that consent '
              'existed and that the erasure ran (DV-PRIVACY-010).',
          'The interaction counts carry no user id, install id or '
              'address, so no privacy adapter reads them. They are '
              'removed by the retention setting.',
          '`DARTVEL_OFF=analytics` in the server\'s environment turns '
              'off every analytics module (Meta Pixel and Google '
              'Analytics): no vendor script loads and the server forwards '
              'nothing. It needs a restart and no rebuild. It does not '
              'stop the first-party counts; remove `interactions` or use '
              '`DVPageAnalytics.off` for that.',
        ]),
        GhostLink('Privacy: export and erase', '/docs/privacy'),
      ],
    ),
    DocsSection(
      id: 'ads',
      title: 'Ads: AdSense and AdMob',
      children: <Widget>[
        DocsShell(<String>[
          '# pubspec.yaml',
          'dartvel:',
          '  analytics:',
          '    consent:',
          '      version: "2026-12-04"',
          '      categories:',
          '        ads: { default: denied, tracking: true }',
          '  ads:',
          '    consent: ads',
          '    adsense: { publisherId: ca-pub-1234567890123456 }',
          '    admob:',
          '      androidAppId: ca-app-pub-1234567890123456~1111111111',
          '      iosAppId: ca-app-pub-1234567890123456~2222222222',
        ]),
        DocsText(
          'Place an ad with `DVAdSlot(adsenseSlot: \'1234567890\', '
          'height: 90)` anywhere on a page. It is the same widget on '
          'every target.',
        ),
        Bullets(<String>[
          'A slot always takes its height plus one caption line, '
              '"Advertisement", so the page does not move when an ad '
              'arrives. Before the visitor has chosen it is that empty, '
              'labelled box, and that is all the server-rendered page '
              'holds. Ads are loaded in the browser or on the device, '
              'never on the server.',
          'Nothing loads before the visitor answers the `ads` category. '
              'Yes gives personalised ads. No gives non-personalised ads. '
              'Every ad has an "Ad choices" link to change the answer.',
          'The build checks every ID by its shape and names the key. It '
              'stops with DV-ADS-001 when `consent` names a category the '
              'consent policy does not declare.',
          'On Android and iOS the build writes the AdMob app ID into the '
              'manifest and Info.plist for you. The banner comes from the '
              'Google Mobile Ads SDK, which the Google ads module '
              '(`dartvel add google-ads`) links: no native folder is edited. '
              'Debug builds always show test ads; release builds the '
              'configured ones.',
          'Ads off for a paying member: `DV.Ads.adsOff = true`, kept on the '
              'device. Every slot then takes no space and asks for nothing, '
              'and the Google ads and SigmaDev SSP ads modules read the same switch.',
          'Another source where Google cannot show an ad: '
              '`DVAdSlot(fallback: (context) => ...)` draws it in the same '
              'space on desktop and embedded targets, and when Google reports '
              'no ad for the view.',
          'Asking with a banner of your own: call `DV.Ads.choose('
              'personalised: true)` or `false` from its buttons. Without a '
              'consent category the answer is kept on the device for 12 '
              'months. In the EU, the UK and Switzerland Google needs a '
              'certified consent tool for personalised ads; pass its answer '
              'to `DV.Ads.useConsent(...)`.',
        ]),
      ],
    ),
    DocsSection(
      id: 'status',
      title: 'Status',
      children: <Widget>[
        DocsStatus(
          'Product Analytics and Consent',
          missing: <String>[
            'Typed events from the app stay in the device\'s own database. '
                'No backend endpoint receives them, so your server\'s store '
                'holds only events tracked in the server process. Page '
                'views and clicks do reach your server.',
            'There is no PostHog or Mixpanel adapter, only the sink '
                'interface. Google Analytics 4 and Meta Pixel are the '
                'first-party modules.',
            'The settings page text is fixed English and opens with no URL '
                'of its own. The banner\'s words are yours.',
            'Retention and cohorts are not built, and funnels are computed '
                'in Dart over all stored events.',
            'The App Tracking Transparency binding has not been run on a '
                'device or simulator, and `dartvel build` does not write '
                'NSUserTrackingUsageDescription.',
            'A click on the server-rendered page before the app has taken '
                'over is not counted. Phones and desktops send in batches '
                'every few seconds, with no send when the app goes to the '
                'background yet. The Studio screen has no chart and no date '
                'picker.',
          ],
        ),
      ],
    ),
  ],
);
