/// Asking for an ad and reporting that it was seen. Imports no Flutter, so
/// it is tested as plain Dart; the slot widget calls it from the device.
library;

import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';

import 'config.dart';
import 'protocol.dart';

/// One HTTP answer: its status and body.
final class AdbirtAnswer {
  const AdbirtAnswer(this.status, this.body);

  final int status;
  final String body;
}

/// A `GET` of [url]. `DV.Http` by default; a test answers itself.
typedef AdbirtFetch = Future<AdbirtAnswer> Function(Uri url);

/// What a slot shows: the decision it came from and the ad.
final class AdbirtShown {
  const AdbirtShown(this.decision, this.creative);

  final AdbirtDecision decision;
  final AdbirtCreative creative;

  /// Where a tap goes (through the SSP).
  Uri get clickUrl => adbirtClickUrl(decision, creative);
}

/// The module's state for this process. See [AdbirtRuntime.load].
final class AdbirtRuntime {
  AdbirtRuntime();

  /// The one every slot uses.
  static AdbirtRuntime instance = AdbirtRuntime();

  /// The mount's settings, or [configure]'s.
  AdbirtConfig config = const AdbirtConfig();

  /// `DARTVEL_OFF=module:adbirt`: nothing is asked for until the server
  /// restarts without it.
  bool switchedOff = false;

  /// How a request goes out. Replaced by tests.
  AdbirtFetch fetch = dvHttpAdbirtFetch;

  /// How long the SSP and Adbirt each get to answer before the slot gives
  /// up: an ad never holds a page up.
  Duration timeout = const Duration(seconds: 4);

  /// Whether a slot should ask at all: configured, not switched off, and
  /// ads not turned off for this member ([DVAdsOff]).
  bool get mayAsk => config.isConfigured && !switchedOff && !DVAdsOff.value;

  /// The ad for [slot], or null for none (ads off, capped, no answer, a
  /// broken answer). Never throws.
  ///
  /// Asks the SSP; when the decision names an Adbirt serve address, asks
  /// Adbirt from this device (Adbirt places the visitor by the caller's
  /// address) and shows its ad on a fill. Otherwise, or on no fill, the
  /// decision's house ad, and the SSP hears about the no fill.
  Future<AdbirtShown?> load({
    required String slot,
    AdbirtSize? size,
    String? uid,
    String? page,
  }) async {
    if (!mayAsk || !adbirtSlotKeyIsValid(slot)) return null;
    final AdbirtAnswer? answer =
        await _get(adbirtDecisionUrl(config, slot: slot, size: size, uid: uid, page: page));
    if (answer == null || answer.status != 200) return null;
    final AdbirtDecision? decision = AdbirtDecision.tryParse(answer.body);
    if (decision == null || !decision.show || DVAdsOff.value) return null;

    final Uri? serve = decision.adbirtServeUrl;
    if (serve != null) {
      final AdbirtAnswer? served = await _get(serve);
      final AdbirtCreative? creative = served == null || served.status != 200 ? null : _served(served.body);
      if (creative != null) return AdbirtShown(decision, creative);
      final Uri? noFill = decision.noFillEvent;
      if (noFill != null) unawaited(_get(noFill.replace(queryParameters: <String, String>{...noFill.queryParameters, 'src': 'adbirt'})));
    }
    final AdbirtCreative? house = decision.house;
    return house == null ? null : AdbirtShown(decision, house);
  }

  /// The ad was half visible for a second: Adbirt's view links (which bill
  /// the advertiser and credit the publisher) and the SSP's count. Call it
  /// once per [AdbirtShown]. Never throws.
  Future<void> seen(AdbirtShown shown) async {
    await Future.wait(<Future<AdbirtAnswer?>>[
      for (final Uri pixel in shown.creative.impressionUrls) _get(pixel),
      _get(adbirtImpressionEventUrl(shown.decision, shown.creative)),
    ]);
  }

  Future<AdbirtAnswer?> _get(Uri url) async {
    try {
      return await fetch(url).timeout(timeout);
    } on Object {
      return null;
    }
  }

  static AdbirtCreative? _served(String body) {
    try {
      final Object? json = jsonDecode(body);
      return json is Map ? adbirtServedCreative(json.cast<String, Object?>()) : null;
    } on FormatException {
      return null;
    }
  }
}

const String _sspHost = 'adbirtSsp';
const String _serveHost = 'adbirtServe';

/// [AdbirtRuntime.fetch]'s default: `DV.Http`, through two hosts declared
/// once with fixed base URLs -- the SigmaDev SSP and Adbirt's serve host --
/// so the build reads every place the module reaches. One attempt, a short
/// timeout, no credentials. Any other address is refused unsent.
Future<AdbirtAnswer> dvHttpAdbirtFetch(Uri url) async {
  final String name;
  if (url.scheme == 'https' && url.host == 'ssp.sigmadev.digital' && !url.hasPort) {
    name = _sspHost;
    try {
      const DVHttp().host(_sspHost);
    } on DVHttpUndeclaredHostException {
      const DVHttp().declare(_sspHost, const DVHttpHostConfig(baseUrl: adbirtSspBase, timeout: Duration(seconds: 4)));
    }
  } else if (url.scheme == 'https' && url.host == 'dsp.adbirt.com' && !url.hasPort) {
    name = _serveHost;
    try {
      const DVHttp().host(_serveHost);
    } on DVHttpUndeclaredHostException {
      const DVHttp().declare(_serveHost, const DVHttpHostConfig(baseUrl: adbirtServeBase, timeout: Duration(seconds: 4)));
    }
  } else {
    return const AdbirtAnswer(0, '');
  }
  final Response response = await const DVHttp().host(name).get(url.hasQuery ? '${url.path}?${url.query}' : url.path, attempts: 1);
  return AdbirtAnswer(response.status, await response.body?.text() ?? '');
}

