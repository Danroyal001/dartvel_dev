/// No AdMob carrier: the web, where AdSense draws the slot.
library;

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/widgets.dart';

/// Never installed on the web; an empty box if it were.
Widget googleAdsAdMobBanner(BuildContext context, DVAdMobBannerRequest request) => const SizedBox.shrink();
