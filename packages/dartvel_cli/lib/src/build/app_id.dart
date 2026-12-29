/// The application's one id, `dartvel.app.id`, and what every platform makes
/// of it.
///
/// Stores key an application on this id for life: Google Play refuses an
/// update under a different applicationId, and the App Store a different
/// bundle id, so an application that ships as `com.example.shop` can never
/// move. `flutter create` writes `com.example` when it is given no
/// organisation, and nothing downstream stopped it -- two of our own
/// applications reached testers that way. So the id is read from one place,
/// a placeholder is refused before a native build starts, and the generated
/// native folders are made to carry the id rather than whatever their
/// template wrote.
library dartvel_cli.build.app_id;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// Which id a project resolves to, and the pubspec key it came from.
class DVAppIdResolution {
  const DVAppIdResolution(this.id, this.source);

  /// The reverse-domain id, or null when the project names none.
  final String? id;

  /// `dartvel.app.id`, `dartvel.app.domain` or `dartvel.org`; null with [id].
  final String? source;
}

/// The project's id: `dartvel.app.id`; otherwise `dartvel.app.domain`
/// reversed (`sigmadev.digital` -> `digital.sigmadev`) with the package name
/// appended; otherwise the older `dartvel.org` with the package name. Never a
/// default: a project that names none has none.
DVAppIdResolution dvResolveAppId(String root) {
  final Object? doc = _readPubspec(root);
  if (doc is! Map) return const DVAppIdResolution(null, null);
  return dvAppIdOf(
    pubspec: doc,
    dartvel: doc['dartvel'] is Map ? doc['dartvel'] as Map : const <Object?, Object?>{},
    fallbackName: p.basename(root),
  );
}

/// [dvResolveAppId] from an already parsed pubspec and its dartvel: object.
DVAppIdResolution dvAppIdOf({
  required Map<Object?, Object?> pubspec,
  required Map<Object?, Object?> dartvel,
  String? fallbackName,
}) {
  final String name = (pubspec['name'] ?? fallbackName ?? 'app').toString();
  final Object? app = dartvel['app'];
  if (app is Map) {
    final Object? id = app['id'];
    if (id is String && id.trim().isNotEmpty) {
      return DVAppIdResolution(id.trim(), 'dartvel.app.id');
    }
    final Object? domain = app['domain'];
    if (domain is String && domain.trim().isNotEmpty) {
      return DVAppIdResolution(
          '${dvOrgFromDomain(domain.trim())}.$name', 'dartvel.app.domain');
    }
  }
  final Object? org = dartvel['org'];
  if (org is String && org.trim().isNotEmpty) {
    return DVAppIdResolution('${org.trim()}.$name', 'dartvel.org');
  }
  return const DVAppIdResolution(null, null);
}

/// `sigmadev.digital` -> `digital.sigmadev`; a scheme or path is ignored.
String dvOrgFromDomain(String domain) {
  String host = domain.trim().toLowerCase();
  host = host.replaceFirst(RegExp(r'^[a-z]+://'), '');
  host = host.split('/').first.split(':').first;
  if (host.startsWith('www.')) host = host.substring(4);
  return host.split('.').where((String s) => s.isNotEmpty).toList().reversed
      .map((String s) => s.replaceAll('-', '_'))
      .join('.');
}

/// Organisations templates write when nobody chose one.
const List<String> _placeholderOrgs = <String>[
  'com.example',
  'org.example',
  'net.example',
  'example',
  'com.yourcompany',
  'com.yourdomain',
  'com.mycompany',
  'com.company',
  'com.domain',
  'your.org',
  'io.flutter',
  'com.flutter.app',
];

/// Whether [id] is a template's placeholder rather than an application's.
bool dvIsPlaceholderAppId(String id) {
  final String lower = id.toLowerCase();
  for (final String org in _placeholderOrgs) {
    if (lower == org || lower.startsWith('$org.')) return true;
  }
  return false;
}

