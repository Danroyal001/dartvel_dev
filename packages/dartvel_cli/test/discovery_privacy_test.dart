import 'package:dartvel_cli/src/build/static_seo.dart';
import 'package:test/test.dart';

void main() {
  test('resolved records retain the guard on their parameterized route', () {
    expect(
      dvPublicDiscoveryRoutes(
        routes: ['/orders/one', '/about'],
        guarded: {'/orders/:id'},
      ),
      ['/about'],
    );
  });
}
