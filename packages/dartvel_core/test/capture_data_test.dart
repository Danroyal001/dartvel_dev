// What a page captured from the project's representative answers
// (capture/answers.json) says from those answers is marked as data, and is
// served only where the request's own page data says it.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

const String _captured = '<div class="dvl"><style class="dvl-style">'
    '#dvp7::before{content:"Deluxe room"}#dvp8::before{content:"Book your stay"}</style>'
    '<div class="dvp" aria-hidden="true"><div id="dvp7"></div><div id="dvp8"></div></div>'
    '<h1><span id="dvr1">Sample Hotel</span></h1>'
    '<p><span id="dvr2">Book your stay</span></p>'
    '<h2><span id="dvr3">House rules</span></h2>'
    '<p><span id="dvr4">• No smoking</span></p>'
    '<p><span id="dvr5">₦45,000 a night</span></p>'
    '<a id="dva1" href="tel:+2348000000000"><span id="dvr6">Call us</span></a>'
    '</div>';

const List<String> _values = <String>['Sample Hotel', 'No smoking', 'Deluxe room', '45000', '+2348000000000', 'a', 'No'];

void main() {
  group('dvMarkCaptureData', () {
    final String marked = dvMarkCaptureData(_captured, _values);

    // The mark names the sample values the run says (as a JSON list): the
    // request confirms the values, the words around them are the app's own.
    test('marks the run each answer value is drawn in, with the values it says', () {
      expect(marked, contains('<span id="dvr1" $dvCaptureDataAttribute="[&quot;Sample Hotel&quot;]">'));
      expect(marked, contains('<span id="dvr4" $dvCaptureDataAttribute="[&quot;No smoking&quot;]">'));
    });

    test('finds a number drawn with separators', () {
      expect(marked, contains('<span id="dvr5" $dvCaptureDataAttribute="[&quot;45000&quot;]">'));
    });

    test('marks painted words the decor layer draws from an answer', () {
      expect(marked, contains('<div id="dvp7" $dvCaptureDataAttribute="[&quot;Deluxe room&quot;]">'));
      expect(marked, isNot(contains('<div id="dvp8" $dvCaptureDataAttribute')));
    });

    test('leaves the page\'s own words alone, and ignores values too short to mean anything', () {
      expect(marked, contains('<span id="dvr2">Book your stay</span>'));
      expect(marked, contains('<span id="dvr3">House rules</span>'));
      expect(marked, contains('<span id="dvr6">Call us</span>'));
    });

    test('is the page itself with no values', () {
      expect(dvMarkCaptureData(_captured, const <String>[]), _captured);
    });
  });

  group('dvKeepConfirmedData', () {
    final String marked = dvMarkCaptureData(_captured, _values);

    test('keeps every data run the request says', () {
      final String kept = dvKeepConfirmedData(marked, 'Sample Hotel. No smoking. ₦45,000 a night. Deluxe room.');
      expect(kept, contains('>Sample Hotel</span>'));
      expect(kept, contains('>• No smoking</span>'));
      expect(kept, contains('>₦45,000 a night</span>'));
      expect(kept, contains('id="dvp7"'));
    });

    test('leaves out every data run the request does not say', () {
      final String kept = dvKeepConfirmedData(marked, 'Akwa Garden Hotel. Pets welcome.');
      expect(kept, isNot(contains('Sample Hotel')));
      expect(kept, isNot(contains('No smoking')));
      expect(kept, isNot(contains('45,000')));
      expect(kept, isNot(contains('id="dvp7"')));
      // The page's own words stay.
      expect(kept, contains('>Book your stay</span>'));
      expect(kept, contains('>House rules</span>'));
      expect(kept, contains('id="dvp8"'));
    });

    test('leaves no empty heading or paragraph behind', () {
      final String kept = dvKeepConfirmedData(marked, '');
      expect(kept, isNot(contains('<h1></h1>')));
      expect(kept, isNot(contains('<p></p>')));
    });

    test('a sample value is confirmed only when one thing the request says has all of it', () {
      final String kept = dvKeepConfirmedData(marked, 'Sample\nHotel');
      expect(kept, isNot(contains('Sample Hotel')));
    });

    test('a run is kept when the request says its sample values, whatever the words around them', () {
      final String call = dvMarkCaptureData('<a id="dva1" href="tel:1">Call the hotel on 0800 000 0100</a>', const <String>['0800 000 0100']);
      expect(dvKeepConfirmedData(call, 'Call 0800 000 0100'), contains('>Call the hotel on 0800 000 0100</a>'));
      expect(dvKeepConfirmedData(call, 'Call 0800 000 0200'), isNot(contains('Call the hotel')));
    });

    test('a run that says two sample values needs both', () {
      final String card = dvMarkCaptureData('<a href="/room/1">Deluxe room, ₦45,000 a night</a>', const <String>['Deluxe room', '45000']);
      expect(dvKeepConfirmedData(card, 'Deluxe room\n₦45,000 a night'), contains('Deluxe room, ₦45,000'));
      expect(dvKeepConfirmedData(card, 'Deluxe room\n₦50,000 a night'), isNot(contains('Deluxe room')));
    });

    test('with no request words leaves out all of it', () {
      expect(dvKeepConfirmedData(marked, ''), isNot(contains(dvCaptureDataAttribute)));
    });

    test('is the page itself when nothing is marked', () {
      expect(dvKeepConfirmedData(_captured, ''), _captured);
    });
  });

  // A name a label gives (aria-label, title, alt) is said too: a link named
  // after the sample hotel is as much the sample as its text.
  group('names', () {
    const String link = '<a id="dva0" href="/" title="Sample Hotel home" aria-label="Sample Hotel home"><span id="dvr17">Sample Hotel</span> <span class="dvu">home</span></a>';
    const String nav = '<nav aria-label="Sample Hotel menu"><a href="/rooms">Rooms</a></nav>';
    final String marked = dvMarkCaptureData('$link$nav', const <String>['Sample Hotel']);

    test('a link named from a sample value is left out unless the request says it', () {
      expect(dvKeepConfirmedData(marked, 'Akwa Garden'), isNot(contains('Sample Hotel')));
      expect(dvKeepConfirmedData(marked, 'Akwa Garden'), isNot(contains('id="dva0"')));
      expect(dvKeepConfirmedData(marked, 'Sample Hotel'), contains('aria-label="Sample Hotel home"'));
    });

    test('a container named from one loses only its name', () {
      final String kept = dvKeepConfirmedData(marked, 'Akwa Garden');
      expect(kept, contains('<a href="/rooms">Rooms</a>'));
      expect(kept, contains('<nav>'));
    });
  });

  group('addresses', () {
    const String call = '<a id="dva1" href="tel:08000000100"><span id="dvr2">Call us</span></a>';
    const String chat = '<a id="dva2" href="https://wa.me/2348000000100?text=Hello%20Sample%20Hotel%2C%20a%20room"><span id="dvr3">Chat on WhatsApp</span></a>';
    final String marked = dvMarkCaptureData('$call$chat<a href="/rooms">Rooms</a>', const <String>['0800 000 0100', 'Sample Hotel']);

    test("a link to a sample value's address is left out unless the request says the value", () {
      final String kept = dvKeepConfirmedData(marked, 'Ibom Rest');
      expect(kept, isNot(contains('tel:')));
      expect(kept, isNot(contains('wa.me')));
      expect(kept, contains('<a href="/rooms">Rooms</a>'));
      expect(dvKeepConfirmedData(marked, 'Sample Hotel\n0800 000 0100'), contains('wa.me'));
      expect(dvKeepConfirmedData(marked, 'Sample Hotel\n0800 000 0100'), contains('tel:08000000100'));
    });
  });

  group('rendering', () {
    final String marked = dvMarkCaptureData(_captured, _values);
    const String shell = '<!DOCTYPE html><html><head><title>x</title></head><body><div id="app"></div></body></html>';

    test('a route page served with no page data says none of the answers', () {
      final String html = dvRenderRoutePage(shell, DVRoutePage(route: '/', title: 'Home', html: marked));
      expect(html, isNot(contains('Sample Hotel')));
      expect(html, contains('Book your stay'));
    });

    test('a route page says the data its request confirms', () {
      final String html = dvRenderRoutePage(shell, DVRoutePage(route: '/', title: 'Home', html: marked, confirmed: 'Sample Hotel'));
      expect(html, contains('Sample Hotel'));
      expect(html, isNot(contains('No smoking')));
    });
  });

  // A data route (page data at request time) on an SSR-first build: the
  // captured page is served when it says every word of the request's
  // document, with the data runs the document confirms.
  group('dvRenderPage', () {
    final String marked = dvMarkCaptureData(_captured, _values);
    const String shell = '<!DOCTYPE html><html><head><title>x</title><style id="dartvel-ssr-first"></style></head><body><div id="app"></div></body></html>';
    final DVRoutePage route = DVRoutePage(route: '/', title: 'Home', html: marked);

    test('the request that says the sample gets the captured page with it', () {
      final String html = dvRenderPage(shell: shell, path: '/', route: route, data: const DVPageData(title: 'Sample Hotel', document: <DVDocumentBlock>[
        DVDocumentBlock.heading('Sample Hotel', level: 1),
        DVDocumentBlock.paragraph('No smoking'),
      ]));
      expect(html, contains('class="dvl"'));
      expect(html, contains('>Sample Hotel</span>'));
      expect(html, contains('>• No smoking</span>'));
      // Not in the request's document: never served.
      expect(html, isNot(contains('45,000')));
      expect(html, isNot(contains('id="dvp7"')));
    });

    test('words the capture only paints, or names in a label, count as said', () {
      final String html = dvRenderPage(shell: shell, path: '/', route: route, data: const DVPageData(title: 'Sample Hotel', document: <DVDocumentBlock>[
        DVDocumentBlock.heading('Sample Hotel', level: 1),
        DVDocumentBlock.paragraph('Deluxe room'),
      ]));
      expect(html, contains('class="dvl"'));
      expect(html, contains('id="dvp7"'));
    });

    test('another request gets its own document, never the sample', () {
      final String html = dvRenderPage(shell: shell, path: '/', route: route, data: const DVPageData(title: 'Akwa Garden Hotel', document: <DVDocumentBlock>[
        DVDocumentBlock.heading('Akwa Garden Hotel', level: 1),
      ]));
      expect(html, contains('Akwa Garden Hotel'));
      expect(html, isNot(contains('Sample Hotel')));
      expect(html, isNot(contains('No smoking')));
    });
  });

  // hotel-dv, 3.50.15: another hotel was sent the sample hotel's room
  // photos: a picture's address carries an id, and ids were never sample
  // words.
  group("a picture the sample's ids point to", () {
    const String page = '<div class="dvp" aria-hidden="true"><img id="dvp1" src="/api/rooms/photo?id=a7skqdvw4xicgxat" alt=""><img id="dvp2" src="/logo.png" alt=""></div><p>Rooms</p>';
    final List<String> ids = dvCaptureSampleIds(<Object?>[
      <String, Object?>{'photoIds': <String>['a7skqdvw4xicgxat'], 'look': 'system', 'name': 'Standard Room'},
    ]);

    test("the sample's ids are its id-like texts", () {
      expect(ids, contains('a7skqdvw4xicgxat'));
      expect(ids, isNot(contains('Standard Room')));
    });

    test("is marked by the ids its address carries", () {
      final String marked = dvMarkCaptureData(page, const <String>[], ids: ids);
      expect(marked, contains('<img id="dvp1" src="/api/rooms/photo?id=a7skqdvw4xicgxat" alt="" data-dv-data-src="[&quot;a7skqdvw4xicgxat&quot;]">'));
      expect(marked, contains('<img id="dvp2" src="/logo.png" alt="">'));
    });

    test("is never served from the capture as it is, whatever the page data says", () {
      final String served = dvKeepConfirmedData(dvMarkCaptureData(page, const <String>[], ids: ids), 'a7skqdvw4xicgxat Rooms');
      expect(served, isNot(contains('a7skqdvw4xicgxat')));
      expect(served, contains('/logo.png'));
      expect(served, contains('<p>Rooms</p>'));
    });
  });
}