/// What every store would refuse about [id], or null.
///
/// The common ground of Android's applicationId (letters, digits and `_`,
/// each segment starting with a letter) and the others, which derive their
/// own form from it with [dvPlatformAppId].
String? dvAppIdProblem(String id) {
  final List<String> segments = id.split('.');
  if (segments.length < 2) {
    return '"$id" needs at least two dot-separated parts, '
        'such as digital.sigmadev.shop.';
  }
  for (final String segment in segments) {
    if (segment.isEmpty) return '"$id" has an empty part between dots.';
    if (segment.contains('-')) {
      return '"$id" contains "-", which Android refuses in an application '
          'id. Use "_" instead.';
    }
    if (!RegExp(r'^[A-Za-z]').hasMatch(segment)) {
      return '"$id": every part must start with a letter ("$segment" does not).';
    }
    if (!RegExp(r'^[A-Za-z][A-Za-z0-9_]*$').hasMatch(segment)) {
      return '"$id": "$segment" may only hold letters, digits and "_".';
    }
  }
  return null;
}

/// [id] in the form [platform] accepts. Apple bundle ids take no `_`, so a
/// part with one is camel-cased (`eating_today` -> `eatingToday`), as
/// `flutter create` has always made them, so an app keeps the bundle id it
/// was first generated with. webOS ids are lowercase with `-` for `_`. The
/// rest take it unchanged.
String dvPlatformAppId(String id, String platform) => switch (platform) {
      'ios' || 'macos' || 'tvos' => _appleBundleId(id),
      'webos' => id.toLowerCase().replaceAll('_', '-'),
      _ => id,
    };

/// Targets that install as an application and so carry the id.
const Set<String> dvAppIdPlatforms = <String>{
  'android', 'fireos', 'ios', 'macos', 'linux', 'windows', 'tizen', 'webos',
  'tvos', 'sony-elinux',
};

/// Why `dartvel build <platform>` must not start, with the fix, or null.
String? dvAppIdRefusal(String root, String platform) {
  if (!dvAppIdPlatforms.contains(platform)) return null;
  final DVAppIdResolution resolved = dvResolveAppId(root);
  final String? id = resolved.id;
  const String fix = 'Add your own reverse-domain id to pubspec.yaml:\n'
      '  dartvel:\n'
      '    app:\n'
      '      id: com.yourdomain.appname    # your domain backwards, then the app\n'
      'or `domain: yourdomain.com` under dartvel.app to derive it. '
      'Stores tie an app to this id for good, so choose it before the first upload.';
  if (id == null) {
    return 'This project has no application id, so $platform would be built '
        'as com.example.<name>, which stores refuse and which can never be '
        'changed once installed. $fix';
  }
  if (dvIsPlaceholderAppId(id)) {
    return 'The application id is $id (from ${resolved.source}), a template '
        'placeholder: stores refuse it and an app shipped under it can never '
        'move to a real one. $fix';
  }
  final String? problem = dvAppIdProblem(id);
  if (problem != null) {
    return 'The application id from ${resolved.source} is not valid: $problem';
  }
  return null;
}

