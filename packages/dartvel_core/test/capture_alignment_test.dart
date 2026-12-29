// The captured page for every request: the build captured each page with the
// project's capture answers (capture/answers.json), so the page says the
// sample hotel. At request time the server reads the same endpoints as the
// request's own visitor, lines the request's answers up with the sample's,
// field by field, and serves the captured page saying the request's values:
// its name, its phone, its rules and its rooms, as many as it has. A value
// it cannot say is left out on its own; a list it cannot lay out sends the
// page back to how it was (null). Either way a sample value is never shown
// to another hotel.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

const String _laidOut = '<div class="dvl"><style class="dvl-style">'
    '@media screen and (scripting:enabled){html:not([data-dv-app]):not([data-dv-plain]){'
    '.dvl{height:600px}'
    '#dvr0{left:20px;top:20px;width:300px;height:30px}'
    '#dvr1{left:20px;top:60px;width:300px;height:20px}'
    '#dvr2{left:20px;top:90px;width:300px;height:20px}'
    '#dva0{left:20px;top:140px;width:300px;height:80px}'
    '#dvr3{left:30px;top:150px;width:200px;height:20px}'
    '#dvr4{left:30px;top:190px;width:200px;height:20px}'
    '#dva1{left:20px;top:240px;width:300px;height:80px}'
    '#dvr5{left:30px;top:250px;width:200px;height:20px}'
    '#dvr6{left:30px;top:290px;width:200px;height:20px}'
    '#dvp0{left:20px;top:140px;width:300px;height:80px}'
    '#dvp1{left:20px;top:240px;width:300px;height:80px}'
    '#dvp2{left:30px;top:170px;width:200px;height:20px}'
    '#dvp3{left:30px;top:270px;width:200px;height:20px}'
    '#dva2{left:20px;top:360px;width:300px;height:20px}'
    '#dvr7{left:20px;top:360px;width:300px;height:20px}'
    '#dvp0,#dvp1{background-color:#eeeeee}'
    '#dvp2::before{content:"Quiet room"}'
    '#dvp3::before{content:"Two beds"}'
    '}}</style>'
    '<div class="dvp" aria-hidden="true"><i id="dvp0"></i><i id="dvp1"></i><i id="dvp2"></i><i id="dvp3"></i></div>'
    '<h1><span id="dvr0">Akwa Garden Hotel</span></h1>\n'
    '<p><span id="dvr1">• No smoking.</span></p>\n'
    '<p><span id="dvr2">• Visitors leave by 10 pm.</span></p>\n'
    '<a id="dva0" href="/room/type-standard" title="Standard Room, ₦35,000 a night" aria-label="Standard Room, ₦35,000 a night"><span id="dvr3">Standard Room</span> <span id="dvr4">₦35,000 a night</span></a>\n'
    '<a id="dva1" href="/room/type-twin" title="Twin Room, ₦45,000 a night" aria-label="Twin Room, ₦45,000 a night"><span id="dvr5">Twin Room</span> <span id="dvr6">₦45,000 a night</span></a>\n'
    '<p><a id="dva2" href="tel:2348000000100"><span id="dvr7">Call 0800 000 0100</span></a></p>\n'
    '</div>';

Map<String, Object?> _answers({
  String name = 'Akwa Garden Hotel',
  String? phone = '0800 000 0100',
  String policies = 'No smoking.\nVisitors leave by 10 pm.',
  List<Map<String, Object?>>? types,
}) =>
    <String, Object?>{
      'GET /api/core/site': <String, Object?>{
        'hotel': <String, Object?>{'name': name, if (phone != null) 'phone': phone, 'policies': policies},
      },
      'GET /api/rooms/types?all': types ??
          <Map<String, Object?>>[
            <String, Object?>{'id': 'type-standard', 'name': 'Standard Room', 'rate': 3500000, 'summary': 'Quiet room'},
            <String, Object?>{'id': 'type-twin', 'name': 'Twin Room', 'rate': 4500000, 'summary': 'Two beds'},
          ],
    };

final Map<String, Object?> _sample = _answers();
final String _captured = dvMarkCaptureData(_laidOut, dvCaptureSampleValues(_sample.values));

final Map<String, Object?> _ibom = _answers(
  name: 'Ibom Rest',
  phone: '0803 555 0199',
  policies: 'Quiet hours after 11 pm.\nPets are welcome.\nCheck out by noon.',
  types: <Map<String, Object?>>[
    <String, Object?>{'id': 'type-garden', 'name': 'Garden Room', 'rate': 2000000, 'summary': 'Garden view'},
  ],
);

