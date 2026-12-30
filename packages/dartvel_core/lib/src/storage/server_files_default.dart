/// Where `DV.FileStorage` keeps files on a server whose application chose no
/// store.
library;

import 'package:path/path.dart' as p;

import '../dv.dart' show DV;
import 'adapters.dart' show DVMemoryFileStorageAdapter;
import 'local_unsupported.dart' if (dart.library.io) 'local_io.dart';

/// Moves `DV.FileStorage` from its in-memory default to `files` in
/// [dataDirectory], on disk, and answers true; answers false and changes
/// nothing when the application already configured a store (S3, Google Cloud
/// Storage, Azure, its own folder).
///
/// A web-server binary calls it with its data folder (`DARTVEL_DATA_DIR`,
/// else `dartvel_data` beside it) and `dartvel dev` with the development
/// one (`DARTVEL_DATA_DIR`, else `.dartvel` in the project), before the
/// application boots: the in-memory default lost every file -- Studio's Media
/// uploads among them -- on each restart, and a development backend restarts
/// on every change. An application that configures another store does so in
/// its own boot, which runs after this and wins.
bool dvKeepServerFilesIn(String dataDirectory) {
  // Exactly the default, not an application's own store that subclasses it.
  if (DV.FileStorage.adapter.runtimeType != DVMemoryFileStorageAdapter) return false;
  DV.FileStorage.configure(DVLocalFileStorageAdapter(root: p.join(dataDirectory, 'files')));
  return true;
}
