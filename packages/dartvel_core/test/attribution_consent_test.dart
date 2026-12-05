// Where a visitor came from is kept on their device only once they allow
// measurement. Until then the landing's campaign and referrer are held in
// memory for this page load; a grant writes them, a refusal or a withdrawal
// removes them -- including what an earlier version wrote before asking.
//
// The silent failure: storage written before consent looks exactly like
// storage written after it, and "reject" that still leaves a key behind is
// not a rejection.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

class MapStorage implements DVAttributionStorage {
  final Map<String, String> values = <String, String>{};

  @override
  String? read(String key) => values[key];

  @override
  void write(String key, String value) => values[key] = value;

  @override
  void remove(String key) => values.remove(key);
}

DVAnalyticsSettings settings({bool interactions = false}) =>
    DVAnalyticsSettings.fromConfig(<String, Object?>{
      'consent': <String, Object?>{
        'version': '2026-12-05',
        'categories': <String, Object?>{
          'essential': <String, Object?>{'required': true},
          'analytics': <String, Object?>{'default': 'denied'},
        },
      },
      if (interactions) 'interactions': true,
    });

void main() {
  late MapStorage storage;
  final Uri landing = Uri.parse(
      'https://dorxtra.com/?utm_source=instagram&utm_campaign=dec&fbclid=abc');

  setUp(() {
    storage = MapStorage();
    DVAnalyticsRuntime.resetForTest();
    DVAttribution.resetForTest();
  });

  tearDown(DVAttribution.resetForTest);

  group('on its own', () {
    test('nothing is written before persistence is allowed; the touches are '
        'still known for this page load', () {
      final DVAttribution attribution = DVAttribution(storage: storage)
        ..capture(landing, referrer: 'https://l.instagram.com/');
      expect(storage.values, isEmpty);
      expect(attribution.lastTouch!.source, 'instagram');
      expect(attribution.visit!.campaign, 'dec');
    });

    test('allowing persistence writes what was captured', () {
      final DVAttribution attribution = DVAttribution(storage: storage)
        ..capture(landing);
      attribution.allowPersistence();
      expect(storage.values[DVAttribution.storageKey], contains('instagram'));
    });

    test('forgetting removes the stored key and the touches', () {
      final DVAttribution attribution = DVAttribution(storage: storage)
        ..capture(landing)
        ..allowPersistence();
      attribution.forget();
      expect(storage.values.containsKey(DVAttribution.storageKey), isFalse);
      expect(attribution.firstTouch, isNull);
      expect(attribution.lastTouch, isNull);
      expect(attribution.visit, isNull);
    });

    test('what an earlier visit stored is not read before persistence is '
        'allowed, and forgetting removes it', () {
      storage.values[DVAttribution.storageKey] =
          '{"firstTouch":{"utm_source":"old","at":"2026-11-01T00:00:00.000Z"}}';
      final DVAttribution attribution = DVAttribution(storage: storage)
        ..capture(Uri.parse('https://dorxtra.com/'));
      expect(attribution.firstTouch!.source, isNull);
      attribution.forget();
      expect(storage.values, isEmpty);
    });
  });

  group('with DV.Analytics', () {
    for (final bool interactions in <bool>[false, true]) {
      test(
          'storage follows the measurement category: empty before consent, '
          'written on grant, removed on withdrawal'
          '${interactions ? ' (interactions on)' : ''}', () async {
        final DVAttribution attribution = DVAttribution(storage: storage);
        DVAttribution.installForTest(attribution);
        attribution.capture(landing, referrer: 'https://l.instagram.com/');

        final DVAnalyticsRuntime runtime = DVAnalyticsRuntime.start(
          settings: settings(interactions: interactions),
          database: MemoryDVDatabaseAdapter.new,
        );
        final DVConsent consent = await runtime.consent;
        await Future<void>.delayed(Duration.zero);
        expect(storage.values, isEmpty, reason: 'nobody has answered yet');

        await consent.record(<DVConsentCategory, bool>{
          const DVConsentCategory('analytics'): true,
        });
        expect(storage.values[DVAttribution.storageKey], contains('instagram'));

        await consent.record(<DVConsentCategory, bool>{
          const DVConsentCategory('analytics'): false,
        });
        expect(storage.values, isEmpty);
        expect(attribution.lastTouch, isNull);
      });
    }

    test('a refusal on a later visit removes what was stored', () async {
      storage.values[DVAttribution.storageKey] =
          '{"firstTouch":{"utm_source":"old","at":"2026-11-01T00:00:00.000Z"}}';
      final DVAttribution attribution = DVAttribution(storage: storage);
      DVAttribution.installForTest(attribution);
      attribution.capture(Uri.parse('https://dorxtra.com/'));
      final DVAnalyticsRuntime runtime = DVAnalyticsRuntime.start(
          settings: settings(), database: MemoryDVDatabaseAdapter.new);
      final DVConsent consent = await runtime.consent;
      await consent.record(<DVConsentCategory, bool>{
        const DVConsentCategory('analytics'): false,
      });
      expect(storage.values, isEmpty);
    });
  });
}