/// Writes [id] into [platform]'s generated native folder under [root], and
/// returns the files changed (relative to [root]); empty when they already
/// carried it.
List<String> dvApplyAppId({
  required String root,
  required String platform,
  required String id,
}) {
  final List<String> changed = <String>[];
  void edit(String path, String Function(String text) change) {
    final File file = File(p.join(root, path));
    if (!file.existsSync()) return;
    final String before = file.readAsStringSync();
    final String after = change(before);
    if (after != before) {
      file.writeAsStringSync(after);
      changed.add(path);
    }
  }

  final String org = id.contains('.') ? id.substring(0, id.lastIndexOf('.')) : id;
  switch (platform) {
    case 'android' || 'fireos':
      String? oldNamespace;
      for (final String gradle in <String>[
        'android/app/build.gradle.kts',
        'android/app/build.gradle',
      ]) {
        final File file = File(p.join(root, gradle));
        if (file.existsSync()) {
          oldNamespace ??= RegExp(r'''namespace\s*=?\s*["']([A-Za-z0-9_.]+)["']''')
              .firstMatch(file.readAsStringSync())
              ?.group(1);
        }
        edit(gradle, (String text) => text
            .replaceAllMapped(
                RegExp(r'''(applicationId\s*=?\s*)(["'])[A-Za-z0-9_.]+\2'''),
                (Match m) => '${m[1]}${m[2]}$id${m[2]}')
            .replaceAllMapped(
                RegExp(r'''(namespace\s*=?\s*)(["'])[A-Za-z0-9_.]+\2'''),
                (Match m) => '${m[1]}${m[2]}$id${m[2]}'));
      }
      if (oldNamespace != null && oldNamespace != id) {
        changed.addAll(_moveAndroidSources(root, oldNamespace, id));
      }
    case 'ios' || 'macos' || 'tvos':
      final String bundle = dvPlatformAppId(id, platform);
      final String project = '$platform/Runner.xcodeproj/project.pbxproj';
      final File file = File(p.join(root, project));
      if (file.existsSync()) {
        final Iterable<String> ids = RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = "?([^;"]+)"?;')
            .allMatches(file.readAsStringSync())
            .map((Match m) => m[1]!);
        // The application's own id is the shortest; tests and extensions
        // are it plus a suffix, and keep the suffix.
        final String? old = ids.isEmpty
            ? null
            : ids.reduce((String a, String b) => a.length <= b.length ? a : b);
        if (old != null && old != bundle && !old.contains(r'$(')) {
          edit(project, (String text) => text.replaceAllMapped(
              RegExp('(PRODUCT_BUNDLE_IDENTIFIER = "?)${RegExp.escape(old)}(?=[.;"])'),
              (Match m) => '${m[1]}$bundle'));
        }
      }
      if (platform == 'macos') {
        edit('macos/Runner/Configs/AppInfo.xcconfig', (String text) {
          final String? old = RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = (\S+)')
              .firstMatch(text)
              ?.group(1);
          String out = text.replaceAllMapped(
              RegExp(r'(PRODUCT_BUNDLE_IDENTIFIER = )\S+'),
              (Match m) => '${m[1]}$bundle');
          if (old != null && old.contains('.')) {
            final String oldOrg = old.substring(0, old.lastIndexOf('.'));
            out = out.replaceAllMapped(
                RegExp(r'(PRODUCT_COPYRIGHT = .*?)' + RegExp.escape(oldOrg)),
                (Match m) => '${m[1]}$org');
          }
          return out;
        });
      }
    case 'linux' || 'sony-elinux':
      final String dir = platform == 'linux' ? 'linux' : 'elinux';
      edit('$dir/CMakeLists.txt', (String text) => text.replaceAllMapped(
          RegExp(r'set\(APPLICATION_ID "[^"]*"\)'),
          (Match m) => 'set(APPLICATION_ID "$id")'));
    case 'windows':
      edit('windows/runner/Runner.rc', (String text) {
        final String? old = RegExp(r'VALUE "CompanyName", "([^"]*)"')
            .firstMatch(text)
            ?.group(1);
        String out = text.replaceAllMapped(
            RegExp(r'(VALUE "CompanyName", ")[^"]*"'),
            (Match m) => '${m[1]}$org"');
        if (old != null && old.isNotEmpty && old != org) {
          out = out.replaceAllMapped(
              RegExp(r'(VALUE "LegalCopyright", ".*?)' + RegExp.escape(old)),
              (Match m) => '${m[1]}$org');
        }
        return out;
      });
    case 'tizen':
      edit('tizen/tizen-manifest.xml', (String text) => text
          .replaceAllMapped(RegExp(r'(<manifest\b[^>]*?\bpackage=")[^"]*"'),
              (Match m) => '${m[1]}$id"')
          .replaceAllMapped(RegExp(r'(\bappid=")[^"]*"'),
              (Match m) => '${m[1]}$id"'));
    case 'webos':
      final String webosId = dvPlatformAppId(id, 'webos');
      edit('webos/meta/appinfo.json', (String text) => text.replaceFirstMapped(
          RegExp(r'("id"\s*:\s*)"[^"]*"'),
          (Match m) => '${m[1]}${jsonEncode(webosId)}'));
  }
  return changed;
}

