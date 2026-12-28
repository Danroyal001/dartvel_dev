import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';
import '../src/widgets.dart';

/// The blog's home: every live post, newest first.
@DVPage(title: 'Blog', description: 'Every post, newest first.')
@pragma('vm:entry-point')
Widget _blogIndexPage(BuildContext context) => blogListPage(context, kind: 'all', value: '', own: '/');
