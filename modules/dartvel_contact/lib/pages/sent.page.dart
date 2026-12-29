import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';
import '../src/form.dart';

/// The thank-you page an accepted send goes on to, at its own address.
@DVPage(title: 'Message sent', description: 'Your message has been sent.')
@pragma('vm:entry-point')
Widget _contactSentPage(BuildContext context) => contactSentPage(context);
