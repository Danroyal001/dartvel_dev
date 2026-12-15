import 'package:dartvel_core/dartvel.dart';

// docs:start local-model
// A data model that lives on this device and nowhere else: a song library, an
// imported Bible, a usage log. Nothing is queued for a server, so there is no
// bound on how many records it holds and no backend to run.
@DVModel(local: true)
class const _Song({
  required final String id,
  required final String title,
  required final int timesUsed,
});
// docs:end
