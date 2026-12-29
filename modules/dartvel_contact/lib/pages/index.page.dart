import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';
import '../src/form.dart';

/// The contact form.
@DVPage(title: 'Contact', description: 'Send us a message.')
@pragma('vm:entry-point')
Widget _contactIndexPage(BuildContext context) => contactPage(context);