void main() {
  test('the capture marks what the sample said', () {
    expect(_captured, contains('data-dv-data='));
  });

  group('another hotel', () {
    final String? page = dvAlignCaptureData(_captured, _sample, _ibom);

    test('is served from the capture, saying its own values', () {
      expect(page, isNotNull);
      expect(page, contains('>Ibom Rest</span>'));
      expect(page, contains('Call 0803 555 0199'));
      expect(page, contains('href="tel:2348035550199"'));
      for (final String sample in <String>['Akwa', 'No smoking', 'Visitors', 'Standard Room', 'Twin Room', '35,000', '45,000', 'Quiet room', 'Two beds', '0800', 'type-standard', 'type-twin']) {
        expect(page, isNot(contains(sample)), reason: sample);
      }
      expect(page, isNot(contains('data-dv-data')));
    });

    test('with as many rules as it has, a row step apart', () {
      expect(page, contains('• Quiet hours after 11 pm.'));
      expect(page, contains('• Pets are welcome.'));
      expect(page, contains('• Check out by noon.'));
      expect(page, contains('#dvr2_2{left:20px;top:120px;width:300px;height:20px'));
    });

    test('and as many rooms: its one card, with its own words, address and painted summary', () {
      expect(page, contains('href="/room/type-garden"'));
      expect(page, contains('>Garden Room</span>'));
      expect(page, contains('₦20,000 a night'));
      expect(page, contains('aria-label="Garden Room, ₦20,000 a night"'));
      expect(page, contains('#dvp2::before{content:"Garden view"}'));
      expect(page, isNot(contains('id="dva1"')));
      expect(page, isNot(contains('<i id="dvp1">')));
      expect(page, isNot(contains('<i id="dvp3">')));
    });

    test('and what follows moves by the rows added and left out', () {
      // One rule more (30px), one room fewer (100px).
      expect(page, contains('#dvr7{top:290px}'));
    });
  });

  test('the sample hotel itself is its capture, unmarked', () {
    final String page = dvAlignCaptureData(_captured, _sample, _sample)!;
    expect(page, contains('>Akwa Garden Hotel</span>'));
    expect(page, contains('₦45,000 a night'));
    expect(page, isNot(contains('data-dv-data')));
    expect(page, isNot(contains('_2{')));
  });

  // hotel-dv, 3.50.15: a sentence the app works out from the whole list
  // ("Every room has air conditioning", the lowest price) said one sample
  // value from every room; a hotel with one room cannot say it the same way,
  // and the whole page fell back to the document.
  test("a value the request's answers do not have is left out, and only it: the rest says the request's", () {
    final String? page = dvAlignCaptureData(_captured, _sample, _answers(name: 'Ibom Rest', phone: null));
    expect(page, isNotNull);
    expect(page, contains('Ibom Rest'));
    // Still marked, so the one render path leaves it out with its run.
    final String served = dvKeepConfirmedData(page!, '');
    expect(served, isNot(contains('0800')));
    expect(served, isNot(contains('2348000000100')));
    expect(served, isNot(contains('Akwa')));
    expect(served, contains('Ibom Rest'));
  });

  // hotel-dv, 3.50.15: the home page's "From ₦35,000 a night. Every room
  // has air conditioning" is worked out from every room. A hotel with other
  // rooms gets the rest of the page in its own values, and that sentence left
  // out: never the sample's.
  test("a sentence worked out from the whole list is left out for another hotel, and no sample word is served", () {
    List<Map<String, Object?>> rooms(List<Map<String, Object?>> types, List<String> amenities) => <Map<String, Object?>>[
          for (final Map<String, Object?> type in types) <String, Object?>{...type, 'amenities': amenities},
        ];
    final Map<String, Object?> sample = _answers(types: rooms(<Map<String, Object?>>[
      <String, Object?>{'id': 'type-standard', 'name': 'Standard Room', 'rate': 3500000, 'summary': 'Quiet room'},
      <String, Object?>{'id': 'type-twin', 'name': 'Twin Room', 'rate': 4500000, 'summary': 'Two beds'},
    ], <String>['Air conditioning', 'Hot water']));
    final Map<String, Object?> ibom = _answers(
      name: 'Ibom Rest',
      phone: '0803 555 0199',
      policies: 'Quiet hours after 11 pm.\nPets are welcome.\nCheck out by noon.',
      types: rooms(<Map<String, Object?>>[
        <String, Object?>{'id': 'type-garden', 'name': 'Garden Room', 'rate': 2000000, 'summary': 'Garden view'},
      ], <String>['Ceiling fan']),
    );
    final String laidOut = _laidOut
        .replaceFirst('#dva2{', '#dvr8{left:20px;top:330px;width:300px;height:20px}#dva2{')
        .replaceFirst('<p><a id="dva2"', '<p><span id="dvr8">From ₦35,000 a night. Every room has Air conditioning and Hot water.</span></p>\n<p><a id="dva2"');
    final String captured = dvMarkCaptureData(laidOut, dvCaptureSampleValues(sample.values));
    expect(captured, contains('id="dvr8" data-dv-data='));
    final String? page = dvAlignCaptureData(captured, sample, ibom);
    expect(page, isNotNull);
    final String served = dvKeepConfirmedData(page!, '');
    expect(served, isNot(contains('From ₦')));
    expect(served, isNot(contains('Every room has')));
    for (final String word in <String>['Akwa', 'No smoking', 'Visitors', 'Standard Room', 'Twin Room', '35,000', '45,000', 'Quiet room', 'Two beds', '0800', 'Air conditioning', 'Hot water']) {
      expect(served, isNot(contains(word)), reason: word);
    }
    expect(served, contains('Ibom Rest'));
    expect(served, contains('Garden Room'));
    expect(served, contains('Pets are welcome.'));
    expect(served, contains('Call 0803 555 0199'));
  });

  // hotel-dv, 3.50.15: each room card's photo is the request's room's,
  // or none; never the sample hotel's.
  test("a room's picture is the request's room's picture, or none", () {
    List<Map<String, Object?>> withPhotos(List<Map<String, Object?>> types, List<List<String>> photos) => <Map<String, Object?>>[
          for (int index = 0; index < types.length; index++) <String, Object?>{...types[index], 'photoIds': photos[index]},
        ];
    final Map<String, Object?> sample = _answers(types: withPhotos(<Map<String, Object?>>[
      <String, Object?>{'id': 'type-standard', 'name': 'Standard Room', 'rate': 3500000, 'summary': 'Quiet room'},
      <String, Object?>{'id': 'type-twin', 'name': 'Twin Room', 'rate': 4500000, 'summary': 'Two beds'},
    ], <List<String>>[<String>['samplephoto01'], <String>['samplephoto02']]));
    final String laidOut = _laidOut
        .replaceFirst('<i id="dvp3"></i>', '<i id="dvp3"></i><img id="dvp4" src="/api/rooms/photo?id=samplephoto01" alt=""><img id="dvp5" src="/api/rooms/photo?id=samplephoto02" alt="">')
        .replaceFirst('#dva2{', '#dvp4{left:250px;top:150px;width:60px;height:60px}#dvp5{left:250px;top:250px;width:60px;height:60px}#dva2{');
    final String captured = dvMarkCaptureData(laidOut, dvCaptureSampleValues(sample.values), ids: dvCaptureSampleIds(sample.values));
    final Map<String, Object?> pictured = _answers(name: 'Ibom Rest', phone: '0803 555 0199', types: withPhotos(<Map<String, Object?>>[
      <String, Object?>{'id': 'type-garden', 'name': 'Garden Room', 'rate': 2000000, 'summary': 'Garden view'},
    ], <List<String>>[<String>['ibomphoto001']]));
    final String withPicture = dvKeepConfirmedData(dvAlignCaptureData(captured, sample, pictured)!, '');
    expect(withPicture, contains('src="/api/rooms/photo?id=ibomphoto001"'));
    expect(withPicture, isNot(contains('samplephoto')));
    final Map<String, Object?> bare = _answers(name: 'Ibom Rest', phone: '0803 555 0199', types: withPhotos(<Map<String, Object?>>[
      <String, Object?>{'id': 'type-garden', 'name': 'Garden Room', 'rate': 2000000, 'summary': 'Garden view'},
      <String, Object?>{'id': 'type-river', 'name': 'River Suite', 'rate': 6000000, 'summary': 'River view'},
      <String, Object?>{'id': 'type-loft', 'name': 'Loft', 'rate': 7000000, 'summary': 'Roof view'},
    ], <List<String>>[<String>[], <String>['ibomriver001'], <String>['ibomloft0001']]));
    final String noPicture = dvKeepConfirmedData(dvAlignCaptureData(captured, sample, bare)!, '');
    expect(noPicture, isNot(contains('samplephoto')));
    expect(noPicture, contains('src="/api/rooms/photo?id=ibomriver001"'));
    expect(noPicture, contains('src="/api/rooms/photo?id=ibomloft0001"'));
  });

  // An empty field ("address": "") would leave its line saying ", Eket": a
  // value the request leaves empty is left out like one it does not have.
  test("a value the request leaves empty is left out, not said as nothing", () {
    final Map<String, Object?> sample = _answers();
    (sample['GET /api/core/site']! as Map<String, Object?>)['hotel'] = <String, Object?>{
      ...((sample['GET /api/core/site']! as Map<String, Object?>)['hotel']! as Map<String, Object?>), 'address': '14 Garden Close', 'city': 'Uyo'};
    final String laidOut = _laidOut
        .replaceFirst('#dva2{', '#dvr8{left:20px;top:330px;width:300px;height:20px}#dva2{')
        .replaceFirst('<p><a id="dva2"', '<p><span id="dvr8">14 Garden Close, Uyo</span></p>\n<p><a id="dva2"');
    final String captured = dvMarkCaptureData(laidOut, dvCaptureSampleValues(sample.values));
    final Map<String, Object?> ibom = _answers(name: 'Ibom Rest', phone: '0803 555 0199');
    (ibom['GET /api/core/site']! as Map<String, Object?>)['hotel'] = <String, Object?>{
      ...((ibom['GET /api/core/site']! as Map<String, Object?>)['hotel']! as Map<String, Object?>), 'address': '', 'city': 'Eket'};
    final String served = dvKeepConfirmedData(dvAlignCaptureData(captured, sample, ibom)!, '');
    expect(served, isNot(contains(', Eket')));
    expect(served, isNot(contains('Garden Close')));
    expect(served, contains('Ibom Rest'));
  });

  test('a list the page shows only part of cannot be counted: no captured page', () {
    final Map<String, Object?> three = _answers(types: <Map<String, Object?>>[
      <String, Object?>{'id': 'type-standard', 'name': 'Standard Room', 'rate': 3500000, 'summary': 'Quiet room'},
      <String, Object?>{'id': 'type-twin', 'name': 'Twin Room', 'rate': 4500000, 'summary': 'Two beds'},
      <String, Object?>{'id': 'type-hidden', 'name': 'Hidden Room', 'rate': 9900000, 'summary': 'Not published'},
    ]);
    final String captured = dvMarkCaptureData(_laidOut, dvCaptureSampleValues(three.values));
    expect(dvAlignCaptureData(captured, three, _ibom), isNull);
  });

  test('a page with no marks is itself', () {
    expect(dvAlignCaptureData(_laidOut, _sample, _ibom), _laidOut);
  });

  group('served', () {
    const String shell = '<!DOCTYPE html><html><head><title>x</title><style id="dartvel-ssr-first"></style></head><body><div id="app"></div></body></html>';
    final DVRoutePage route = DVRoutePage(route: '/', title: 'Home', html: '<main>$_captured</main>');

    test("a page with no page data says the request's values", () {
      final String html = dvRenderRoutePage(shell, route.saying(_sample, _ibom));
      expect(html, contains('Ibom Rest'));
      expect(html, contains('Garden Room'));
      expect(html, isNot(contains('Akwa')));
    });

    test("a page whose data says the same words is the captured page, laid out", () {
      final String html = dvRenderPage(
        shell: shell,
        path: '/',
        route: route.saying(_sample, _ibom),
        data: const DVPageData(title: 'Ibom Rest', document: <DVDocumentBlock>[
          DVDocumentBlock.heading('Ibom Rest', level: 1),
          DVDocumentBlock.paragraph('Pets are welcome.'),
          DVDocumentBlock.link('Garden Room, ₦20,000 a night', '/room/type-garden'),
        ]),
      );
      expect(html, contains('class="dvl"'));
      expect(html, contains('Garden Room'));
      expect(html, isNot(contains('Twin Room')));
    });

    test("a value it cannot line up is left out of the served page; the rest is the request's", () {
      final String html = dvRenderRoutePage(shell, route.saying(_sample, _answers(name: 'Ibom Rest', phone: null)));
      expect(html, contains('Ibom Rest'));
      expect(html, isNot(contains('0800')));
      expect(html, isNot(contains('Akwa')));
    });

    test("a list it cannot lay out keeps today's page: sample values are stripped, never served", () {
      final Map<String, Object?> three = _answers(types: <Map<String, Object?>>[
        <String, Object?>{'id': 'type-standard', 'name': 'Standard Room', 'rate': 3500000, 'summary': 'Quiet room'},
        <String, Object?>{'id': 'type-twin', 'name': 'Twin Room', 'rate': 4500000, 'summary': 'Two beds'},
        <String, Object?>{'id': 'type-hidden', 'name': 'Hidden Room', 'rate': 9900000, 'summary': 'Not published'},
      ]);
      final DVRoutePage partial = DVRoutePage(route: '/', title: 'Home', html: '<main>${dvMarkCaptureData(_laidOut, dvCaptureSampleValues(three.values))}</main>');
      final DVRoutePage kept = partial.saying(three, _ibom);
      expect(kept.html, partial.html);
      final String html = dvRenderRoutePage(shell, kept);
      expect(html, isNot(contains('0800')));
      expect(html, isNot(contains('Akwa')));
    });
  });
}
