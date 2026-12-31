/// [AdbirtSlot]: one place on a page where an Adbirt ad (or a house ad)
/// shows. Drawn in the application's theme, light or dark.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme, ColorScheme;

import '../dartvel_client/dartvel_client.dart';
import 'protocol.dart';
import 'runtime.dart';

/// What a slot has so far.
final class AdbirtSlotState {
  const AdbirtSlotState({this.key = '', this.shown, this.done = false, this.counted = false, this.listening = false});

  /// The slot and size it was loaded for.
  final String key;
  final AdbirtShown? shown;

  /// Whether the answer is in (an ad, or none).
  final bool done;

  /// Whether the view was reported.
  final bool counted;

  /// Whether the slot listens to the ads-off switch.
  final bool listening;

  AdbirtSlotState copyWith({String? key, AdbirtShown? shown, bool? done, bool? counted, bool? listening, bool clearShown = false}) =>
      AdbirtSlotState(
        key: key ?? this.key,
        shown: clearShown ? null : (shown ?? this.shown),
        done: done ?? this.done,
        counted: counted ?? this.counted,
        listening: listening ?? this.listening,
      );
}

/// The device's own opaque id for the SSP's frequency cap: random, kept on
/// the device, never a name or an email.
String adbirtDeviceId() {
  const String key = 'dv-adbirt-uid';
  final String? kept = DVPreferenceStore.instance.read(key);
  if (kept != null && kept.length == 32) return kept;
  final math.Random random = math.Random.secure();
  final String made = List<String>.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  DVPreferenceStore.instance.write(key, made);
  return made;
}

/// How much of [box] is inside [screen], 0 to 1.
double adbirtVisibleFraction(Rect box, Size screen) {
  if (box.isEmpty) return 0;
  final Rect seen = box.intersect(Offset.zero & screen);
  if (seen.width <= 0 || seen.height <= 0) return 0;
  return (seen.width * seen.height) / (box.width * box.height);
}

/// How often a shown ad's visibility is checked, and for how many checks
/// in a row it must be half visible to count: one second (the IAB view).
const Duration adbirtViewCheck = Duration(milliseconds: 250);
const int adbirtViewChecks = 4;

/// One place on a page for an Adbirt ad, through the SigmaDev SSP.
///
/// The same widget on every target. It always takes its height plus one
/// caption line, so the page does not move when the ad arrives; the
/// server-rendered document holds that labelled, empty box and nothing is
/// asked for on the server. On the device it asks the SSP, then Adbirt;
/// shows Adbirt's ad on a fill and the app owner's house ad otherwise;
/// reports the view once the ad has been half visible for a second; and
/// opens a tap through the SSP. With ads off (`DV.Modules.adbirt.adsOff`,
/// the same switch as `DV.Ads.adsOff`) it takes no space and asks for
/// nothing.
///
/// ```dart
/// AdbirtSlot(slot: 'home-banner', size: '320x50')
/// ```
@DVFunctionalWidget()
Widget _adbirtSlot(
  BuildContext context, {
  required String slot,
  String size = '300x250',
  double? height,
  String label = 'Advertisement',
}) {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  final AdbirtSize? parsed = AdbirtSize.tryParse(size);
  final double boxHeight = height ?? parsed?.height.toDouble() ?? 250;
  final DVSignal<AdbirtSlotState> state = context.signal<AdbirtSlotState>(const AdbirtSlotState());
  final Element element = context as Element;
  final String key = '$slot|$size';

  if (!state.value.listening) {
    void offChanged(bool off) {
      if (!element.mounted) {
        DVAdsOff.removeListener(offChanged);
        return;
      }
      state.value = state.read().copyWith(key: '', clearShown: true, done: false, counted: false);
    }

    DVAdsOff.addListener(offChanged);
    scheduleMicrotask(() => state.value = state.read().copyWith(listening: true));
  }

  if (const DVAds().adsOff) return const SizedBox.shrink();

  if (state.value.key != key) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!element.mounted || state.read().key == key) return;
      state.value = AdbirtSlotState(key: key, listening: state.read().listening);
      final AdbirtShown? shown = await AdbirtRuntime.instance.load(
        slot: slot,
        size: parsed,
        uid: adbirtDeviceId(),
        page: Uri.base.hasScheme && Uri.base.scheme.startsWith('http') ? Uri.base.toString() : null,
      );
      if (!element.mounted || state.read().key != key) return;
      state.value = state.read().copyWith(shown: shown, done: true);
    });
  }

  final AdbirtShown? shown = state.value.shown;
  final AdbirtCreative? creative = shown?.creative;
  final Color quiet = scheme.onSurfaceVariant;
  final String byline = creative == null
      ? ''
      : creative.source == AdbirtSource.house
          ? 'From this app'
          : creative.advertiserDomain == null
              ? ''
              : 'Ad by ${creative.advertiserDomain}';
  final String name = creative == null ? label : '$label: ${creative.title}. ${creative.cta}';

  final Widget box = DVBox.list(<Widget>[
    DVBox.row(<Widget>[
      DVText(label).modifier(const DVModifier().fontSize(12).color(quiet)),
      if (byline.isNotEmpty) DVText(' · $byline').modifier(const DVModifier().fontSize(12).color(quiet)),
    ]).modifier(const DVModifier().height(24)),
    DVBox(
      creative == null || shown == null
          ? const SizedBox.shrink()
          : DVNavLink.external(
              '${shown.clickUrl}',
              preview: DVLinkPreview.none,
              target: DVLinkTarget.newTab,
              tracked: false,
              padding: EdgeInsets.zero,
              semanticLabel: name,
              child: DVBox.image(
                DVImage.network('${creative.imageUrl}', alt: creative.title),
                alt: creative.title,
                height: boxHeight,
                width: double.infinity,
                fit: BoxFit.contain,
              ).modifier(const DVModifier().tooltip('${creative.title}. ${creative.cta}')),
            ),
    ).modifier(const DVModifier().height(boxHeight).width(double.infinity).semanticLabel(name)),
  ], spacing: 4);
  if (shown == null) return box;
  return AdbirtViewWatch(
    key: ValueKey<AdbirtShown>(shown),
    onSeen: () {
      state.value = state.read().copyWith(counted: true);
      unawaited(AdbirtRuntime.instance.seen(shown));
    },
    child: box,
  );
}

/// Calls [onSeen] once [child] has been half visible on the current route
/// for [adbirtViewChecks] checks in a row, one second; then stops. Its
/// timer goes with it when the slot leaves the page.
class AdbirtViewWatch extends StatefulWidget {
  const AdbirtViewWatch({super.key, required this.onSeen, required this.child});

  final VoidCallback onSeen;
  final Widget child;

  @override
  State<AdbirtViewWatch> createState() => _AdbirtViewWatchState();
}

class _AdbirtViewWatchState extends State<AdbirtViewWatch> {
  Timer? _timer;
  int _halfSeen = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(adbirtViewCheck, (_) => _check());
  }

  void _check() {
    final RenderObject? box = context.findRenderObject();
    final bool current = ModalRoute.of(context)?.isCurrent ?? true;
    if (box is RenderBox && box.hasSize && box.attached && current) {
      final Rect rect = box.localToGlobal(Offset.zero) & box.size;
      final Size screen = View.of(context).physicalSize / View.of(context).devicePixelRatio;
      _halfSeen = adbirtVisibleFraction(rect, screen) >= 0.5 ? _halfSeen + 1 : 0;
    } else {
      _halfSeen = 0;
    }
    if (_halfSeen >= adbirtViewChecks) {
      _timer?.cancel();
      _timer = null;
      widget.onSeen();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
