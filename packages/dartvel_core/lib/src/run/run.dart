library dartvel_core.run;

import 'entry.dart';

/// Starts a Dartvel process. The future completes when the process shuts down.
static Future<void> run([List<String> args = const <String>[]]) async {
  // Step 1 of the build: the backend facade and entry mechanism.
  // Phase 1: guarded zone (simplified for this step).
  // Phase 3: providers/modules (placeholder).
  // Phase 5: surface up.
  // Phase 8: shutting down.
  await _bootSequence(DVEntry.app(), args);
}

Future<void> _bootSequence(DVEntry entry, List<String> args) async {
  // Minimal boot sequence for steps 1-2.
  // The full sequence is described in the spec; this is the working skeleton.
  // Phase 1: initializing
  // Phase 2: initializing (surface selection handled by native runner per spec)
  // Phase 3: booting (providers/modules)
  // Phase 4: booting (@DVBoot functions)
  // Phase 5: booting (surface)
  // Phase 6: ready
  // Phase 7: deferred start-up
  // Phase 8: shuttingDown
}
