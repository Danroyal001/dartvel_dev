// Every gallery page lays out without an error at phone, tablet and desktop
// widths: a layout that throws at runtime leaves the build's capture empty.
import 'package:dartvel_gallery/src/gallery.dart';
import 'package:dartvel_gallery/src/views.dart';
import 'package:dartvel_gallery/src/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart' show DVNavLink;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const GalleryAlbumView _album = GalleryAlbumView(id: 'a', slug: 'trip', title: 'Trip', description: 'By the sea', published: true);
const List<GalleryPhotoView> _photos = <GalleryPhotoView>[
  GalleryPhotoView(id: 'p1', galleryAlbumId: 'a', image: '/p1.jpg', alt: 'Beach', caption: 'The beach', width: 1200, height: 800),
  GalleryPhotoView(id: 'p2', galleryAlbumId: 'a', image: '/p2.jpg', alt: 'Boat', width: 1200, height: 800),
];

Future<void> _pump(WidgetTester tester, double width, Widget Function(BuildContext context) page) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Builder(builder: page)))));
  await tester.pump();
}

void main() {
  const GalleryAlbumPage album = GalleryAlbumPage(album: _album, photos: _photos);
  for (final double width in <double>[390, 1024, 1366]) {
    testWidgets('the album list lays out at $width wide', (WidgetTester tester) async {
      await _pump(tester, width, (BuildContext context) => galleryAlbumsView(context, <GalleryAlbumCard>[
            galleryAlbumCard(_album, photoCount: 2, first: _photos.first),
            galleryAlbumCard(const GalleryAlbumView(id: 'b', slug: 'empty', title: 'Empty', published: true), photoCount: 0),
          ], title: 'Gallery'));
      expect(tester.takeException(), isNull);
      expect(find.text('Trip'), findsOneWidget);
      expect(find.text('No photos yet'), findsOneWidget);
      expect(tester.getSize(find.text('Gallery')).width, lessThanOrEqualTo(1200));
    });

    testWidgets('an album lays out at $width wide', (WidgetTester tester) async {
      await _pump(tester, width, (BuildContext context) => galleryAlbumView(context, album));
      expect(tester.takeException(), isNull);
      expect(find.text('The beach'), findsOneWidget);
      expect(find.text('2 photos'), findsOneWidget);
    });

    testWidgets('a photo lays out at $width wide', (WidgetTester tester) async {
      await _pump(tester, width, (BuildContext context) => galleryPhotoView(context, galleryPhotoIn(album, 'p1')!));
      expect(tester.takeException(), isNull);
      expect(find.text('Photo 1 of 2'), findsOneWidget);
      expect(find.text('Next photo'), findsOneWidget);
    });

    testWidgets('every page shows its heading before its data arrives, at $width wide', (WidgetTester tester) async {
      for (final (String heading, Widget Function(BuildContext) page) in <(String, Widget Function(BuildContext))>[
        ('Gallery', (BuildContext context) => galleryWaiting(context, heading: 'Gallery', error: null)),
        ('Album', (BuildContext context) => galleryWaiting(context, heading: 'Album', error: null, back: 'All albums')),
        ('Photo', (BuildContext context) => galleryWaiting(context, heading: 'Photo', error: StateError('x'), back: 'All albums')),
      ]) {
        final SemanticsHandle semantics = tester.ensureSemantics();
        await _pump(tester, width, page);
        expect(tester.takeException(), isNull);
        expect(find.bySemanticsLabel(heading), findsOneWidget);
        expect(tester.getSemantics(find.text(heading)).headingLevel, 1, reason: heading);
        semantics.dispose();
      }
    });

    testWidgets('the album list and an album start in the site header column (1040 wide), at $width wide', (WidgetTester tester) async {
      // dartvel create's site layout puts its header in a centred 1040 column
      // with 16-pixel margins; a gallery page in a wider one started left of
      // the site's name.
      final double left = width - 32 > 1040 ? (width - 1040) / 2 : 16;
      await _pump(tester, width, (BuildContext context) => galleryAlbumView(context, album));
      expect(tester.getTopLeft(find.text('Trip')).dx, closeTo(left, 0.5));
      await _pump(tester, width, (BuildContext context) => galleryAlbumsView(context, <GalleryAlbumCard>[galleryAlbumCard(_album, photoCount: 2, first: _photos.first)], title: 'Gallery'));
      expect(tester.getTopLeft(find.text('Gallery')).dx, closeTo(left, 0.5));
    });

    testWidgets('a short page starts at the top, not in the middle of the screen, at $width wide', (WidgetTester tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (BuildContext context) => galleryAlbumView(context, album)))));
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.text('All albums')).dy, lessThan(80));
    });

    testWidgets('a photo with its size is shown at its own shape, not boxed, at $width wide', (WidgetTester tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Builder(builder: (BuildContext context) => galleryPhotoView(context, galleryPhotoIn(album, 'p1')!))))));
      expect(tester.takeException(), isNull);
      final Size picture = tester.getSize(find.bySemanticsLabel('Beach').first);
      expect(picture.width / picture.height, closeTo(1200 / 800, 0.02));
      expect(picture.height, lessThanOrEqualTo(900 * 0.7 + 1));
    });

    testWidgets('a text link is as wide as its words, not the column, at $width wide', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await _pump(tester, width, (BuildContext context) => galleryPhotoView(context, galleryPhotoIn(album, 'p1')!));
      expect(tester.takeException(), isNull);
      for (final String label in <String>['Back to Trip', 'Next photo']) {
        // What a browser outlines on focus and a screen reader points at: the
        // link's semantics node, measured on screen.
        // The words as painted, whatever box the text sits in.
        final double words = (tester.renderObject(find.text(label)) as RenderParagraph).getMaxIntrinsicWidth(double.infinity);
        final double link = tester.getSize(find.ancestor(of: find.text(label), matching: find.byType(DVNavLink)).first).width;
        expect(link, lessThanOrEqualTo(words + 1), reason: label);
      }
      semantics.dispose();
    });

    testWidgets('a photo page is headed by the photo, a level-1 heading people can see, at $width wide', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await _pump(tester, width, (BuildContext context) => galleryPhotoView(context, galleryPhotoIn(album, 'p1')!));
      expect(tester.takeException(), isNull);
      expect(tester.getSemantics(find.text('The beach')).headingLevel, 1);
      expect(tester.getSize(find.text('The beach')).height, greaterThanOrEqualTo(30));
      expect(find.text('The beach'), findsOneWidget, reason: 'the caption is the heading, not said twice');
      semantics.dispose();
    });
  }
}
