/// The name of the code this build is running, for a cache whose values that
/// code computes (each route's SSR document, the data-page theme).
///
/// `dartvelCliVersion` does not name it: a checkout of Dartvel changes the
/// code under one version all day, and a value worked out by yesterday's code
/// would be handed back. The compiled CLI does: `dart run dartvel_cli:dartvel`
/// runs a snapshot pub rebuilds whenever any of its sources changes, and an
/// installed `dartvel` is one executable file. Code run straight from its
/// sources (`dart bin/dartvel.dart`) has no such file, and gets no name, so
/// those caches stay off for it.
library;

import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;

/// [dvToolIdentityOf] for this process, worked out once.
String? dvToolIdentity() {
  if (!_identified) {
    _identity = dvToolIdentityOf(script: Platform.script);
    _identified = true;
  }
  return _identity;
}

String? _identity;
bool _identified = false;

/// A SHA-256 of the compiled code at [script] (a snapshot or an executable),
/// or null when [script] is a Dart source, not a file, or missing. For an
/// executable compiled ahead of time [script] is the executable itself.
String? dvToolIdentityOf({required Uri script}) {
  if (script.scheme != 'file') return null;
  final String path = script.toFilePath();
  if (path.endsWith('.dart')) return null;
  final File file = File(path);
  if (!file.existsSync()) return null;
  try {
    return sha256.convert(file.readAsBytesSync()).toString();
  } on FileSystemException {
    return null;
  }
}
