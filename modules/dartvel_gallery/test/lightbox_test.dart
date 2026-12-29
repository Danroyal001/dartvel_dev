// Opening a photo shows it full-screen, over the app's own header, with the
// arrow keys and a swipe for the previous and next photo and Escape to go
// back. Every photo keeps its own address -- the photo's page is the
// lightbox -- so each move is a navigation, and Back, Forward and a pasted
// link all work. Focus stays inside while it is open and returns to the
// photo's tile in the album when it closes.
import 'package:dartvel_gallery/src/gallery.dart';
import 'package:dartvel_gallery/src/views.dart';
import 'package:dartvel_gallery/src/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart' show DVNavLink;
import 'package:flutter/gestures.dart' show HitTestEntry, HitTestResult;
import 'package:flutter/rendering.dart' show RenderObject, SemanticsFlag, SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const GalleryAlbumView _album = GalleryAlbumView(id: 'a', slug: 'trip', title: 'Trip', published: true);
const GalleryAlbumPage _page = GalleryAlbumPage(album: _album, photos: <GalleryPhotoView>[
  GalleryPhotoView(id: 'p1', galleryAlbumId: 'a', image: '/p1.jpg', alt: 'Beach', caption: 'The beach', width: 1200, height: 800),
  GalleryPhotoView(id: 'p2', galleryAlbumId: 'a', image: '/p2.jpg', alt: 'Boat', width: 1200, height: 800),
  GalleryPhotoView(id: 'p3', galleryAlbumId: 'a', image: '/p3.jpg', alt: 'Market', width: 800, height: 1200),
]);

Future<List<String>> _open(WidgetTester tester, String photo, {Size size = const Size(1366, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final List<String> went = <String>[];
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      appBar: AppBar(title: const Text('Site header')),
      body: Builder(
        builder: (BuildContext context) => galleryPhotoView(context, galleryPhotoIn(_page, photo)!, navigate: went.add),
      ),
    ),
  ));
  await tester.pump();
  return went;
}

bool _focusInsideLightbox() {
  final BuildContext? focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  bool inside = false;
  focused.visitAncestorElements((Element element) {
    if (element.widget.key == galleryLightboxKey) inside = true;
    return !inside;
  });
  return inside;
}

