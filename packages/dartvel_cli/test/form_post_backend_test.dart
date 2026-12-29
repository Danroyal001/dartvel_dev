// A server-rendered form posted with scripting off, on the generated server.
//
// The form (DVDocumentBlock.form) posts form-encoded fields: no CSRF header,
// no proof headers, nothing a script adds. The generated route takes the
// form's stamp and honeypot from its own fields, stands in for the CSRF
// header with the browser's word that the post came from this site, and
// answers with a 303: on to the form's next page when the function accepted
// it, back to the form when anything refused it, with what was typed and
// what was wrong waiting in the session. A JSON call to the same function is
// answered as it always was.
//
// Driven over HTTP against the generated backend in a child process.
@Timeout(Duration(minutes: 15))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _probe = r'''
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' hide Platform;

import '../.dart_tool/dartvel_backend_routes.g.dart' as gen;

Future<List<Object?>> form(int port, String path, Map<String, String> fields,
    {Map<String, String> headers = const <String, String>{'sec-fetch-site': 'same-origin', 'sec-fetch-mode': 'navigate'}, String? cookie}) async {
  final HttpClient http = HttpClient();
  try {
    final HttpClientRequest request = await http.postUrl(Uri.parse('http://127.0.0.1:$port$path'));
    request.followRedirects = false;
    headers.forEach(request.headers.set);
    if (cookie != null) request.headers.set('cookie', cookie);
    request.headers.contentType = ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
    request.write(Uri(queryParameters: fields).query);
    final HttpClientResponse response = await request.close();
    final String text = await utf8.decodeStream(response);
    return <Object?>[response.statusCode, response.headers.value('location'), text.length > 200 ? text.substring(0, 200) : text, response.headers.value('set-cookie')?.split(';').first];
  } finally {
    http.close(force: true);
  }
}

Future<List<Object?>> json(int port, String path, Map<String, String> body) async {
  final HttpClient http = HttpClient();
  try {
    final HttpClientRequest request = await http.postUrl(Uri.parse('http://127.0.0.1:$port$path'));
    request.headers.set('x-dartvel-csrf-token', 'probe0csrf0token0that0is0long0enough');
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode(body));
    final HttpClientResponse response = await request.close();
    return <Object?>[response.statusCode, jsonDecode(await utf8.decodeStream(response))];
  } finally {
    http.close(force: true);
  }
}

Future<void> main() async {
  final String file = Platform.environment['PROBE_DATABASE']!;
  final dynamic handle = await gen.startBackend(
    host: '127.0.0.1',
    port: 0,
    defaultDatabase: DVDatabaseConnection(engine: DVDatabaseEngine.sqlite, database: file),
  );
  final int port = handle.port as int;
  final Map<String, Object?> out = <String, Object?>{};
  try {
    final DVFormProtection protection = DVFormProtection.installed!;
    Map<String, String> filled(String name, {String? stamp, String trap = ''}) => <String, String>{
          'name': name,
          '_dv_back': '/contact',
          '_dv_next': '/contact/sent',
          if (stamp != null) '_dv_stamp': stamp,
          'dv-trap': trap,
        };

    out['no stamp'] = await form(port, '/api/contact', filled('Ada'));
    final String early = protection.stamps.issue();
    final String good = protection.stamps.issue();
    final String bad = protection.stamps.issue();
    final String trapped = protection.stamps.issue();
    final String crossed = protection.stamps.issue();
    await Future<void>.delayed(const Duration(milliseconds: 1300));
    out['accepted'] = await form(port, '/api/contact', filled('Ada', stamp: good));
    out['stamp spent twice'] = await form(port, '/api/contact', filled('Ada', stamp: good));
    out['refused by the function'] = await form(port, '/api/contact', filled('', stamp: bad));
    out['honeypot filled'] = await form(port, '/api/contact', filled('Ada', stamp: trapped, trap: 'http://spam.example'));
    out['cross-site'] = await form(port, '/api/contact', filled('Ada', stamp: crossed),
        headers: <String, String>{'sec-fetch-site': 'cross-site', 'origin': 'https://evil.example'});
    out['no word of the origin'] = await form(port, '/api/contact', filled('Ada', stamp: early), headers: const <String, String>{});
    out['json, no proof'] = await json(port, '/api/contact', <String, String>{'name': 'Ada'});
  } finally {
    await handle.stop();
  }
  stdout.writeln('PROBE ${jsonEncode(out)}');
  exit(0);
}
''';

Future<String> packagesDirectory() async {
  final Uri cli = (await Isolate.resolvePackageUri(
    Uri.parse('package:dartvel_cli/src/generators/routes_generator.dart'),
  ))!;
  return p.dirname(p.dirname(p.dirname(p.dirname(p.dirname(cli.toFilePath())))));
}

