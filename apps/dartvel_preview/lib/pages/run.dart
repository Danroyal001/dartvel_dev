import 'package:material_ui/material_ui.dart';

import '../dartvel_client/dartvel_client.dart';
import '../interpreter/preview_project_view.dart';

/// A project from `dartvel dev`, run in this build's interpreter. `?link=` is
/// the Dartvel Preview link; its pairing names the dev server and the key its
/// connection is pinned to.
@DVPage(title: 'Dartvel Preview', showAppBar: false)
@pragma('vm:entry-point')
Widget _runPage(BuildContext context) {
  final String asked =
      GoRouterState.of(context).uri.queryParameters['link'] ?? '';
  DVPreviewAppLink? link;
  DVDevClientPairing? pairing;
  try {
    link = DVPreviewAppLink.parse(asked);
    final Uri? pairingLink = link.pairing;
    pairing = pairingLink == null ? null : DVDevClientPairing.parse(pairingLink);
  } on FormatException {
    pairing = null;
  }
  if (pairing == null) {
    return Scaffold(
      body: Center(
        child: DVText('That link does not pair with a dartvel dev.').padding(24),
      ),
    );
  }
  return PreviewProjectView(
    key: ValueKey<String>(asked),
    source: PreviewDevServerSource(pairing, label: link!.label),
  );
}
