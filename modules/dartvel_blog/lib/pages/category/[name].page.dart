import 'package:flutter/widgets.dart';

import '../../dartvel_client/dartvel_client.dart';
import '../../src/widgets.dart';

/// One category's posts.
@DVPage(title: 'Category')
@pragma('vm:entry-point')
Widget _blogCategoryPage(BuildContext context) {
  final String name = context.dvParams['name'] ?? '';
  return blogListPage(context, kind: 'category', value: name, own: '/category/$name');
}
