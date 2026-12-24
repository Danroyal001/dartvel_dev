// The pack a web-server binary carries its site in, as the build writes it.
//
// Every web file under web/, the dashboard under admin/ and protected, each
// kept the smallest way the build can find: brotli from the native library
// it is about to embed, gzip where that library has no codec, nothing for a
// format that is compressed already. Encoding at brotli's highest level is
// slow, so the build keeps each encoding and a rebuild reuses it.
import 'dart:async';
import 'dart:ffi' show DynamicLibrary;
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartvel_cli/src/build/admin_mount.dart';
import 'package:dartvel_cli/src/build/server_assets.dart';
import 'package:dartvel_cli/src/build/server_binary.dart';
import 'package:dartvel_core/binary_payload.dart';
import 'package:dartvel_shelf/native_codec.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  final Uri cli = Isolate.resolvePackageUriSync(
      Uri.parse('package:dartvel_cli/src/build/server_assets.dart'))!;
  final String packages =
      p.dirname(p.dirname(p.dirname(p.dirname(p.dirname(cli.toFilePath())))));
  final host = dvHostServerLibrary();
  final File library =
      File(p.join(packages, 'dartvel_shelf', 'lib', 'native', host.subdir, host.name));

  late Directory project;
  late String web;
  final Uint8List js = Uint8List.fromList(utf8.encode(
      List<String>.generate(3000, (int i) => 'function f$i(){return $i}').join('\n')));
  final Random random = Random(9);
  final Uint8List png = Uint8List.fromList(
      <int>[0x89, 0x50, 0x4e, 0x47, ...List<int>.generate(20000, (_) => random.nextInt(256))]);

  setUp(() {
    project = Directory.systemTemp.createTempSync('dv_server_assets_');
    web = p.join(project.path, 'build', 'web');
    void write(String path, List<int> bytes) => File(p.join(web, path))
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    write('index.html', utf8.encode('<html><title>Site</title></html>' * 10));
    write('main.dart.js', js);
    write('icons/logo.png', png);
    write('main.dart.js.symbols', utf8.encode('symbols'));
    write('.last_build_id', utf8.encode('x'));
    write('__admin/index.html', utf8.encode('<html>Studio</html>' * 10));
    write('__admin/main.dart.js', js);
  });
  tearDown(() => project.deleteSync(recursive: true));

  Future<(DVAssetPack, DVServerAssetsResult)> build({
    DVAssetCompression compression = DVAssetCompression.brotli,
    String? codecLibrary,
    DVAdminMount? admin = const DVAdminMount(path: '/__studio', enabled: true, requiresAuth: true),
  }) async {
    final DVServerAssetsResult result = await dvServerAssetPack(
      projectRoot: project.path,
      webRoot: web,
      admin: admin,
      adminRoot: p.join(web, '__admin'),
      compression: compression,
      codecLibrary: codecLibrary ?? library.path,
    );
    final File file = File(p.join(project.path, 'pack'))..writeAsBytesSync(result.pack);
    return (DVAssetPack.open(file.path, offset: 0, length: result.pack.length)!, result);
  }

  test('carries the site under web/ and the dashboard under admin/, protected', () async {
    final (DVAssetPack pack, _) = await build();
    expect(pack.paths.toSet(), <String>{
      'web/index.html', 'web/main.dart.js', 'web/icons/logo.png',
      'admin/index.html', 'admin/main.dart.js',
    });
    expect(pack['web/main.dart.js']!.protected, isFalse);
    expect(pack['admin/main.dart.js']!.protected, isTrue);
    expect(pack['admin/index.html']!.protected, isTrue);
  });

  test('carries no dashboard for a build without one', () async {
    for (final DVAdminMount? admin in <DVAdminMount?>[
      null,
      const DVAdminMount(path: '/__studio', enabled: false, requiresAuth: true),
    ]) {
      final (DVAssetPack pack, _) = await build(admin: admin);
      expect(pack.paths.where((String path) => path.startsWith('admin/')), isEmpty);
    }
  });

  test('keeps text in brotli and a PNG as it is, and every file reads back whole', () async {
    final (DVAssetPack pack, _) = await build();
    expect(pack['web/main.dart.js']!.encoding, DVAssetEncoding.br);
    expect(pack['web/main.dart.js']!.storedLength, lessThan(js.length ~/ 5));
    expect(pack['web/icons/logo.png']!.encoding, DVAssetEncoding.identity);
    expect(pack.readStored(pack['web/icons/logo.png']!), png);
    for (final String path in pack.paths) {
      final String relative = path.startsWith('admin/')
          ? p.join('__admin', path.substring(6))
          : path.substring(4);
      final Uint8List stored = pack.readStored(pack[path]!);
      if (pack[path]!.encoding == DVAssetEncoding.identity) {
        expect(stored, File(p.join(web, relative)).readAsBytesSync(), reason: path);
      }
    }
  });

  test('stores a file the site and the dashboard share once', () async {
    final (DVAssetPack pack, DVServerAssetsResult result) = await build();
    expect(result.distinctBytes, lessThan(result.storedBytes));
    expect(pack['web/main.dart.js']!.hash, pack['admin/main.dart.js']!.hash);
  });

  test('reuses what an earlier build encoded', () async {
    final (_, DVServerAssetsResult first) = await build();
    expect(first.encoded, greaterThan(0));
    final (DVAssetPack again, DVServerAssetsResult second) = await build();
    expect(second.encoded, 0);
    expect(second.reused, first.encoded);
    expect(again['web/main.dart.js']!.encoding, DVAssetEncoding.br);
  });

  // Most of a web-server build's files are Flutter's engine (canvaskit,
  // skwasm: 30 of the sample's 36 MB), the same bytes in every project on the
  // same Flutter, and encoding them at brotli 11 was most of a cold build's
  // last two minutes. They can be encoded while Flutter compiles, from
  // Flutter's own copy, into a cache every project on the machine shares.
  group('encoding ahead, into a shared cache', () {
    late Directory shared;
    late Directory engine;
    setUp(() {
      shared = Directory(p.join(project.path, 'shared'));
      engine = Directory(p.join(project.path, 'engine'))..createSync();
      File(p.join(engine.path, 'canvaskit.js')).writeAsBytesSync(js);
      File(p.join(engine.path, 'logo.png')).writeAsBytesSync(png);
    });

    test('a file encoded ahead is not encoded again by the pack', () async {
      final int ahead = await dvPreEncodeAssets(
          source: engine, cache: shared, codecLibrary: library.path);
      expect(ahead, 1, reason: 'the script; a PNG is compressed already');
      final DVServerAssetsResult result = await dvServerAssetPack(
        projectRoot: project.path,
        webRoot: web,
        codecLibrary: library.path,
        encodingCache: shared,
      );
      // main.dart.js has canvaskit.js's bytes: encoded ahead.
      expect(result.reused, greaterThanOrEqualTo(1));
      expect(await dvPreEncodeAssets(source: engine, cache: shared, codecLibrary: library.path), 0,
          reason: 'already in the cache');
    });

    test('the pack is the same bytes whether the encoding was made ahead or now',
        () async {
      final DVServerAssetsResult now = await dvServerAssetPack(
          projectRoot: project.path, webRoot: web, codecLibrary: library.path,
          encodingCache: Directory(p.join(project.path, 'fresh')));
      await dvPreEncodeAssets(source: engine, cache: shared, codecLibrary: library.path);
      final DVServerAssetsResult ahead = await dvServerAssetPack(
          projectRoot: project.path, webRoot: web, codecLibrary: library.path,
          encodingCache: shared);
      expect(ahead.pack, now.pack);
    });

    // Brotli 11 on a few megabytes takes seconds in one native call. Made as
    // a leaf call, it kept every isolate of the build from reaching a
    // safepoint: the build's own isolate stood still while its helpers
    // encoded, and encoding Flutter's engine files beside Flutter's compile
    // held up the compile's start by two and a half minutes.
    test('the build keeps running while the encoding isolates work', () async {
      final Random words = Random(3);
      final String text = List<String>.generate(400000,
          (int i) => 'w${words.nextInt(50000)}').join(' ');
      File(p.join(engine.path, 'big.js')).writeAsStringSync(text);
      int ticks = 0;
      final Timer ticking = Timer.periodic(const Duration(milliseconds: 50), (_) => ticks++);
      final Stopwatch took = Stopwatch()..start();
      await dvPreEncodeAssets(source: engine, cache: shared, codecLibrary: library.path);
      took.stop();
      ticking.cancel();
      expect(ticks, greaterThan(took.elapsedMilliseconds ~/ 50 ~/ 2),
          reason: '$ticks ticks in ${took.elapsedMilliseconds} ms');
    });

    // A cold build of dartvel.dev spent 132 seconds in the pack, encoding the
    // app's own code (239 files) after everything else had finished. Flutter's
    // output is final long before the pack: encoded while the semantics read
    // runs, the pack finds it done.
    test('the web output encoded ahead leaves the pack nothing to encode, and the same bytes', () async {
      final DVServerAssetsResult now = await dvServerAssetPack(
          projectRoot: project.path, webRoot: web, codecLibrary: library.path,
          encodingCache: Directory(p.join(project.path, 'fresh')));
      expect(now.encoded, greaterThan(0));

      final int ahead = await dvPreEncodeWebOutput(
          webRoot: web, cache: shared, codecLibrary: library.path, workers: 2);
      expect(ahead, now.encoded, reason: 'what the pack encodes, and nothing it leaves out');
      final DVServerAssetsResult after = await dvServerAssetPack(
          projectRoot: project.path, webRoot: web, codecLibrary: library.path,
          encodingCache: shared);
      expect(after.encoded, 0);
      expect(after.pack, now.pack);
      expect(await dvPreEncodeWebOutput(webRoot: web, cache: shared, codecLibrary: library.path), 0,
          reason: 'already in the cache');
    });

    test('a file rewritten after it was encoded ahead is encoded again by the pack, never stale', () async {
      await dvPreEncodeWebOutput(webRoot: web, cache: shared, codecLibrary: library.path);
      File(p.join(web, 'index.html')).writeAsStringSync('<html><title>Rewritten</title></html>' * 10);
      final DVServerAssetsResult after = await dvServerAssetPack(
          projectRoot: project.path, webRoot: web, codecLibrary: library.path, encodingCache: shared);
      expect(after.encoded, 1);
      final DVServerAssetsResult fresh = await dvServerAssetPack(
          projectRoot: project.path, webRoot: web, codecLibrary: library.path,
          encodingCache: Directory(p.join(project.path, 'fresh2')));
      expect(after.pack, fresh.pack);
    });

    test('the shared cache is under the home directory', () {
      expect(dvSharedAssetEncodings(environment: <String, String>{'HOME': '/home/someone'})!.path,
          p.join('/home/someone', '.dartvel', 'cache', 'asset_encodings'));
      expect(dvSharedAssetEncodings(environment: const <String, String>{}), isNull);
    });
  });


  test('keeps gzip when the library has no codec, and nothing when asked for none', () async {
    final (DVAssetPack gzipped, DVServerAssetsResult said) =
        await build(codecLibrary: p.join(project.path, 'no-such-library.so'));
    expect(gzipped['web/main.dart.js']!.encoding, DVAssetEncoding.gzip);
    expect(said.lines.join('\n'), contains('gzip'));
    final (DVAssetPack plain, _) = await build(compression: DVAssetCompression.none);
    expect(plain['web/main.dart.js']!.encoding, DVAssetEncoding.identity);
  });

  test('zstd when that is what was declared', () async {
    final (DVAssetPack pack, _) = await build(compression: DVAssetCompression.zstd);
    expect(pack['web/main.dart.js']!.encoding, DVAssetEncoding.zstd);
  });

  // dartvel_routes.json carries every route's SSR document (16.5 MB on
  // dartvel.dev). The binary reads it itself and no page fetches it, yet it
  // was encoded at brotli 11: 76.5 s on one core, after the read, on every
  // build that changed one page. Brotli 9 takes 4.5 s and is 31% larger.
  group('the routes manifest', () {
    late Uint8List manifest;
    setUp(() {
      manifest = Uint8List.fromList(utf8.encode(jsonEncode(<String, Object?>{
        'routes': <String, Object?>{
          for (int route = 0; route < 400; route++)
            '/docs/page-$route': <String, Object?>{
              'html': '<main><h1>Page $route</h1>${List<String>.generate(20, (int line) => '<p>Line $line of page $route, ${route * line}</p>').join()}</main>',
            },
        },
      })));
      File(p.join(web, 'dartvel_routes.json')).writeAsBytesSync(manifest);
      // The same bytes under another name: an ordinary web file.
      File(p.join(web, 'data.json')).writeAsBytesSync(manifest);
    });

    test('is packed at brotli 9; every other file at the highest level', () async {
      final DVNativeCodec codec = DVNativeCodec.of(DynamicLibrary.open(library.path))!;
      final (DVAssetPack pack, _) = await build();
      expect(pack['web/dartvel_routes.json']!.encoding, DVAssetEncoding.br);
      expect(pack.readStored(pack['web/dartvel_routes.json']!), codec.encode(DVAssetEncoding.br, manifest, level: 9));
      expect(pack.readStored(pack['web/data.json']!), codec.encode(DVAssetEncoding.br, manifest));
      expect(codec.decode(DVAssetEncoding.br, pack.readStored(pack['web/dartvel_routes.json']!), manifest.length), manifest);
    });

    test('encoded ahead, it is the same pack', () async {
      final Directory shared = Directory(p.join(project.path, 'shared'));
      await dvPreEncodeWebOutput(webRoot: web, cache: shared, codecLibrary: library.path);
      final DVServerAssetsResult ahead = await dvServerAssetPack(
          projectRoot: project.path, webRoot: web, codecLibrary: library.path, encodingCache: shared);
      expect(ahead.encoded, 0);
      final DVServerAssetsResult now = await dvServerAssetPack(
          projectRoot: project.path, webRoot: web, codecLibrary: library.path,
          encodingCache: Directory(p.join(project.path, 'fresh')));
      expect(ahead.pack, now.pack);
    });
  });

  test('the declared compression is read by name, and anything else is brotli', () {
    expect(dvAssetCompression('zstd'), DVAssetCompression.zstd);
    expect(dvAssetCompression('gzip'), DVAssetCompression.gzip);
    expect(dvAssetCompression('none'), DVAssetCompression.none);
    expect(dvAssetCompression(false), DVAssetCompression.none);
    expect(dvAssetCompression(null), DVAssetCompression.brotli);
    expect(dvAssetCompression('brotli'), DVAssetCompression.brotli);
    expect(dvAssetCompression('lzma'), DVAssetCompression.brotli);
  });
}
