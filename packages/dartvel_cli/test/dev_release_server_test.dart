import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late String cli;
  late Directory probe;
  final packages = p.absolute('.dart_tool/package_config.json');

  setUpAll(() async {
    probe = Directory.systemTemp.createTempSync('release_cli_probe_');
    final source = File(p.join(probe.path, 'main.dart'))
      ..writeAsStringSync("""
import 'package:args/command_runner.dart';
import 'package:dartvel_cli/src/commands/dev_command.dart';
void main(List<String> args) async {
  await (CommandRunner<void>('dartvel', 'probe')..addCommand(DevCommand())).run(args);
}
""");
    cli = p.join(probe.path, 'probe.dill');
    final compiled = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'kernel',
      '--packages=$packages',
      source.path,
      '-o',
      cli,
    ]);
    expect(
      compiled.exitCode,
      0,
      reason: '${compiled.stdout}\n${compiled.stderr}',
    );
  });
  tearDownAll(() => probe.deleteSync(recursive: true));

  for (final serverRendered in [false, true]) {
    test(
      'release serves ${serverRendered ? 'rendered routes' : 'static output'} without generation',
      () async {
        final root = Directory.systemTemp.createTempSync('dev_release_');
        addTearDown(() => root.deleteSync(recursive: true));
        final web = Directory(p.join(root.path, 'build', 'web'))
          ..createSync(recursive: true);
        File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
          'name: release_fixture\ndartvel:\n  admin:\n    enabled: false\n',
        );
        File(p.join(web.path, 'index.html')).writeAsStringSync(
          '<!DOCTYPE html><html><head><!-- dartvel:seo --><title>Built output</title><!-- /dartvel:seo --></head><body>Release fixture</body></html>',
        );
        if (serverRendered) {
          File(p.join(web.path, 'dartvel_routes.json')).writeAsStringSync(
            jsonEncode({
              'routes': {
                '/article': {'title': 'Rendered article'},
              },
            }),
          );
        }
        final process = await Process.start(Platform.resolvedExecutable, [
          '--packages=$packages',
          cli,
          'dev',
          '--release',
          '--host',
          '127.0.0.1',
          '--port',
          '0',
        ], workingDirectory: root.path);
        addTearDown(() async {
          process.kill(.sigkill);
          await process.exitCode;
        });
        final output = StringBuffer();
        final ready = Completer<int>();
        process.stderr.transform(utf8.decoder).listen(output.write);
        process.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen((line) {
              output.writeln(line);
              final match = RegExp(r'Server started successfully.*:(\d+)')
                  .firstMatch(line);
              if (match != null && !ready.isCompleted) {
                ready.complete(int.parse(match[1]!));
              }
            });
        unawaited(
          process.exitCode.then((code) {
            if (!ready.isCompleted) {
              ready.completeError(StateError('server exited $code: $output'));
            }
          }),
        );
        final port = await ready.future.timeout(
          const Duration(seconds: 25),
          onTimeout: () => throw StateError('$output'),
        );
        final client = HttpClient();
        addTearDown(() => client.close(force: true));
        final response = await (await client.getUrl(
          Uri.parse(
            'http://127.0.0.1:$port/${serverRendered ? 'article' : ''}',
          ),
        )).close();
        final html = await utf8.decoder.bind(response).join();
        expect(response.statusCode, 200);
        expect(
          html,
          contains(serverRendered ? 'Rendered article' : 'Built output'),
        );
        expect(Directory(p.join(root.path, 'lib')).existsSync(), isFalse);
        expect(output.toString(), isNot(contains('pairing')));
        process.kill(.sigint);
        expect(await process.exitCode.timeout(const Duration(seconds: 10)), 0);
      },
    );
  }

  // The page Content-Security-Policy (dartvel.security.pageCsp) is what the
  // deployed binary's serve() sends with every page: the policy, its
  // 'inline-scripts' source replaced by the hash of each inline script the
  // page carries. `dartvel dev --release` sent no policy at all, so a script
  // the policy refuses in production ran in the preview without complaint.
  test('release sends the page Content-Security-Policy the binary sends', () async {
    final root = Directory.systemTemp.createTempSync('dev_release_csp_');
    addTearDown(() => root.deleteSync(recursive: true));
    final web = Directory(p.join(root.path, 'build', 'web'))..createSync(recursive: true);
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
      'name: release_fixture\n'
      'dartvel:\n'
      '  admin:\n'
      '    enabled: false\n'
      '  security:\n'
      "    pageCsp: \"default-src 'self'; script-src 'self' 'inline-scripts'\"\n",
    );
    File(p.join(web.path, 'index.html')).writeAsStringSync(
      '<!DOCTYPE html><html><head><!-- dartvel:seo --><title>Built output</title><!-- /dartvel:seo -->'
      '<script>window.boot = 1;</script></head><body>Release fixture</body></html>',
    );
    File(p.join(web.path, 'dartvel_routes.json')).writeAsStringSync(
      jsonEncode({
        'routes': {
          '/article': {'title': 'Rendered article'},
        },
      }),
    );
    // A file that is not a page: no page policy. (A path nothing serves is
    // the application's not-found page, which is HTML and gets the policy.)
    File(p.join(web.path, 'robots.txt')).writeAsStringSync('User-agent: *\nAllow: /\n');
    final process = await Process.start(Platform.resolvedExecutable, [
      '--packages=$packages',
      cli,
      'dev',
      '--release',
      '--host',
      '127.0.0.1',
      '--port',
      '0',
    ], workingDirectory: root.path);
    addTearDown(() async {
      process.kill(.sigkill);
      await process.exitCode;
    });
    final output = StringBuffer();
    final ready = Completer<int>();
    process.stderr.transform(utf8.decoder).listen(output.write);
    process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      output.writeln(line);
      final match = RegExp(r'Server started successfully.*:(\d+)').firstMatch(line);
      if (match != null && !ready.isCompleted) ready.complete(int.parse(match[1]!));
    });
    unawaited(process.exitCode.then((code) {
      if (!ready.isCompleted) ready.completeError(StateError('server exited $code: $output'));
    }));
    final port = await ready.future.timeout(const Duration(seconds: 25), onTimeout: () => throw StateError('$output'));
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    for (final String path in <String>['/article', '/index.html']) {
      final response = await (await client.getUrl(Uri.parse('http://127.0.0.1:$port$path'))).close();
      final html = await utf8.decoder.bind(response).join();
      final String? policy = response.headers.value('content-security-policy');
      expect(policy, isNotNull, reason: '$path: a page is sent with the project\'s policy');
      expect(policy, startsWith("default-src 'self'; script-src 'self' "), reason: path);
      expect(policy, isNot(contains("'inline-scripts'")), reason: '$path: the source is filled in, never sent');
      // Every inline script the page carries is allowed by the policy sent with it.
      for (final RegExpMatch script in RegExp(r'<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)</script>').allMatches(html)) {
        final String hash = "'sha256-${base64.encode(sha256.convert(utf8.encode(script[1]!)).bytes)}'";
        expect(policy, contains(hash), reason: '$path: ${script[1]}');
      }
      expect(html, contains('window.boot = 1;'), reason: path);
    }
    // robots.txt is a file, not a page, and gets no page policy.
    final robots = await (await client.getUrl(Uri.parse('http://127.0.0.1:$port/robots.txt'))).close();
    await robots.drain<void>();
    expect(robots.headers.value('content-security-policy'), isNull);
    process.kill(.sigint);
    expect(await process.exitCode.timeout(const Duration(seconds: 10)), 0);
  });
}
