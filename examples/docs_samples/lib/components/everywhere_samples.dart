import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';

Widget fileRow(String name, void Function(String id) act) =>
    // docs:start context-menu
    DVContextMenu(
      items: const <DVMenuItem>[
        DVMenuItem(id: 'open', label: 'Open'),
        DVMenuItem(id: 'rename', label: 'Rename', shortcut: 'mod+r'),
        DVMenuItem(id: 'share', label: 'Share', children: <DVMenuItem>[
          DVMenuItem(id: 'copy-link', label: 'Copy link'),
        ]),
        DVMenuItem(id: 'delete', label: 'Delete', enabled: false),
      ],
      onSelected: act,
      child: DVText(name),
    );
// docs:end

Future<void> printInvoice(Uint8List pagePng) async {
  // docs:start printing
  final DVPrintResult result = await DV.Platform.printing.print(
    pages: <Uint8List>[pagePng],
    title: 'Invoice 42',
  );
  if (result.outcomeKnown && result.pages == 0) {
    // Cancelled in the dialog. On the web the browser does not say.
  }
  // docs:end
}
