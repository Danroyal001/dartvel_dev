import 'package:material_ui/material_ui.dart';

import '../../components/versus.dart';
import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title:
      'Dartvel compared with Flutter, Next.js, FlutterFlow, Supabase, '
      'Firebase, Expo, Laravel and more',
  description:
      'How Dartvel compares with the tools people already use: Flutter, '
      'Next.js, FlutterFlow, Supabase, Firebase, Expo for Flutter, Laravel '
      'for Dart and Flutter, Hasura for Flutter, Ruby on Rails for Flutter, '
      'Bubble, PocketBase, Qt and Power Apps. Each page says where the '
      'other one wins and the date its claims were last checked.',
  showAppBar: false,
  sitemap: DVPageSitemap(
    priority: 0.8,
    changeFrequency: DVSitemapChangeFrequency.monthly,
  ),
)
@pragma('vm:entry-point')
Widget _vsIndexPage(BuildContext context) => SiteScroll(<Widget>[
  const Section(
    grain: true,
    children: <Widget>[
      Eyebrow('COMPARED'),
      Heading('Dartvel next to the tools you already know.', level: 1),
      Body(
        'Each page puts Dartvel next to a tool you might use instead, in '
        'the words that tool uses about itself. Each page ends with where '
        'the other tool is still ahead. Each page also gives the date its '
        "claims were last checked against the other project's own docs, "
        'with links, so you can tell when a page is out of date.',
      ),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      const Eyebrow('THE PAGES'),
      Heading('${kVersusPages.length} comparisons.'),
      DVBox.grid(
        <Widget>[
          for (final VersusPage page in kVersusPages)
            SiteCard(page.phrase, page.summary, href: page.path),
        ],
        columns: 3,
        spacing: 16,
      ),
    ],
  ),
  const Section(
    children: <Widget>[
      Eyebrow('ALSO ASKED'),
      Heading('Can I build a Flutter app without a Mac?'),
      Body(
        'Mostly, yes. Only iOS, macOS and Apple TV builds need a Mac, '
        'and there are ways to make those without buying one.',
      ),
      DVBox.wrapLine(<Widget>[
        PrimaryLink('Flutter without a Mac', '/flutter-without-a-mac'),
        GhostLink('What ships today', '/features'),
      ], spacing: 12),
    ],
  ),
], spacing: 0);
