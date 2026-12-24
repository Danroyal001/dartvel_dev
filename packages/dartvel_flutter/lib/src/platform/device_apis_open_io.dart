/// On a desktop: the system's own opener (`xdg-open`, `open`, the Windows
/// shell) takes a `mailto:`/`sms:` address or an `.ics` file written to the
/// temporary directory. On a phone the bindings answer instead, so this
/// answers false there.
library;

import 'dart:io';

const Set<String> _handedOver = <String>{'mailto', 'sms', 'tel'};

(String, List<String>)? _opener() => Platform.isMacOS
    ? ('open', const <String>[])
    : Platform.isLinux
    ? ('xdg-open', const <String>[])
    : Platform.isWindows
    ? ('rundll32', const <String>['url.dll,FileProtocolHandler'])
    : null;

Future<bool> _run(String target) async {
  final (String, List<String>)? opener = _opener();
  if (opener == null) return false;
  try {
    final ProcessResult result = await Process.run(opener.$1, <String>[
      ...opener.$2,
      target,
    ]);
    return result.exitCode == 0;
  } on ProcessException {
    return false;
  }
}

Future<bool> dvOpenExternalUri(Uri uri) async {
  // Only addresses another app writes in. Anything else handed to the
  // system's opener could be a file or a program.
  if (!_handedOver.contains(uri.scheme)) return false;
  return _run(uri.toString());
}

Future<bool> dvOpenCalendarFile(String ics, String name) async {
  if (_opener() == null) return false;
  final Directory folder = await Directory.systemTemp.createTemp(
    'dartvel-event-',
  );
  final File file = File('${folder.path}${Platform.pathSeparator}$name');
  await file.writeAsString(ics, flush: true);
  return _run(file.path);
}
