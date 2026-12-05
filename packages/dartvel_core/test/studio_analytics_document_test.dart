// The Analytics screen is a document like every Studio screen: the numbers
// are in the server-rendered page, so find, print and a screen reader reach
// them before the app paints, and nothing about one visitor is in it.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  final DVStudioScreenSpec screen = dvStudioScreenFor('analytics')!;

  test('the screen is listed, with its own URL', () {
    expect(dvStudioScreens.map((DVStudioScreenSpec s) => s.id),
        contains('analytics'));
    expect(dvStudioTargetFor('/__studio/analytics', mount: '/__studio')?.screen.id,
        'analytics');
  });

  test('the counts are written into the document as tables', () async {
    final DVInteractionStore store = DVInteractionStore(
        records: DVMemoryRecordEngine(), clock: () => DateTime.utc(2026, 12, 4));
    await store.ingest(const <DVInteraction>[
      DVInteraction(
          kind: DVInteractionKind.pageView,
          route: '/',
          entry: true,
          referrer: 'www.google.com'),
      DVInteraction(
          kind: DVInteractionKind.event,
          route: '/',
          name: 'book_whatsapp',
          element: 'Book on WhatsApp',
          outbound: 'wa.me'),
    ]);
    final DVStudioDocument document = dvStudioDocumentFor(
      DVStudioTarget(screen: screen),
      mount: '/__studio',
      data: DVStudioProjectData(analytics: await store.report(days: 30)),
    );
    expect(document.html, contains('<caption>Totals</caption>'));
    expect(document.html, contains('book_whatsapp'));
    expect(document.html, contains('www.google.com'));
    // One visit, one book_whatsapp: 100.0 per 100 visits.
    expect(document.text, contains('100.0'));
    expect(document.html, contains('/__studio/api/analytics/export'));
  });

  test('with nothing to read it says how to turn counting on', () {
    final DVStudioDocument document = dvStudioDocumentFor(
      DVStudioTarget(screen: screen),
      mount: '/__studio',
      data: const DVStudioProjectData(),
    );
    expect(document.html, contains('dartvel.analytics.interactions'));
  });
}
