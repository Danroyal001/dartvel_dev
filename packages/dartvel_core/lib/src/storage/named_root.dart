import 'adapters.dart';
import 'local_unsupported.dart' if (dart.library.io) 'local_io.dart';

void dvValidateFileStorageRoot(String name) {
  if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9_-]*$').hasMatch(name)) {
    throw ArgumentError.value(
      name,
      'name',
      'a storage root must be a single literal directory name',
    );
  }
}

/// Server-side FileStorage root facade, independent of Flutter.
class DVNamedFileStorage {
  const DVNamedFileStorage();
  DVFileStorageAdapter root(String name) {
    dvValidateFileStorageRoot(name);
    return DVLocalFileStorageAdapter(root: name);
  }
}
