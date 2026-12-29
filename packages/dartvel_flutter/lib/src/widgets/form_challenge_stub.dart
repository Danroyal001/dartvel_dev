/// Away from the browser the captcha providers have no widget to draw: their
/// scripts run only in a web page. A form there gets no challenge, and a
/// server that requires one refuses it (see form_spam_guard.dart).
library;

import 'package:flutter/widgets.dart';

Widget? dvFormChallengeView({
  required String provider,
  required String siteKey,
  int? version,
  required bool dark,
  required String action,
  required void Function(String? token) onToken,
}) =>
    null;
