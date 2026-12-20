import 'package:material_ui/material_ui.dart';

import '../dartvel_client/dartvel_client.dart';
import 'site.dart';

/// One section of Studio, with the picture taken of it.
///
/// The site showed five screenshots of a Studio that has ten sections, so a
/// visitor could see the page builder and had to take the rest on trust.
/// Every picture here was taken by `dartvel capture studio` against a running
/// web-server binary, which is also what keeps them from going stale: a
/// section added today is photographed today.
class const StudioSection({
  /// What the rail calls it.
  required final String label,

  /// The picture, under assets/studio_shots/sections.
  required final String asset,

  /// One line about what it is for.
  required final String summary,

  /// What a screen reader says in place of the picture.
  required final String alt,
});

/// How many screens Studio's server serves, one address each. Held to
/// `dvStudioScreens` in packages/dartvel_core by test/studio_sections_test.dart,
/// so a screen added to Studio cannot leave the page counting one too few.
const int kStudioScreenCount = 15;

/// When the pictures in [kStudioSections] were taken. Nothing retakes them
/// automatically (the workflow that did cannot run while GitHub Actions is
/// billing-locked), so the page says the date instead of implying they are
/// current. Change it only together with the files.
const String kStudioShotsDate = '28 September 2026';

/// Studio's own parity file, which counts every feature against Figma,
/// Webflow, Bubble and Power Apps and names the file behind each verdict.
const String kStudioParityUrl =
    'https://github.com/Danroyal001/dartvel_dev/blob/main/docs/studio/PARITY.md';

/// The verdicts in docs/studio/PARITY.md, counted from its four tables.
/// test/studio_sections_test.dart counts the file again and fails when these
/// drift from it.
const int kStudioParityDone = 18;
const int kStudioParityPartial = 30;
const int kStudioParityMissing = 15;

/// Every section the free Studio in a web-server binary shows, in rail order.
const List<StudioSection> kStudioSections = <StudioSection>[
  StudioSection(
    label: 'Pages',
    asset: 'assets/studio_shots/sections/pages.png',
    summary:
        'Every page: the ones in your code, marked Code, and the ones '
        'built in Studio. A page from your code opens read-only until you '
        'choose to edit it, and Restore compiled page takes the edit back. '
        'Beside them, how many pages are stored and when Studio last deployed.',
    alt:
        'The Pages section of Studio: a page list, a Create page field, and '
        'an overview with counts for pages, sections and the last deploy',
  ),
  StudioSection(
    label: 'Data',
    asset: 'assets/studio_shots/sections/data.png',
    summary:
        'Every data model in the app with its field count, and the '
        'records in each one. New data models are designed here, with field '
        'types, rules, relations, indexes and access. A module\'s models are '
        'listed under the module they came from.',
    alt:
        'The Data section listing Order, Product, User and notes.Memo, with '
        'one model open and its records in a table',
  ),
  StudioSection(
    label: 'Site map',
    asset: 'assets/studio_shots/sections/site-map.png',
    summary:
        'Every address the app answers, the page that answers it and the '
        'file it is declared in, including the pages a mounted module brings.',
    alt:
        'The Site map section: a table of addresses, pages and the file each '
        'is declared in',
  ),
  StudioSection(
    label: 'Frontend',
    asset: 'assets/studio_shots/sections/frontend.png',
    summary:
        'The frontend function builder, and the frontend functions this '
        'app has. What a button does, built from steps; the Backend picture '
        'below shows one open. Free, in the Studio your own binary serves.',
    alt:
        'The Frontend section of Studio listing a frontend function, with '
        'Create function above it',
  ),
  StudioSection(
    label: 'Backend',
    asset: 'assets/studio_shots/sections/backend.png',
    summary:
        'The backend function builder, and the backend functions your '
        'code already declares listed by the address each answers. Also free.',
    alt:
        'The Backend section with the function builder and the functions the '
        'project declares in code',
  ),
  StudioSection(
    label: 'Modules',
    asset: 'assets/studio_shots/sections/modules.png',
    summary:
        'The modules this app mounts: where each is served, where it came '
        'from, how many pages it brings and whose tables it uses. Switch one '
        'on or off, remove it with its data, or open its settings. One that '
        'failed to mount says so, with the reason.',
    alt:
        'The Modules section showing a mounted notes module and a Marketplace '
        'card marked Not open yet',
  ),
  StudioSection(
    label: 'Tasks',
    asset: 'assets/studio_shots/sections/tasks.png',
    summary:
        'The background tasks the build found, the queue each runs on and '
        'the file it is declared in.',
    alt: 'The Tasks section listing background tasks with their queues',
  ),
  StudioSection(
    label: 'Queue',
    asset: 'assets/studio_shots/sections/queue.png',
    summary: 'What is waiting, what is running and what failed, per queue.',
    alt: 'The Queue section of Studio',
  ),
  StudioSection(
    label: 'Cache',
    asset: 'assets/studio_shots/sections/cache.png',
    summary:
        'The cache tags on this server and the keys under each, with a '
        'button that revalidates one and says how many keys it dropped.',
    alt: 'The Cache section listing cache tags and the keys under them',
  ),
  StudioSection(
    label: 'Team',
    asset: 'assets/studio_shots/sections/team.png',
    summary:
        'Who may open Studio. Signing up to your app is not signing up to '
        'its admin, so every grant is made here by address.',
    alt: 'The Team section of Studio, listing the accounts granted access',
  ),
];

/// One section's picture with its name and what it is for.
///
/// Plain strings instead of a [StudioSection]: the generated widget class
/// declares its parameters as fields, and a type from this file is not in
/// scope there unless a page happens to import it -- which is a dependency
/// on something a page has no reason to keep.
@DVFunctionalWidget()
Widget _studioSectionShot(
  BuildContext context,
  String asset,
  String label,
  String summary,
  String alt,
) => DVBox.list(
  <Widget>[
    StudioShot(asset, alt),
    Prose(
      label,
      const DVModifier()
          .fontSize(17)
          .fontWeight(.w700)
          .color(Palette.of(context).ink),
    ),
    Prose(
      summary,
      const DVModifier()
          .fontSize(14)
          .color(Palette.of(context).muted)
          .lineHeight(1.55),
    ),
  ],
  spacing: 8,
  crossAlign: .start,
);

/// Every section, one after another.
///
/// A widget rather than a loop written into the page, because the page body
/// is one const expression and a `for` element cannot be const. The list is
/// [kStudioSections] either way.
@DVFunctionalWidget()
Widget _studioSectionGallery(BuildContext context) => DVBox.list(
  <Widget>[
    for (final StudioSection section in kStudioSections)
      StudioSectionShot(
        section.asset,
        section.label,
        section.summary,
        section.alt,
      ),
  ],
  spacing: 36,
  crossAlign: .start,
);