/// Moves the Kotlin/Java sources declared in package [from] to package [to],
/// so `.MainActivity` in the manifest still resolves after the namespace
/// changed.
List<String> _moveAndroidSources(String root, String from, String to) {
  final List<String> moved = <String>[];
  for (final String language in <String>['kotlin', 'java']) {
    final Directory base =
        Directory(p.join(root, 'android', 'app', 'src', 'main', language));
    final Directory oldDir = Directory(p.joinAll(<String>[base.path, ...from.split('.')]));
    if (!oldDir.existsSync()) continue;
    final Directory newDir = Directory(p.joinAll(<String>[base.path, ...to.split('.')]));
    for (final FileSystemEntity entry in oldDir.listSync()) {
      if (entry is! File) continue;
      final String text = entry.readAsStringSync();
      final RegExp declaration =
          RegExp('^package ${RegExp.escape(from)}(;?)\$', multiLine: true);
      if (!declaration.hasMatch(text)) continue;
      newDir.createSync(recursive: true);
      final File target = File(p.join(newDir.path, p.basename(entry.path)));
      target.writeAsStringSync(
          text.replaceFirstMapped(declaration, (Match m) => 'package $to${m[1]}'));
      entry.deleteSync();
      moved.add(p.relative(target.path, from: root));
    }
    // Remove the directories the move emptied, up to the language root.
    Directory dir = oldDir;
    while (dir.path != base.path && dir.existsSync() && dir.listSync().isEmpty) {
      dir.deleteSync();
      dir = dir.parent;
    }
  }
  return moved;
}

/// The id `dartvel create` writes: from `--org`, else `--domain`, else the
/// developer's `~/.dartvel/config.yaml` (`org:` or `domain:`), else what
/// [ask] is answered with (asked again while the answer is a placeholder).
/// Null when there is nothing to go on and nobody to ask: never com.example.
///
/// Throws [FormatException] for an `--org`/`--domain` that is a placeholder
/// or not a valid id.
String? dvCreateAppId({
  required String projectName,
  String? org,
  String? domain,
  String? home,
  String? Function(String question)? ask,
}) {
  String? checked(String candidate, String from) {
    final String id = '$candidate.$projectName';
    if (dvIsPlaceholderAppId(id)) {
      throw FormatException('$from gives $id, a template placeholder. '
          'Use your own domain, backwards: --domain yourcompany.com.');
    }
    final String? problem = dvAppIdProblem(id);
    if (problem != null) throw FormatException('$from: $problem');
    return id;
  }

  if (org != null && org.trim().isNotEmpty) return checked(org.trim(), '--org');
  if (domain != null && domain.trim().isNotEmpty) {
    return checked(dvOrgFromDomain(domain), '--domain');
  }
  final String? homeDir = home ??
      Platform.environment['HOME'] ??
      Platform.environment['USERPROFILE'];
  if (homeDir != null) {
    final File config = File(p.join(homeDir, '.dartvel', 'config.yaml'));
    if (config.existsSync()) {
      try {
        final Object? doc = loadYaml(config.readAsStringSync());
        if (doc is Map) {
          final Object? configuredOrg = doc['org'];
          final Object? configuredDomain = doc['domain'];
          if (configuredOrg is String && configuredOrg.trim().isNotEmpty) {
            return checked(configuredOrg.trim(), config.path);
          }
          if (configuredDomain is String && configuredDomain.trim().isNotEmpty) {
            return checked(dvOrgFromDomain(configuredDomain), config.path);
          }
        }
      } on YamlException {
        // An unreadable config is the same as none; the question follows.
      }
    }
  }
  if (ask == null) return null;
  for (var attempt = 0; attempt < 5; attempt++) {
    final String? answer = ask(
        'Your organisation\'s web domain, e.g. yourcompany.com '
        '(the app id becomes com.yourcompany.$projectName): ');
    if (answer == null) return null;
    if (answer.trim().isEmpty) continue;
    final String id = '${dvOrgFromDomain(answer)}.$projectName';
    if (dvIsPlaceholderAppId(id) || dvAppIdProblem(id) != null) continue;
    return id;
  }
  return null;
}

