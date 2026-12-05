// A data resolver is handed the query a page can read, never an ad's click id
// or utm_* tag: those are the client's, and a resolver that kept them would
// keep a page per click (and the data cache, keyed on the query, did).
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  test('a matched route carries the query without its tracking parameters', () {
    final DVPageRequest? request = dvMatchRoute('/search', <String>['/search'],
        query: <String, String>{'q': 'shoes', 'fbclid': 'IwAR1', 'utm_source': 'facebook', 'gclid': 'x'});
    expect(request!.query, <String, String>{'q': 'shoes'});
  });

  test('two ad clicks on one page are one entry of the data cache', () async {
    int resolved = 0;
    Future<DVPageData?> resolver(DVPageRequest request) async {
      resolved++;
      return DVPageData(title: 'Search ${request.query['q']}');
    }
    final DVPageDataCache cache = DVPageDataCache(ttl: const Duration(minutes: 1));
    for (final String click in <String>['IwAR1', 'IwAR2']) {
      final DVPageRequest request = dvMatchRoute('/search', <String>['/search'],
          query: <String, String>{'q': 'shoes', 'fbclid': click})!;
      await cache.resolve(request, resolver, DVPageDataMode.cache);
    }
    expect(resolved, 1);
  });
}
