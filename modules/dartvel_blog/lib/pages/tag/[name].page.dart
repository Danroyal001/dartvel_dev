import 'package:flutter/widgets.dart';

import '../../dartvel_client/dartvel_client.dart';
import '../../src/widgets.dart';

/// The posts carrying one tag.
@DVPage(title: 'Tag')
@pragma('vm:entry-point')
Widget _blogTagPage(BuildContext context) {
  final String name = context.dvParams['name'] ?? '';
  return blogListPage(context, kind: 'tag', value: name, own: '/tag/$name');
}
