// Asking for an ad and reporting the view, against a fake network.
//
// The silent failures: a request sent while ads are off (a paying member
// still tracked and shown ads), Adbirt asked from somewhere other than the
// device, a no fill nobody hears about (the SSP's fill rate lies), a view
// that credits the SSP but not Adbirt (the publisher is never paid), and a
// network error that reaches the page.
import 'dart:convert';

import 'package:dartvel_adbirt/dartvel_adbirt.dart';
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

const String _serve = 'https://dsp.adbirt.com/api/serve?slot=slot_0123456789abcdef01234567&page=x&w=300';

String _decision({bool show = true, bool adbirt = true}) => jsonEncode(<String, Object?>{
      'show': show,
      'reason': show ? 'ok' : 'ads_off',
      'requestId': 'r_1',
      if (adbirt) 'adbirt': <String, Object?>{'serveUrl': _serve},
      'house': <String, Object?>{
        'title': 'ChopDesk',
        'imageUrl': 'https://ssp.sigmadev.digital/house/chopdesk.png',
        'clickUrl': 'https://ssp.sigmadev.digital/v1/click?r=r_1&sig=h&src=house&to=house%3Achopdesk',
      },
      'events': <String, Object?>{
        'impression': 'https://ssp.sigmadev.digital/v1/event?k=imp&r=r_1&sig=i',
        'nofill': 'https://ssp.sigmadev.digital/v1/event?k=nofill&r=r_1&sig=n',
        'click': 'https://ssp.sigmadev.digital/v1/click?r=r_1&sig=c',
      },
    });

final String _filled = jsonEncode(<String, Object?>{
  'fill': true,
  'ad': <String, Object?>{
    'title': 'Fresh bread',
    'imageUrl': 'https://storage.googleapis.com/a.png',
    'clickUrl': 'https://dsp.adbirt.com/api/serve/click?d=a&s=b',
    'impressionUrls': <String>['https://dsp.adbirt.com/api/serve/impression?d=1&s=2'],
  },
});

void main() {
  late List<Uri> asked;
  late Map<String, AdbirtAnswer> answers;
  late AdbirtRuntime runtime;

  setUp(() {
    DVAdsOff.resetForTest();
    asked = <Uri>[];
    answers = <String, AdbirtAnswer>{};
    runtime = AdbirtRuntime()
      ..config = const AdbirtConfig(app: 'wahala')
      ..fetch = (Uri url) async {
        asked.add(url);
        final String key = '${url.host}${url.path}';
        final AdbirtAnswer? answer = answers[key];
        if (answer == null) throw StateError('offline');
        return answer;
      };
  });

  test('Adbirt fills: its ad, asked from this device', () async {
    answers['ssp.sigmadev.digital/v1/ad'] = AdbirtAnswer(200, _decision());
    answers['dsp.adbirt.com/api/serve'] = AdbirtAnswer(200, _filled);
    final AdbirtShown? shown = await runtime.load(slot: 'home-banner', size: const AdbirtSize(300, 250), uid: 'u1');
    expect(shown!.creative.source, AdbirtSource.adbirt);
    expect(shown.creative.title, 'Fresh bread');
    expect(asked.map((Uri u) => u.host), <String>['ssp.sigmadev.digital', 'dsp.adbirt.com']);
    expect(shown.clickUrl.queryParameters['to'], 'https://dsp.adbirt.com/api/serve/click?d=a&s=b');
  });

  test('Adbirt has none: the house ad, and the SSP hears about the no fill', () async {
    answers['ssp.sigmadev.digital/v1/ad'] = AdbirtAnswer(200, _decision());
    answers['dsp.adbirt.com/api/serve'] = const AdbirtAnswer(200, '{"fill":false}');
    answers['ssp.sigmadev.digital/v1/event'] = const AdbirtAnswer(204, '');
    final AdbirtShown? shown = await runtime.load(slot: 'home-banner');
    expect(shown!.creative.source, AdbirtSource.house);
    await Future<void>.delayed(Duration.zero);
    final Uri noFill = asked.firstWhere((Uri u) => u.path == '/v1/event');
    expect(noFill.queryParameters['k'], 'nofill');
    expect(noFill.queryParameters['src'], 'adbirt');
  });

  test('no Adbirt slot linked: the house ad, Adbirt not asked', () async {
    answers['ssp.sigmadev.digital/v1/ad'] = AdbirtAnswer(200, _decision(adbirt: false));
    final AdbirtShown? shown = await runtime.load(slot: 'home-banner');
    expect(shown!.creative.source, AdbirtSource.house);
    expect(asked.where((Uri u) => u.host == 'dsp.adbirt.com'), isEmpty);
  });

  test('ads off: nothing is asked for, from anyone', () async {
    DVAdsOff.value = true;
    answers['ssp.sigmadev.digital/v1/ad'] = AdbirtAnswer(200, _decision());
    expect(await runtime.load(slot: 'home-banner'), isNull);
    expect(asked, isEmpty);
  });

  test('not configured or switched off: nothing is asked for', () async {
    runtime.config = const AdbirtConfig();
    expect(await runtime.load(slot: 'home-banner'), isNull);
    runtime
      ..config = const AdbirtConfig(app: 'wahala')
      ..switchedOff = true;
    expect(await runtime.load(slot: 'home-banner'), isNull);
    expect(asked, isEmpty);
  });

  test('the SSP says no: no ad', () async {
    answers['ssp.sigmadev.digital/v1/ad'] = AdbirtAnswer(200, _decision(show: false));
    expect(await runtime.load(slot: 'home-banner'), isNull);
  });

  test('the network down or a broken answer: no ad, no exception', () async {
    expect(await runtime.load(slot: 'home-banner'), isNull);
    answers['ssp.sigmadev.digital/v1/ad'] = const AdbirtAnswer(200, '<html>');
    expect(await runtime.load(slot: 'home-banner'), isNull);
    answers['ssp.sigmadev.digital/v1/ad'] = AdbirtAnswer(200, _decision());
    expect((await runtime.load(slot: 'home-banner'))!.creative.source, AdbirtSource.house);
  });

  test('seen: every Adbirt view link and the SSP count, with the source', () async {
    answers['ssp.sigmadev.digital/v1/ad'] = AdbirtAnswer(200, _decision());
    answers['dsp.adbirt.com/api/serve'] = AdbirtAnswer(200, _filled);
    final AdbirtShown shown = (await runtime.load(slot: 'home-banner'))!;
    asked.clear();
    await runtime.seen(shown);
    expect(asked.map((Uri u) => '${u.host}${u.path}'),
        unorderedEquals(<String>['dsp.adbirt.com/api/serve/impression', 'ssp.sigmadev.digital/v1/event']));
    final Uri count = asked.firstWhere((Uri u) => u.path == '/v1/event');
    expect(count.queryParameters['k'], 'imp');
    expect(count.queryParameters['src'], 'adbirt');
  });
}
