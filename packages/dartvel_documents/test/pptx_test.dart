import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dartvel_documents/dartvel_documents.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/pptx_builder.dart';

/// The pixels of each image read, so a test looking at thousands of them reads once.
final Expando<ByteData> _pixels = Expando<ByteData>('pixels');

/// The colour at the pixel [x],[y] of [image] as 0xRRGGBB.
Future<int> colourAt(ui.Image image, int x, int y) async {
  final ByteData rgba = _pixels[image] ??= (await image.toByteData())!;
  final int at = (y * image.width + x) * 4;
  return (rgba.getUint8(at) << 16) | (rgba.getUint8(at + 1) << 8) | rgba.getUint8(at + 2);
}

/// How many pixels in the box differ from [background].
Future<int> inked(ui.Image image, {required int left, required int top, required int right, required int bottom, int background = 0xFFFFFF}) async {
  int count = 0;
  for (int y = top; y < bottom; y++) {
    for (int x = left; x < right; x++) {
      if (await colourAt(image, x, y) != background) count++;
    }
  }
  return count;
}

/// A 40x20 picture, left half red and right half blue, as PNG bytes.
Future<Uint8List> twoColourPng() async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(recorder);
  canvas.drawRect(const ui.Rect.fromLTWH(0, 0, 20, 20), ui.Paint()..color = const ui.Color(0xFFFF0000));
  canvas.drawRect(const ui.Rect.fromLTWH(20, 0, 20, 20), ui.Paint()..color = const ui.Color(0xFF0000FF));
  final ui.Image image = await recorder.endRecording().toImage(40, 20);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  return png!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // A slide is 9144000 x 5143500 EMU (16:9). Rendered 960 wide, 1 px is 9525 EMU.
  const int px = 9525;

  group('reading a .pptx without LibreOffice', () {
    test('the slides come in the order of the slide list, not the file names', () async {
      final Uint8List bytes = buildPptx(
        <FakeSlide>[
          FakeSlide(shapes: titlePlaceholder('Second by name, first in the deck')),
          FakeSlide(shapes: titlePlaceholder('Third')),
          FakeSlide(shapes: titlePlaceholder('First by name, last in the deck')),
        ],
        slideOrder: <int>[1, 3, 2],
      );
      final DVDocument deck = await DVDocuments.openBytes('order.pptx', bytes);
      expect(deck.pageCount, 3);
      expect(await deck.text(0), contains('Second by name'));
      expect(await deck.text(1), contains('First by name'));
      expect(await deck.text(2), contains('Third'));
    });

    test('speaker notes come with each slide, and the slide number in the notes page is not part of them', () async {
      final Uint8List bytes = buildPptx(<FakeSlide>[
        FakeSlide(shapes: titlePlaceholder('Welcome'), notes: 'Greet the visitors.\nAsk for the offering.'),
        FakeSlide(shapes: titlePlaceholder('No notes here')),
      ]);
      final DVDocument deck = await DVDocuments.openBytes('notes.pptx', bytes);
      expect(await deck.notes(0), 'Greet the visitors.\nAsk for the offering.');
      expect(await deck.notes(1), '');
    });

    test('the text of a slide is its title and its body, a line to a paragraph', () async {
      final Uint8List bytes = buildPptx(<FakeSlide>[
        FakeSlide(shapes: titlePlaceholder('Grace') + bodyPlaceholder(<String>['Amazing & sweet', 'How <great>'])),
      ]);
      final DVDocument deck = await DVDocuments.openBytes('text.pptx', bytes);
      expect(await deck.text(0), 'Grace\nAmazing & sweet\nHow <great>');
    });

    test('a hidden slide is left out, as in a slide show', () async {
      final Uint8List bytes = buildPptx(<FakeSlide>[
        FakeSlide(shapes: titlePlaceholder('One')),
        FakeSlide(shapes: titlePlaceholder('Skipped'), hidden: true),
        FakeSlide(shapes: titlePlaceholder('Three')),
      ]);
      final DVDocument deck = await DVDocuments.openBytes('hidden.pptx', bytes);
      expect(deck.pageCount, 2);
      expect(await deck.text(1), 'Three');
    });

    test('the page size is the slide size in points', () async {
      final DVDocument deck = await DVDocuments.openBytes('size.pptx', buildPptx(<FakeSlide>[const FakeSlide()]));
      final ui.Size size = await deck.pageSize(0);
      expect(size.width, closeTo(720, 0.01), reason: '9144000 EMU is 10 inches');
      expect(size.height, closeTo(405, 0.01));
    });

    test('a page that is not there is a range error', () async {
      final DVDocument deck = await DVDocuments.openBytes('range.pptx', buildPptx(<FakeSlide>[const FakeSlide()]));
      expect(() => deck.notes(1), throwsRangeError);
    });
  });

  group('drawing a slide natively', () {
    testWidgets('the slide background is the colour it names, and the master supplies it when the slide names none', (WidgetTester tester) async {
      await tester.runAsync(() async {
        final DVDocument deck = await DVDocuments.openBytes(
          'bg.pptx',
          buildPptx(<FakeSlide>[
            FakeSlide(background: '<p:bgPr><a:solidFill>${solid('112233')}</a:solidFill></p:bgPr>'),
            const FakeSlide(),
          ]),
        );
        final ui.Image own = await deck.renderPage(0, width: 960);
        expect(own.width, 960);
        expect(own.height, 540);
        expect(await colourAt(own, 5, 5), 0x112233);
        final ui.Image inherited = await deck.renderPage(1, width: 960);
        expect(await colourAt(inherited, 5, 5), 0xFFFFFF, reason: 'the master is white');
      });
    });

    testWidgets('a filled rectangle is where its position and size put it', (WidgetTester tester) async {
      await tester.runAsync(() async {
        final DVDocument deck = await DVDocuments.openBytes(
          'rect.pptx',
          buildPptx(<FakeSlide>[FakeSlide(shapes: rectangle(100 * px, 50 * px, 200 * px, 100 * px, solid('FF0000')))]),
        );
        final ui.Image slide = await deck.renderPage(0, width: 960);
        expect(await colourAt(slide, 200, 100), 0xFF0000, reason: 'inside');
        expect(await colourAt(slide, 99, 100), 0xFFFFFF, reason: 'left of it');
        expect(await colourAt(slide, 301, 100), 0xFFFFFF, reason: 'right of it');
        expect(await colourAt(slide, 200, 49), 0xFFFFFF, reason: 'above it');
        expect(await colourAt(slide, 200, 151), 0xFFFFFF, reason: 'below it');
      });
    });

    testWidgets('a theme colour is looked up in the theme, with its lightness changed', (WidgetTester tester) async {
      await tester.runAsync(() async {
        final DVDocument deck = await DVDocuments.openBytes(
          'theme.pptx',
          buildPptx(<FakeSlide>[
            FakeSlide(
              shapes: rectangle(0, 0, 100 * px, 100 * px, scheme('accent1')) +
                  rectangle(200 * px, 0, 100 * px, 100 * px, scheme('accent1', modifiers: '<a:lumMod val="50000"/>'), id: 11),
            ),
          ]),
        );
        final ui.Image slide = await deck.renderPage(0, width: 960);
        expect(await colourAt(slide, 50, 50), 0x2E7D32, reason: 'accent1 of the theme');
        final int darker = await colourAt(slide, 250, 50);
        expect((darker >> 8) & 0xFF, lessThan(0x7D), reason: 'half the lightness is darker green');
        expect((darker >> 8) & 0xFF, greaterThan(0x30));
      });
    });

    testWidgets('an ellipse leaves the corners of its box alone', (WidgetTester tester) async {
      await tester.runAsync(() async {
        final DVDocument deck = await DVDocuments.openBytes(
          'ellipse.pptx',
          buildPptx(<FakeSlide>[FakeSlide(shapes: rectangle(0, 0, 200 * px, 200 * px, solid('0000FF'), geometry: 'ellipse'))]),
        );
        final ui.Image slide = await deck.renderPage(0, width: 960);
        expect(await colourAt(slide, 100, 100), 0x0000FF);
        expect(await colourAt(slide, 3, 3), 0xFFFFFF, reason: 'the corner of the box');
      });
    });

    testWidgets('a title with no position of its own is drawn where the layout puts it, and nowhere else', (WidgetTester tester) async {
      await tester.runAsync(() async {
        final DVDocument deck = await DVDocuments.openBytes(
          'title.pptx',
          buildPptx(<FakeSlide>[FakeSlide(shapes: titlePlaceholder('Hallelujah'))]),
        );
        final ui.Image slide = await deck.renderPage(0, width: 960);
        // The layout puts the title at y 342900..1028700 EMU: rows 36..108 of 540.
        expect(await inked(slide, left: 96, top: 36, right: 864, bottom: 108), greaterThan(200), reason: 'the words are drawn in the title box');
        expect(await inked(slide, left: 0, top: 120, right: 960, bottom: 540), 0, reason: 'nothing below it');
        expect(await inked(slide, left: 0, top: 0, right: 960, bottom: 30), 0, reason: 'and not at the master\'s higher position');
      });
    });

    testWidgets('a long body shrinks to stay inside its box', (WidgetTester tester) async {
      await tester.runAsync(() async {
        final List<String> lines = <String>[for (int i = 0; i < 40; i++) 'Line number $i of a very long list of announcements'];
        final DVDocument deck = await DVDocuments.openBytes(
          'long.pptx',
          buildPptx(<FakeSlide>[FakeSlide(shapes: bodyPlaceholder(lines))]),
        );
        final ui.Image slide = await deck.renderPage(0, width: 960);
        // The master's body box is y 1200150..4594622 EMU: rows 126..482 of 540.
        expect(await inked(slide, left: 0, top: 0, right: 960, bottom: 120), 0, reason: 'nothing above the box');
        expect(await inked(slide, left: 0, top: 486, right: 960, bottom: 540), 0, reason: 'nothing spills below the box');
        expect(await inked(slide, left: 0, top: 126, right: 960, bottom: 482), greaterThan(500));
      });
    });

    testWidgets('a picture is drawn in its box, cropped as the slide says', (WidgetTester tester) async {
      await tester.runAsync(() async {
        final Uint8List png = await twoColourPng();
        final DVDocument deck = await DVDocuments.openBytes(
          'picture.pptx',
          buildPptx(<FakeSlide>[
            FakeSlide(
              media: <String, Uint8List>{'rIdPic': png},
              shapes: '<p:pic><p:nvPicPr><p:cNvPr id="20" name="Picture"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr>'
                  '<p:blipFill><a:blip r:embed="rIdPic"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
                  '<p:spPr><a:xfrm><a:off x="${100 * px}" y="${100 * px}"/><a:ext cx="${200 * px}" cy="${100 * px}"/></a:xfrm><a:prstGeom prst="rect"/></p:spPr></p:pic>'
                  '<p:pic><p:nvPicPr><p:cNvPr id="21" name="Cropped"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr>'
                  '<p:blipFill><a:blip r:embed="rIdPic"/><a:srcRect r="50000"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
                  '<p:spPr><a:xfrm><a:off x="${400 * px}" y="${100 * px}"/><a:ext cx="${200 * px}" cy="${100 * px}"/></a:xfrm><a:prstGeom prst="rect"/></p:spPr></p:pic>',
            ),
          ]),
        );
        final ui.Image slide = await deck.renderPage(0, width: 960);
        expect(await colourAt(slide, 130, 150), 0xFF0000, reason: 'left half red');
        expect(await colourAt(slide, 270, 150), 0x0000FF, reason: 'right half blue');
        expect(await colourAt(slide, 430, 150), 0xFF0000, reason: 'cropped: only the red half, stretched over the box');
        expect(await colourAt(slide, 570, 150), 0xFF0000, reason: 'cropped: still red at the far end');
      });
    });

    testWidgets('a group moves its children with it', (WidgetTester tester) async {
      await tester.runAsync(() async {
        final DVDocument deck = await DVDocuments.openBytes(
          'group.pptx',
          buildPptx(<FakeSlide>[
            FakeSlide(
              // The group's children are laid out in a 0..100 box and drawn in
              // a 300..500 box: doubled and moved.
              shapes: '<p:grpSp><p:nvGrpSpPr><p:cNvPr id="30" name="Group"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
                  '<p:grpSpPr><a:xfrm><a:off x="${300 * px}" y="${100 * px}"/><a:ext cx="${200 * px}" cy="${200 * px}"/>'
                  '<a:chOff x="0" y="0"/><a:chExt cx="${100 * px}" cy="${100 * px}"/></a:xfrm></p:grpSpPr>'
                  '${rectangle(0, 0, 50 * px, 50 * px, solid('00FF00'), id: 31)}</p:grpSp>',
            ),
          ]),
        );
        final ui.Image slide = await deck.renderPage(0, width: 960);
        expect(await colourAt(slide, 350, 150), 0x00FF00, reason: 'the child is doubled: 300..400 by 100..200');
        expect(await colourAt(slide, 450, 150), 0xFFFFFF);
      });
    });

    testWidgets('a layout\'s own decoration is drawn under the slide', (WidgetTester tester) async {
      await tester.runAsync(() async {
        final DVDocument deck = await DVDocuments.openBytes(
          'layout.pptx',
          buildPptx(
            <FakeSlide>[const FakeSlide()],
            layoutShapes: rectangle(0, 480 * px, 960 * px, 60 * px, solid('FFAA00'), id: 40),
          ),
        );
        final ui.Image slide = await deck.renderPage(0, width: 960);
        expect(await colourAt(slide, 480, 520), 0xFFAA00);
      });
    });

    testWidgets('a slide with something it cannot draw says what, and is still drawn', (WidgetTester tester) async {
      await tester.runAsync(() async {
        final DVDocument deck = await DVDocuments.openBytes(
          'chart.pptx',
          buildPptx(<FakeSlide>[
            FakeSlide(
              shapes: rectangle(0, 0, 100 * px, 100 * px, solid('FF0000')) +
                  '<p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id="50" name="Chart 1"/><p:cNvGraphicFramePr/><p:nvPr/></p:nvGraphicFramePr>'
                      '<p:xfrm><a:off x="0" y="0"/><a:ext cx="100" cy="100"/></p:xfrm>'
                      '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart"/></a:graphic></p:graphicFrame>',
            ),
            const FakeSlide(),
          ]),
        );
        expect(await deck.warnings(0), isNotEmpty);
        expect((await deck.warnings(0)).join(' '), contains('chart'));
        expect(await deck.warnings(1), isEmpty);
        final ui.Image slide = await deck.renderPage(0, width: 480);
        expect(await colourAt(slide, 20, 20), 0xFF0000, reason: 'what can be drawn still is');
      });
    });
  });

  group('opening files', () {
    test('a file that is not a zip says so', () async {
      await expectLater(
        DVDocuments.openBytes('plain.pptx', Uint8List.fromList('not a zip at all'.codeUnits)),
        throwsA(isA<DVDocumentUnavailable>().having((DVDocumentUnavailable e) => e.reason, 'reason', contains('not a PowerPoint'))),
      );
    });

    test('a zip with no presentation in it says so', () async {
      await expectLater(
        DVDocuments.openBytes('other.pptx', buildPptx(<FakeSlide>[const FakeSlide()]).sublist(0, 30)),
        throwsA(isA<DVDocumentUnavailable>()),
      );
    });

    test('opened from a path, a .pptx reads natively when the renderer is set to native', () async {
      final Directory dir = Directory.systemTemp.createTempSync('dv_pptx_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File file = File('${dir.path}/sunday.pptx')
        ..writeAsBytesSync(buildPptx(<FakeSlide>[FakeSlide(shapes: titlePlaceholder('Sunday'), notes: 'Pray first')]));
      final DVDocument deck = await DVDocuments.open(file.path, renderer: DVPresentationRenderer.native);
      addTearDown(deck.close);
      expect(deck.path, file.path);
      expect(await deck.notes(0), 'Pray first');
    });

    test('with LibreOffice, a deck it can convert keeps the speaker notes the native reader found', () async {
      final Directory dir = Directory.systemTemp.createTempSync('dv_pptx_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File file = File('${dir.path}/sunday.pptx')
        ..writeAsBytesSync(buildPptx(<FakeSlide>[
          FakeSlide(shapes: titlePlaceholder('One'), notes: 'First note'),
          FakeSlide(shapes: titlePlaceholder('Two'), notes: 'Second note'),
        ]));
      final DVDocument deck = await DVDocuments.open(file.path, renderer: DVPresentationRenderer.libreOffice);
      addTearDown(deck.close);
      expect(deck.pageCount, 2);
      expect(await deck.notes(1), 'Second note');
    }, skip: DVDocuments.dvFindLibreOffice() == null ? 'LibreOffice is not installed here' : false, timeout: const Timeout(Duration(minutes: 4)));

    test('automatic: a deck that is all drawable is read natively, one with a chart goes to LibreOffice when it is installed', () async {
      final Directory dir = Directory.systemTemp.createTempSync('dv_pptx_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File plain = File('${dir.path}/plain.pptx')..writeAsBytesSync(buildPptx(<FakeSlide>[FakeSlide(shapes: titlePlaceholder('Plain'))]));
      final DVDocument native = await DVDocuments.open(plain.path);
      addTearDown(native.close);
      expect(native.renderedBy, DVPresentationRenderer.native);
      final File charted = File('${dir.path}/charted.pptx')
        ..writeAsBytesSync(buildPptx(<FakeSlide>[
          FakeSlide(
            shapes: titlePlaceholder('Charted') +
                '<p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id="50" name="Chart 1"/><p:cNvGraphicFramePr/><p:nvPr/></p:nvGraphicFramePr>'
                    '<p:xfrm><a:off x="0" y="0"/><a:ext cx="100" cy="100"/></p:xfrm>'
                    '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart"/></a:graphic></p:graphicFrame>',
          ),
        ]));
      final DVDocument fallback = await DVDocuments.open(charted.path);
      addTearDown(fallback.close);
      expect(fallback.renderedBy, DVDocuments.dvFindLibreOffice() == null ? DVPresentationRenderer.native : DVPresentationRenderer.libreOffice);
      expect(await fallback.text(0), 'Charted', reason: 'the words come from the file whichever program drew it');
    }, timeout: const Timeout(Duration(minutes: 4)));
  });

  group('a folder of pictures', () {
    testWidgets('is a deck in natural file order, one picture to a page', (WidgetTester tester) async {
      await tester.runAsync(() async {
        final Directory dir = Directory.systemTemp.createTempSync('dv_pics_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final Uint8List png = await twoColourPng();
        for (final String name in <String>['slide10.png', 'slide2.png', 'slide1.png']) {
          File('${dir.path}/$name').writeAsBytesSync(png);
        }
        File('${dir.path}/notes.txt').writeAsStringSync('not a picture');
        final DVDocument deck = await DVDocuments.open(dir.path);
        addTearDown(deck.close);
        expect(deck.pageCount, 3, reason: 'the text file is not a slide');
        expect(await deck.text(0), 'slide1', reason: 'natural order: 1, 2, 10');
        expect(await deck.text(2), 'slide10');
        final ui.Size size = await deck.pageSize(0);
        expect(size.width / size.height, closeTo(2, 0.01));
        final ui.Image page = await deck.renderPage(0, width: 400);
        expect(page.width, 400);
        expect(page.height, 200);
        expect(await colourAt(page, 50, 100), 0xFF0000);
        expect(await colourAt(page, 350, 100), 0x0000FF);
      });
    });

    test('an empty folder says there are no pictures in it', () async {
      final Directory dir = Directory.systemTemp.createTempSync('dv_pics_');
      addTearDown(() => dir.deleteSync(recursive: true));
      await expectLater(
        DVDocuments.open(dir.path),
        throwsA(isA<DVDocumentUnavailable>().having((DVDocumentUnavailable e) => e.reason, 'reason', contains('no pictures'))),
      );
    });
  });
}
