// Local browser evidence for a built street fixture. No deployment.
// dart run packages/dartvel_cli/tool/scene_cpu_browser_check.dart http://127.0.0.1:8769 evidence-dir
import 'dart:convert';
import 'dart:io';

import 'package:puppeteer/puppeteer.dart';

Future<void> main(List<String> args) async {
  if (args.length != 2) {
    throw ArgumentError('Expected URL and evidence directory');
  }
  final out = Directory(args[1])..createSync(recursive: true);
  final client = HttpClient();
  late final String html;
  late final int status;
  try {
    final response = await (await client.getUrl(Uri.parse(args[0]))).close();
    status = response.statusCode;
    html = await utf8.decoder.bind(response).join();
  } finally {
    client.close();
  }
  final ssrHeading = html.contains('CPU street proof');
  final ssrStreet = html.contains('Your street in Lagos');
  final browser = await puppeteer.launch(
    executablePath:
        Platform.environment['CHROME_EXECUTABLE'] ?? '/usr/bin/google-chrome',
    headless: true,
    noSandboxFlag: true,
    args: ['--disable-gpu', '--disable-webgl', '--disable-software-rasterizer'],
    defaultViewport: const DeviceViewport(width: 1000, height: 650),
  );
  final logs = <String>[];
  try {
    final page = await browser.newPage();
    page.onConsole.listen((msg) => logs.add(msg.text ?? '<empty>'));
    page.onError.listen((error) => logs.add('PAGE ERROR: $error'));
    await page.goto(args[0]);
    await Future<void>.delayed(const Duration(seconds: 15));
    final webgl = await page.evaluate<bool>('''() => {
      const canvas = document.createElement('canvas');
      return !!(canvas.getContext('webgl2') || canvas.getContext('webgl'));
    }''');
    final before = await page.screenshot();
    await File('${out.path}/street-no-webgl.png').writeAsBytes(before);
    await page.mouse.move(const Point(500, 325));
    await page.mouse.down();
    await page.tracing.start(
      categories: [
        'devtools.timeline',
        'disabled-by-default-devtools.timeline.frame',
        'cc',
        'viz',
      ],
    );
    final watch = Stopwatch()..start();
    for (int i = 0; i < 120; i++) {
      await page.mouse.move(Point(500 + 100 * (i % 40) / 40, 325 + (i % 20)));
    }
    watch.stop();
    await page.mouse.up();
    final trace = StringBuffer();
    await page.tracing.stop(trace);
    File('${out.path}/drag-trace.json').writeAsStringSync(trace.toString());
    final events = (jsonDecode(trace.toString()) as Map)['traceEvents'] as List;
    final drawTimes =
        events
            .whereType<Map>()
            .where((event) => event['name'] == 'DrawFrame')
            .map((event) => (event['ts'] as num).toDouble())
            .toSet()
            .toList()
          ..sort();
    final observedFps = drawTimes.length > 1
        ? (drawTimes.length - 1) * 1000000 / (drawTimes.last - drawTimes.first)
        : 0.0;

    final after = await page.screenshot();
    await File('${out.path}/street-orbit.png').writeAsBytes(after);
    final changed =
        before.length != after.length ||
        List.generate(
          before.length,
          (i) => i,
        ).any((i) => before[i] != after[i]);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await page.tracing.start(categories: ['cc', 'viz']);
    await Future<void>.delayed(const Duration(seconds: 2));
    final idleTrace = StringBuffer();
    await page.tracing.stop(idleTrace);
    final idleEvents =
        (jsonDecode(idleTrace.toString()) as Map)['traceEvents'] as List;
    final idleFrames = idleEvents.whereType<Map>().where(
      (event) => event['name'] == 'DrawFrame',
    ).length;
    File('${out.path}/accessibility.txt').writeAsStringSync(
      '${await page.accessibility.snapshot()}',
    );
    final result = {
      'httpStatus': status,
      'ssrHeading': ssrHeading,
      'ssrStreetLabel': ssrStreet,
      'webglAvailable': webgl,
      'orbitScreenshotChanged': changed,
      'dragInputEvents': 120,
      'compositorDrawFrames': drawTimes.length,
      'observedCompositorFps': observedFps,
      'dragElapsedMs': watch.elapsedMilliseconds,
      'idleObservationMs': 2000,
      'idleCompositorDrawFrames': idleFrames,
      'console': logs,
    };
    File('${out.path}/browser.json').writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(result)}\n',
    );
    stdout.writeln(jsonEncode(result));
    if (status != 200 || !ssrHeading || !ssrStreet) {
      throw StateError('Server-rendered street heading/label missing');
    }
    if (webgl) throw StateError('WebGL was not disabled');
    if (!changed) throw StateError('Orbit did not change rendered pixels');
    if (idleFrames > 2) {
      throw StateError('Idle street kept drawing compositor frames: $idleFrames');
    }
    if (observedFps < 30) {
      throw StateError('Compositor did not reach 30fps: $observedFps');
    }
  } finally {
    await browser.close();
  }
}
