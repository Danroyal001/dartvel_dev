import 'package:flutter/widgets.dart';

import '../../dartvel_client/dartvel_client.dart';
import '../../src/widgets.dart';

/// One author's posts.
@DVPage(title: 'Author')
@pragma('vm:entry-point')
Widget _blogAuthorPage(BuildContext context) {
  final String name = context.dvParams['name'] ?? '';
  return blogListPage(context, kind: 'author', value: name, own: '/author/$name');
}
