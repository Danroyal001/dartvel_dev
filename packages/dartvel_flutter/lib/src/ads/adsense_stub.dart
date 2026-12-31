/// AdSense off the web: there is no page to load it into.
library;

import 'package:flutter/widgets.dart';

/// Loads the AdSense script. Nothing off the web.
void dvLoadAdSense(String publisherId, {required bool nonPersonalised}) {}

/// One AdSense unit, or null off the web.
Widget? dvAdSenseUnit({
  required String publisherId,
  required String slot,
  required bool nonPersonalised,
  required bool testMode,
  VoidCallback? onUnfilled,
}) =>
    null;