void main() {
  tearDown(() => galleryReturnPhoto = null);

  for (final Size size in const <Size>[Size(390, 844), Size(1024, 768), Size(1366, 900)]) {
    testWidgets('a photo fills the whole window, over the app\'s header, at ${size.width} wide', (WidgetTester tester) async {
      await _open(tester, 'p2', size: size);
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byKey(galleryLightboxKey)), Offset.zero & size);
      // The header is behind it, not beside it.
      final RenderObject header = tester.renderObject(find.text('Site header'));
      final HitTestResult hit = tester.hitTestOnBinding(tester.getCenter(find.text('Site header')));
      expect(hit.path.any((HitTestEntry entry) => entry.target == header), isFalse);
    });
  }

  testWidgets('the right arrow opens the next photo, the left the previous one', (WidgetTester tester) async {
    final List<String> went = await _open(tester, 'p2');
    expect(_focusInsideLightbox(), isTrue, reason: 'the lightbox takes the focus when it opens');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(went, <String>['/albums/trip/p3', '/albums/trip/p1']);
  });

  testWidgets('there is no photo before the first or after the last', (WidgetTester tester) async {
    final List<String> went = await _open(tester, 'p1');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(went, isEmpty);
    expect(find.bySemanticsLabel('Previous photo'), findsNothing);
  });

  testWidgets('it takes the focus from what had it, as when its tile in the album was clicked', (WidgetTester tester) async {
    // In a browser the clicked tile keeps the focus while the photo page
    // builds over it; the keys must still reach the lightbox.
    tester.view.physicalSize = const Size(1366, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final FocusNode tile = FocusNode(debugLabel: 'the clicked tile');
    addTearDown(tile.dispose);
    final List<String> went = <String>[];
    Widget app({required bool open}) => MaterialApp(
          home: Scaffold(
            body: Column(children: <Widget>[
              Focus(focusNode: tile, child: const Text('Open Boat')),
              if (open)
                Builder(builder: (BuildContext context) => galleryPhotoView(context, galleryPhotoIn(_page, 'p2')!, navigate: went.add)),
            ]),
          ),
        );
    await tester.pumpWidget(app(open: false));
    tile.requestFocus();
    await tester.pump();
    await tester.pumpWidget(app(open: true));
    await tester.pump();
    expect(_focusInsideLightbox(), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(went, <String>['/albums/trip/p3']);
  });

  testWidgets('in a light app, everything drawn in the lightbox is dark with readable text, a link preview included', (WidgetTester tester) async {
    // The lightbox swapped in a dark colour scheme and kept the light theme's
    // text and canvas colours: a link's preview card, drawn from that theme,
    // came out a light card whose address line was dark text on a dark bar.
    await _open(tester, 'p2');
    final ThemeData inside = Theme.of(tester.element(find.text('Photo 2 of 3')));
    double contrast(Color a, Color b) {
      final double la = a.computeLuminance(), lb = b.computeLuminance();
      return ((la > lb ? la : lb) + 0.05) / ((la > lb ? lb : la) + 0.05);
    }
    expect(inside.brightness, Brightness.dark);
    expect(inside.canvasColor.computeLuminance(), lessThan(0.2), reason: 'a Material with no colour, as the preview card is');
    for (final (String role, TextStyle? style) in <(String, TextStyle?)>[
      ('bodySmall', inside.textTheme.bodySmall),
      ('titleSmall', inside.textTheme.titleSmall),
      ('bodyMedium', inside.textTheme.bodyMedium),
    ]) {
      expect(contrast(style!.color!, inside.colorScheme.surfaceContainerHighest), greaterThanOrEqualTo(4.5), reason: role);
      expect(contrast(style.color!, inside.canvasColor), greaterThanOrEqualTo(4.5), reason: role);
    }
  });

  testWidgets('Escape goes back to the album, and the album focuses that photo', (WidgetTester tester) async {
    final List<String> went = await _open(tester, 'p2');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(went, <String>['/albums/trip']);
    expect(galleryReturnPhoto, 'p2');

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Builder(builder: (BuildContext context) => galleryAlbumView(context, _page))))));
    await tester.pump();
    final BuildContext focused = FocusManager.instance.primaryFocus!.context!;
    final DVNavLink link = focused.findAncestorWidgetOfExactType<DVNavLink>() ?? (focused.widget as DVNavLink);
    expect(link.semanticLabel, 'Open Boat');
  });

  testWidgets('a swipe moves to the next and previous photo', (WidgetTester tester) async {
    final List<String> went = await _open(tester, 'p2');
    final Offset middle = tester.getCenter(find.byKey(galleryLightboxKey));
    await tester.flingFrom(middle, const Offset(-300, 0), 1500);
    await tester.pumpAndSettle();
    await tester.flingFrom(middle, const Offset(300, 0), 1500);
    await tester.pumpAndSettle();
    expect(went, <String>['/albums/trip/p3', '/albums/trip/p1']);
  });

  testWidgets('Tab goes round the lightbox\'s controls and never leaves it', (WidgetTester tester) async {
    await _open(tester, 'p2');
    for (int tab = 0; tab < 12; tab++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_focusInsideLightbox(), isTrue, reason: 'after $tab tabs');
    }
  });

  testWidgets('a screen reader hears where it is, and nothing behind it', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _open(tester, 'p2');
    final SemanticsNode dialog = tester.getSemantics(find.byKey(galleryLightboxKey));
    expect(dialog.label, 'Photo 2 of 3 in Trip');
    expect(dialog.hasFlag(SemanticsFlag.scopesRoute), isTrue);
    expect(find.bySemanticsLabel('Site header'), findsNothing);
    for (final String control in <String>['Back to Trip', 'Previous photo', 'Next photo']) {
      expect(find.bySemanticsLabel(control), findsOneWidget, reason: control);
    }
    semantics.dispose();
  });
}
