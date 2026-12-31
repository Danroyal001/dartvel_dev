// The Cloud, Privacy, Terms and Flutter-without-a-Mac pages say what Cloud
// does today.
//
// Each claim removed here was once on a page and was false: builds "not open
// yet" while Cloud was building, a cloud build that "publishes when it
// succeeds" while the API refuses a publish, "Dartvel Cloud is not open"
// while sign-up was live. The wording is read from source, so a sentence
// written in a hurry cannot bring one back.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A page's source with comments dropped and adjacent string literals and
/// whitespace joined, so a sentence split over lines is one sentence.
String flat(String path) =>
    File(path)
        .readAsLinesSync()
        .where((String line) => !line.trimLeft().startsWith('//'))
        .join('\n')
        .replaceAll(RegExp(r"'\s*\n\s*'"), '')
        .replaceAll(RegExp(r'\s+'), ' ');

void main() {
  final String cloud = flat('lib/pages/cloud.dart');

  test('the Cloud page does not call builds closed or machines absent', () {
    for (final String stale in <String>[
      'NOT OPEN YET',
      'No machines take customer builds yet',
      'Hosted build machines',
      'do not take these builds from customers yet',
      'Ten targets built end to end',
    ]) {
      expect(cloud, isNot(contains(stale)), reason: stale);
    }
  });

  test('the Cloud page names the targets Cloud builds, and the ones it refuses', () {
    expect(cloud, contains('CLOUD BUILDS · OPEN ON PAID PLANS'));
    for (final String open in <String>[
      'web, web-server, Android (APK and App Bundle) and Linux desktop',
      'iOS, macOS and Apple TV simulator builds run on Macs',
    ]) {
      expect(cloud, contains(open), reason: open);
    }
    expect(
      cloud,
      contains(
        'Not open yet: Windows, Tizen, Sony eLinux, the extensions and VS Code',
      ),
    );
    // The commands shown are for targets Cloud takes; Tizen and VS Code
    // builds are refused before they are queued.
    expect(cloud, isNot(contains('dartvel build tizen --cloud')));
    expect(cloud, isNot(contains('dartvel build vscode --cloud')));
    expect(cloud, isNot(contains('dartvel build tvos --cloud')));
  });

  test('the Cloud page does not sell a store upload that Cloud refuses', () {
    for (final String stale in <String>[
      'publishes when it succeeds',
      'Build and upload to Google Play or the App Store in one step',
      'dartvel deploy --store play --cloud',
      '--store testflight',
      'is signed on a Mac with the certificate you keep in Cloud',
    ]) {
      expect(cloud, isNot(contains(stale)), reason: stale);
    }
    expect(
      cloud,
      contains(
        'Uploading to Google Play or the App Store from Cloud is not open',
      ),
    );
    expect(cloud, contains("SiteCard( 'Store upload from Cloud'"));
  });

  test(
    'hosted OTA is badged built, and its commands carry the signing keys',
    () {
      expect(cloud, contains("SiteCard( 'Hosted OTA patches'"));
      final int card = cloud.indexOf("SiteCard( 'Hosted OTA patches'");
      expect(cloud.substring(card, card + 260), contains('built: true'));
      expect(cloud, contains('--public-key public.pem'));
      expect(cloud, contains('--private-key private.pem'));
      expect(cloud, isNot(contains("SiteCard( 'OTA patches on Cloud'")));
    },
  );

  test('the Cloud page does not say card payment works', () {
    expect(cloud, isNot(contains('by card, bank transfer or USSD')));
    expect(cloud, contains("SiteCard( 'Plans and payment'"));
    final int card = cloud.indexOf("SiteCard( 'Plans and payment'");
    expect(cloud.substring(card, card + 360), contains('built: false'));
  });

  test(
    'the plan prices are the ones plans.dart sets, when it is checked out',
    () {
      File? plans;
      for (final String root in <String>[
        if (Platform.environment['DARTVEL_ENTERPRISE'] != null)
          Platform.environment['DARTVEL_ENTERPRISE']!,
        '../../../dartvel_enterprise',
        '/workspaces/dartvel_enterprise',
      ]) {
        final File candidate = File(
          '$root/apps/cloud_dashboard/lib/backend/hosting/plans.dart',
        );
        if (candidate.existsSync()) plans = candidate;
      }
      if (plans == null) {
        markTestSkipped(
          'no dartvel_enterprise checkout; set DARTVEL_ENTERPRISE',
        );
        return;
      }
      final String source = plans.readAsStringSync();
      expect(source, contains('priceUsdCents: 4500'));
      expect(source, contains('priceNgn: 61500'));
      expect(source, contains('priceUsdCents: 49900'));
      expect(source, contains('priceNgn: 680500'));
      expect(source, contains('buildMinutes: 100,'));
      expect(source, contains('buildMinutes: 1000,'));
      // The page, in the same figures. Memory is written in words, because the
      // site never prints a size in MB (server_claims_test).
      expect(source, contains('memoryMegabytes: 512'));
      expect(cloud, contains(r'Pro: \$45 a month, or ₦61,500.'));
      expect(cloud, contains('half a gigabyte of memory'));
      expect(cloud, contains('100 build minutes a month'));
      expect(cloud, contains(r'Business: \$499 a month, or ₦680,500.'));
      expect(cloud, contains('4 GB of memory'));
      expect(cloud, contains('1,000 build minutes a month'));
    },
  );

  test('Privacy and Terms say Cloud is open', () {
    final String privacy = flat('lib/pages/privacy.dart');
    final String terms = flat('lib/pages/terms.dart');
    for (final String text in <String>[privacy, terms]) {
      expect(text, isNot(contains('not open yet')));
      expect(text, isNot(contains('will be published here')));
    }
    expect(privacy, contains('Last updated 10 December 2026.'));
    expect(
      privacy,
      contains('Sign-up and hosting on Dartvel Cloud are open and paid'),
    );
    expect(terms, contains('Sign-up and hosting on Dartvel Cloud are open'));
  });

  // The owner approved these refund and cancellation terms on 30 December
  // 2026. Each one is a promise to a paying customer, so the wording is
  // pinned: a later edit that drops or softens one fails here.
  test('Terms state the approved refund and cancellation terms', () {
    final String terms = flat('lib/pages/terms.dart');
    expect(terms, contains('Last updated 30 December 2026.'));
    expect(
      terms,
      isNot(contains('Refund and cancellation terms are not on this page yet')),
    );
    for (final String promise in <String>[
      'You can cancel any time.',
      'Your plan stays active until the end of the last month you paid for, '
          'then it stops. We make no further charges.',
      'We do not refund part of a month.',
      // Prepaid plans (coordinator default, 30 Dec; the owner may change it).
      "If you paid for several months ahead, we don\\'t refund the months "
          "you haven\\'t used yet, unless the charge was a mistake.",
      'If we charged you by mistake, such as a double charge, a charge after '
          'you cancelled, or the wrong amount, tell us within 14 days and we '
          'refund it in full.',
      // How to cancel: the support address, and closing the account in
      // Cloud's Settings (live since dartvel_enterprise #78, 31 Dec 2026).
      'To cancel, email info@sigmadev.digital from the address on your '
          'account.',
      'To close your account yourself, sign in to Dartvel Cloud, open '
          'Settings and choose Delete my account. That takes your hosted apps '
          'offline at once.',
      // How to ask for a refund, and the times Flutterwave, the provider
      // Cloud checkout uses, publishes for refunds to show up
      // (flutterwave.com/us/support/my-account/refunding-customers).
      'with the date and amount of the charge',
      'a card refund takes 3 to 15 business days to show up, and a bank '
          'transfer refund takes 24 to 48 business hours',
    ]) {
      expect(terms, contains(promise), reason: promise);
    }
    // No refund promise beyond the approved ones: the only figures in a
    // refund sentence are the 14 days and Flutterwave's published times.
    for (final RegExpMatch match in RegExp(
      r'[^.]*refund[^.]*\d[^.]*\.',
      caseSensitive: false,
    ).allMatches(terms)) {
      final String sentence = match.group(0)!;
      expect(
        sentence.contains('14 days') || sentence.contains('3 to 15 business days'),
        isTrue,
        reason: sentence,
      );
    }
  });

  test(
    'Flutter without a Mac names Expo as Expo does today, and Cloud as it is',
    () {
      final String page = flat('lib/pages/flutter-without-a-mac.dart');
      for (final String stale in <String>[
        'EAS Build',
        'Cloud is built and not open yet',
        'Dartvel Cloud is not open',
        'when Cloud opens',
        '99 USD',
        'free macOS minutes',
      ]) {
        expect(page, isNot(contains(stale)), reason: stale);
      }
      expect(page, contains('npx eas-cli@latest go'));
      expect(page, contains('TestFlight'));
      expect(page, contains('Expo Build'));
      expect(
        page,
        contains(
          'A signed IPA for a device or the App Store is not available from Cloud',
        ),
      );
    },
  );
}
