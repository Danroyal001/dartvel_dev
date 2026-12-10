import 'package:material_ui/material_ui.dart';

import '../../components/docs_changelog.dart';
import '../../components/site.dart';
import '../../dartvel_client/dartvel_client.dart';

// The release list is generated from CHANGELOG.md by
// tool/changelog_reference.dart, and test/docs_changelog_test.dart fails when
// it is stale. Nothing on this page is typed per release.
@DVPage(
  title: 'Dartvel changelog',
  description:
      'What changed in each Dartvel release since 3.47.0, newest '
      'first, with its date and the breaking changes marked.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsChangelogPage(BuildContext context) => DocsArticle(
  page: DVRoutes.docschangelog,
  lead: const <String>[
    'What changed in each release since 3.47.0, newest first.',
    'This page is generated from CHANGELOG.md in the repository, one line '
        'for each entry. Breaking changes are marked.',
  ],
  sections: <DocsSection>[
    const DocsSection(
      id: 'about',
      title: 'Where the full notes are',
      children: <Widget>[
        Bullets(<String>[
          'Each entry here is the first sentence, or the bold lead-in, of '
              'the entry in CHANGELOG.md. The file has the reasons, the '
              'numbers and the files each change touched.',
          'Releases before 3.47.0 were numbered 0.x. They are in '
              'CHANGELOG.md and on the releases page.',
          'Moving a project to a release is on the upgrading page.',
        ]),
        DVBox.wrapLine(
          <Widget>[
            ExternalLink('Releases on GitHub', kReleasesUrl),
            ExternalLink('The full CHANGELOG.md', _changelogUrl),
            GhostLink('Upgrading and version numbers', '/docs/upgrading'),
          ],
          spacing: 20,
          crossAlign: .center,
        ),
      ],
    ),
    for (final DocsChangelogRelease release in kChangelog)
      DocsSection(
        id: 'v${release.version.replaceAll('.', '-')}',
        title: '${release.version}, ${release.date}',
        children: <Widget>[
          for (final DocsChangelogItem item in release.items)
            if (item.breaking) DocsNote('Breaking change', item.summary),
          if (release.items.any((DocsChangelogItem item) => !item.breaking))
            Bullets(<String>[
              for (final DocsChangelogItem item in release.items)
                if (!item.breaking) item.summary,
            ]),
        ],
      ),
  ],
);

/// The full changelog in the repository.
const String _changelogUrl =
    'https://github.com/Danroyal001/dartvel_dev/blob/main/CHANGELOG.md';
