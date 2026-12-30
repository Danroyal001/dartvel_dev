// The one "ads off" switch every ad source honours: the framework's AdSense
// and AdMob slot, the Google ads module and the Adbirt module. A paying
// member turns ads off once and no source asks for an ad again, on any
// target. The silent failure is a second switch that one source forgets.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  setUp(DVAdsOff.resetForTest);

  test('ads are on until something turns them off', () {
    expect(DVAdsOff.value, isFalse);
  });

  test('turning ads off is heard by every listener, once per change', () {
    final List<bool> heard = <bool>[];
    DVAdsOff.addListener(heard.add);
    DVAdsOff.value = true;
    DVAdsOff.value = true;
    DVAdsOff.value = false;
    expect(heard, <bool>[true, false]);
  });

  test('the choice is kept where the device keeps it, and read back', () {
    final Map<String, String> kept = <String, String>{};
    DVAdsOff.keepWith(read: () => kept['off'], write: (String? v) {
      if (v == null) {
        kept.remove('off');
      } else {
        kept['off'] = v;
      }
    });
    DVAdsOff.value = true;
    expect(kept['off'], '1');

    DVAdsOff.resetForTest();
    DVAdsOff.keepWith(read: () => kept['off'], write: (String? v) {});
    expect(DVAdsOff.value, isTrue);
  });

  test('a choice made before a store is attached is kept once one is', () {
    DVAdsOff.value = true;
    final Map<String, String> kept = <String, String>{};
    DVAdsOff.keepWith(read: () => kept['off'], write: (String? v) => v == null ? kept.remove('off') : kept['off'] = v);
    expect(kept['off'], '1');
    expect(DVAdsOff.value, isTrue);
  });

  test('a listener removed hears nothing more', () {
    final List<bool> heard = <bool>[];
    DVAdsOff.addListener(heard.add);
    DVAdsOff.removeListener(heard.add);
    DVAdsOff.value = true;
    expect(heard, isEmpty);
  });
}
