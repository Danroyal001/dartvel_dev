import 'package:material_ui/material_ui.dart';

import '../dartvel_client/dartvel_client.dart';

// docs:start seo-card-page
// What this page sets wins over dartvel.seo.card; what it leaves unset is the
// app's, then the default.
@DVPage(
  title: 'Launch week',
  description: 'Five new features in five days. Today: offline sync.',
  card: DVSeoCard(
    eyebrow: 'Launch week',
    headline: 'Offline sync, in one line',
    layout: DVSeoCardLayout.fullBleed,
  ),
)
Widget _launchPage(BuildContext context) => const DVText('Launch week');
// docs:end

// docs:start seo-card-builder
// A card drawn by your own widget, in the app's theme, through the same
// capture as every page. On one page: DVSeoCard(builder: launchCard).
// For every page, set the template in a boot function:
//   @DVBoot() void _cards(DVBoot boot) { DVSeoCardView.template = launchCard; }
Widget launchCard(BuildContext context, DVSeoCardContent card) => DVBox.list(<Widget>[
      DVText(card.eyebrow ?? card.siteName).fontSize(28).fontWeight(.w700),
      DVText(card.headline).fontSize(72).fontWeight(.w800),
    ]).padding(64).backgroundColor(Theme.of(context).colorScheme.surface);
// docs:end
