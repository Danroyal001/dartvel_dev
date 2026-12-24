// The iOS half of the device APIs: the Swift shim has a case for each new
// operation, and the calendar key reaches Info.plist only for an app whose
// code adds calendar events. Nothing here compiles Swift; that needs a Mac.
import 'package:dartvel_cli/src/build/ios_platform_shim.dart';
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  test('the Swift answers every device-API operation', () {
    expect(
      dvIosShimSourceOperations(dvIosPlatformShimSource()),
      containsAll(<String>[
        'screen.keepAwake',
        'screen.orientation',
        'screen.brightness',
        'screen.setBrightness',
        'battery.read',
        'review.request',
        'calendar.add',
        'links.open',
      ]),
    );
  });

  group('permissions the code implies', () {
    test('adding a calendar event asks for the calendar key', () {
      expect(
        dvIosCodePermissions(<String>[
          "await DV.Platform.calendar.add(DVCalendarEvent(title: 'x', start: now));",
        ]),
        <String>['calendar'],
      );
    });

    test(
      'a comment, or code that never touches the calendar, asks for nothing',
      () {
        expect(
          dvIosCodePermissions(<String>[
            '// DV.Platform.calendar.add(...) one day',
            'await DV.Platform.screen.keepAwake();',
          ]),
          isEmpty,
        );
      },
    );

    test(
      'the calendar key is NSCalendarsUsageDescription, with a plain sentence',
      () {
        expect(dvIosUsageKeysFor('calendar'), <String>[
          'NSCalendarsUsageDescription',
        ]);
        expect(
          dvIosDefaultUsageSentence('calendar'),
          'This app adds events to your calendar.',
        );
      },
    );
  });
}