/// The web domain `dartvel create` was given: `--domain`, else (with no
/// `--org`) the developer's `~/.dartvel/config.yaml` `domain:` when it has
/// no `org:`. Null when the organisation is all there is to go on; the site
/// address is then the organisation read back ([dvSiteAddressFor]).
///
/// The same order [dvCreateAppId] reads them in, so the id and the address
/// come from one answer.
String? dvCreateDomain({String? org, String? domain, String? home}) {
  if (domain != null && domain.trim().isNotEmpty) return domain.trim();
  if (org != null && org.trim().isNotEmpty) return null;
  final String? homeDir = home ??
      Platform.environment['HOME'] ??
      Platform.environment['USERPROFILE'];
  if (homeDir == null) return null;
  final File config = File(p.join(homeDir, '.dartvel', 'config.yaml'));
  if (!config.existsSync()) return null;
  try {
    final Object? doc = loadYaml(config.readAsStringSync());
    if (doc is! Map) return null;
    final Object? configuredOrg = doc['org'];
    if (configuredOrg is String && configuredOrg.trim().isNotEmpty) return null;
    final Object? configuredDomain = doc['domain'];
    if (configuredDomain is String && configuredDomain.trim().isNotEmpty) return configuredDomain.trim();
  } on YamlException {
    // An unreadable config is the same as none.
  }
  return null;
}

/// The production address a new project is served at: `https://<domain>`,
/// or, with no domain, the organisation read back (`dev.acme` is
/// `https://acme.dev`; the underscores an id needed for hyphens are
/// hyphens again).
///
/// A Dartvel web-server binary serves the app and its API on one origin, so
/// this is what `prodBackendHost` says and what `seo.siteUrl` falls back to:
/// the sitemap, canonical links and og:url.
String dvSiteAddressFor({required String org, String? domain}) {
  String host;
  if (domain != null && domain.trim().isNotEmpty) {
    host = domain.trim().toLowerCase().replaceFirst(RegExp(r'^[a-z][a-z0-9+.-]*://'), '');
    host = host.split(RegExp(r'[/?#]')).first.split(':').first;
  } else {
    host = org
        .split('.')
        .where((String label) => label.isNotEmpty)
        .toList()
        .reversed
        .map((String label) => label.replaceAll('_', '-'))
        .join('.')
        .toLowerCase();
  }
  return 'https://$host';
}

Object? _readPubspec(String root) {
  final File file = File(p.join(root, 'pubspec.yaml'));
  if (!file.existsSync()) return null;
  try {
    return loadYaml(file.readAsStringSync());
  } on Object {
    return null;
  }
}

/// What `dartvel doctor` says about the application id: `[+]` with the id,
/// or `[!]` with why a native build would be refused and the fix; then a
/// `[!]` for each committed native folder still carrying a placeholder.
List<String> dvAppIdDoctorLines(String root) {
  final List<String> lines = <String>[];
  final String? id = dvResolveAppId(root).id;
  final String? refusal = dvAppIdRefusal(root, 'android');
  if (refusal == null && id != null) {
    lines.add('[+] application id $id (dartvel.app.id), used by every platform');
  } else {
    lines.add('[!] application id: ${refusal ?? 'none'} '
        '(dartvel build refuses native targets until dartvel.app.id is set)');
  }
  const Map<String, String> nativeFiles = <String, String>{
    'android': 'android/app/build.gradle.kts',
    'android ': 'android/app/build.gradle',
    'ios': 'ios/Runner.xcodeproj/project.pbxproj',
    'macos': 'macos/Runner.xcodeproj/project.pbxproj',
    'linux': 'linux/CMakeLists.txt',
    'tizen': 'tizen/tizen-manifest.xml',
    'webos': 'webos/meta/appinfo.json',
    'tvos': 'tvos/Runner.xcodeproj/project.pbxproj',
  };
  final RegExp placeholder = RegExp(
      r'(applicationId\s*=?\s*["' "'" r']|PRODUCT_BUNDLE_IDENTIFIER = |APPLICATION_ID "|package="|appid="|"id"\s*:\s*")'
      r'(com\.example|org\.example|com\.flutter\.app|com\.yourcompany)');
  nativeFiles.forEach((String platform, String path) {
    final File file = File(p.join(root, path));
    if (file.existsSync() && placeholder.hasMatch(file.readAsStringSync())) {
      lines.add('[!] ${platform.trim()}/: $path still carries a placeholder id. '
          'Native folders are generated: the next dartvel build writes '
          '${id ?? 'dartvel.app.id'} into it (or delete the folder).');
    }
  });
  return lines;
}

String _appleBundleId(String id) => id.split('.').map((String part) {
      final List<String> words =
          part.split('_').where((String w) => w.isNotEmpty).toList();
      if (words.isEmpty) return part;
      return words.first +
          words.skip(1).map((String w) => w[0].toUpperCase() + w.substring(1)).join();
    }).join('.');
