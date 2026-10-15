import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  test(
    'request-time ordinary route resolver falls back only when unmatched',
    () async {
      var reads = 0;
      final resolve = dvRoutePageResolver({
        '/days/:day': (request) => DVPageData(
          title: request.params['day']!,
          text: ['read ${++reads}'],
        ),
      }, fallback: (_) => const DVPageData(title: 'model'));
      final request = DVPageRequest(
        path: '/days/2026-10-15',
        pattern: '/days/:day',
        params: const {},
      );
      expect((await resolve(request))!.text, ['read 1']);
      expect((await resolve(request))!.text, ['read 2']);
      expect(
        (await resolve(
          const DVPageRequest(path: '/other', pattern: '/other', params: {}),
        ))!.title,
        'model',
      );
    },
  );
  test('semantic document escapes text and refuses script links, cache round trips', () {
    final data = DVPageData(
      title: 'Jobs',
      document: [
        const DVDocumentBlock.heading('<Jobs>',level:1),
      const DVDocumentBlock.link('Job','/job/one',headingLevel:3),
      const DVDocumentBlock.button('Copy letter'),
      const DVDocumentBlock.input('Note',value:'saved <note>'),
      const DVDocumentBlock.select('Status',options:['','applied'],value:'applied'),
        const DVDocumentBlock.link('Apply & read', '/jobs/one'),
        const DVDocumentBlock.link('bad', 'javascript:alert(1)'),
        const DVDocumentBlock.paragraph('<script>alert(1)</script>'),
      ],
    );
    final kept = DVPageData.fromJson(data.toJson());
    final html = dvRenderPage(
      shell: '<html><head></head><body></body></html>',
      path: '/',
      data: kept,
    );
    expect(html, contains('<h1>&lt;Jobs&gt;</h1>'));
    expect(html,contains('<h3><a'));
    expect(html,contains('Copy letter</button>'));
    expect(html,contains('data-dv-field="Note"'));
    expect(html,contains('value="saved &lt;note&gt;"'));
    expect(html,contains('selected')); 
    expect(html, contains('href="&#47;jobs&#47;one"'));
    expect(html, isNot(contains('href="javascript:')));
    expect(html, isNot(contains('<script>alert(1)</script>')));
  });
}