Future<Directory> generateProject() async {
  final String packages = await packagesDirectory();
  final Directory project = Directory.systemTemp.createTempSync('dv_form_post');
  void write(String relative, String content) {
    File(p.join(project.path, relative))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  write('pubspec.yaml', '''
name: form_post_probe
publish_to: none
environment:
  sdk: ^3.13.0
dependencies:
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
  dartvel_shelf:
    path: ${p.join(packages, 'dartvel_shelf')}
dartvel:
  backendHost: 127.0.0.1
  forms:
    minimumSeconds: 1
''');
  write('pubspec_overrides.yaml', '''
dependency_overrides:
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
  dartvel_shelf:
    path: ${p.join(packages, 'dartvel_shelf')}
''');
  write('lib/sent.dart', '''
import 'package:dartvel_core/dartvel.dart';

class Sent implements DVFormAnswer {
  const Sent(this.accepted, this.fieldErrors, this.message);
  @override
  final bool accepted;
  @override
  final Map<String, String> fieldErrors;
  @override
  final String message;
  Map<String, Object?> toJson() => <String, Object?>{'accepted': accepted, 'errors': fieldErrors, 'message': message};
}

''');
  write('lib/backend/functions/contact.post.dart', '''
import 'package:dartvel_core/dartvel.dart';
import 'package:form_post_probe/sent.dart';

@DVBackendFunction(formProof: DVFormCheck.required)
Future<Sent> _contact(DVContext context, {String name = ''}) async => name.trim().isEmpty
    ? const Sent(false, <String, String>{'name': 'Enter your name.'}, 'Check the fields marked below.')
    : const Sent(true, <String, String>{}, 'Thank you.');
''');
  write('bin/probe.dart', _probe);

  final String cliPackage = p.join(packages, 'dartvel_cli');
  final ProcessResult generated = await Process.run(
    Platform.resolvedExecutable,
    <String>['--packages=${p.join(cliPackage, '.dart_tool', 'package_config.json')}', p.join(cliPackage, 'bin', 'routes.dart')],
    workingDirectory: project.path,
  );
  if (generated.exitCode != 0) {
    throw StateError('dartvel routes failed:\n${generated.stdout}\n${generated.stderr}');
  }
  final ProcessResult resolved = await Process.run(Platform.resolvedExecutable, <String>['pub', 'get', '--offline'], workingDirectory: project.path);
  if (resolved.exitCode != 0) throw StateError('dart pub get failed:\n${resolved.stderr}');
  return project;
}

void main() {
  late Directory project;
  late Map<String, Object?> r;

  setUpAll(() async {
    project = await generateProject();
    final String database = p.join(project.path, 'dartvel_data', 'data.db');
    Directory(p.dirname(database)).createSync(recursive: true);
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>['run', 'bin/probe.dart'],
      workingDirectory: project.path,
      environment: <String, String>{'PROBE_DATABASE': database, 'DARTVEL_SIGNING_KEYS': 'k1:${'s' * 40}'},
    ).timeout(const Duration(minutes: 4));
    final String? line = const LineSplitter().convert('${result.stdout}').where((String l) => l.startsWith('PROBE ')).firstOrNull;
    if (result.exitCode != 0 || line == null) {
      fail('the probe did not run (exit ${result.exitCode}):\n${result.stdout}\n${result.stderr}');
    }
    r = jsonDecode(line.substring('PROBE '.length)) as Map<String, Object?>;
  });
  tearDownAll(() {
    if (project.existsSync()) project.deleteSync(recursive: true);
  });

  List<Object?> answer(String key) => r[key]! as List<Object?>;

  test('an accepted post goes on to the form\'s next page', () {
    expect(answer('accepted').take(2), <Object?>[303, '/contact/sent']);
  });

  test('a post with no stamp, a spent one, or a filled honeypot goes back to the form, and leaves its words in the session', () {
    for (final String key in <String>['no stamp', 'stamp spent twice', 'honeypot filled']) {
      expect(answer(key).take(2), <Object?>[303, '/contact'], reason: key);
      expect(answer(key)[3], isNotNull, reason: '$key: the session cookie carries what the page shows');
    }
  });

  test('what the function refused goes back to the form', () {
    expect(answer('refused by the function').take(2), <Object?>[303, '/contact']);
    expect(answer('refused by the function')[3], isNotNull);
  });

  test('a post from another site, or one with no word of where it came from, is refused outright', () {
    expect(answer('cross-site').first, 403);
    expect(answer('no word of the origin').first, 403);
  });

  test('a JSON call is answered as JSON, the proof still required', () {
    expect(answer('json, no proof').first, 422);
    expect((answer('json, no proof')[1]! as Map<String, Object?>)['error'], 'form_refused');
  });
}
