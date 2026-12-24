/// The notes module's main library. The server and the client both load it,
/// so it imports no Flutter.
library;

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart' show DV;

/// Runs the first time the module is switched on, and again after it was
/// removed and switched back on.
Future<void> installNotes(DVModule module) async {
  final int perPage = module.settings.get<int>('notesPerPage') ?? 20;
  DV.ObservabilityAndLogging
      .log('notes installed at ${module.mountPath}, $perPage per page', tag: 'notes');
}

/// Runs when the module is removed, before the framework deletes its Memo
/// records: the place to archive them or tidy anything kept elsewhere.
Future<void> uninstallNotes(DVModule module) async {
  DV.ObservabilityAndLogging.log('notes removed', tag: 'notes');
}
