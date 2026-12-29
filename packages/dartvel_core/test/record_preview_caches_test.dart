// A record preview is never kept: the server's page caches step aside while
// one is being served, so the draft is never handed to the next visitor and a
// page kept from before is never handed to the previewer.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

const DVRecordPreview _preview = DVRecordPreview(
  table: 'articles',
  key: 'launch',
  values: <String, Object?>{'id': 'launch', 'title': 'Draft'},
  lifetime: Duration(hours: 1),
);

void main() {
  test('page data is resolved afresh in a preview, and not kept for anybody',
      () async {
    final DVPageDataCache cache = DVPageDataCache(ttl: const Duration(hours: 1));
    String title = 'Published';
    Future<DVPageData?> resolver(DVPageRequest _) async =>
        DVPageData(title: title);
    const DVPageRequest request = DVPageRequest(
      path: '/articles/launch',
      pattern: '/articles/:id',
      params: <String, String>{'id': 'launch'},
    );

    expect((await cache.resolve(request, resolver, DVPageDataMode.cache))!.title,
        'Published');
    title = 'Draft';
    final DVPageData? previewed = await DVRecordPreview.run(_preview,
        () => cache.resolve(request, resolver, DVPageDataMode.cache));
    expect(previewed!.title, 'Draft',
        reason: 'the page kept from before is not the preview');
    title = 'Published again';
    expect((await cache.resolve(request, resolver, DVPageDataMode.cache))!.title,
        'Published',
        reason: 'the preview did not replace what is kept');
  });

  test('a rendered page is not kept while a preview is served', () {
    bool mayKeep() => dvMayCacheRenderedPage(
          'GET',
          const <String, String>{},
          <String, Object?>{'guarded': false},
          staticContent: true,
        );
    expect(mayKeep(), isTrue);
    expect(DVRecordPreview.run(_preview, mayKeep), isFalse);
  });
}
