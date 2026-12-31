// Images and videos are DVBox's, and a bundled one is typed.
//
// DVImageView was a second way to say what DVBox already says, and
// DVImage.asset('assets/logo.png') put a path in a string, which nothing
// checks. A page names a bundled file through the generated DVAsset, and
// shows it with DVBox.image, a background image or a background video.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// What `dartvel routes` generates for a project's bundled files.
enum _Asset implements DVAssetRef {
  logoSmall('assets/images/logo-small.png', DVAssetKind.image),
  marketingVideo('assets/video/marketing.mp4', DVAssetKind.video);

  const _Asset(this.path, this.kind);

  @override
  final String path;

  @override
  final DVAssetKind kind;
}

void main() {
  testWidgets('DVBox.image shows a bundled image', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: DVBox.image(_Asset.logoSmall, width: 120, height: 40),
    ));

    final Image image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<AssetImage>());
    expect((image.image as AssetImage).assetName,
        'assets/images/logo-small.png');
  });

  testWidgets('DVBox.image shows an image a model holds',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: DVBox.image(const DVImage.network('https://example.com/a.png')),
    ));

    expect(find.byType(Image), findsOneWidget);
  });

  test('asking for a video as an image says which asset and what it is', () {
    expect(
      () => DVBox.image(_Asset.marketingVideo),
      throwsA(isA<ArgumentError>().having((ArgumentError e) => '$e', 'it says',
          allOf(contains('marketingVideo'), contains('is a video')))),
    );
  });

  testWidgets('a background image is a modifier, and takes an asset',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: const DVBox(DVText('Hero'))
          .modifier(const DVModifier().backgroundImage(_Asset.logoSmall)),
    ));

    // The file is not in a test bundle, and the decoration is what is
    // being asserted rather than the pixels.
    tester.takeException();
    final DecoratedBox box = tester.widgetList<DecoratedBox>(
      find.byType(DecoratedBox),
    ).firstWhere((DecoratedBox b) =>
        (b.decoration as BoxDecoration).image != null);
    final DecorationImage image = (box.decoration as BoxDecoration).image!;
    expect((image.image as AssetImage).assetName,
        'assets/images/logo-small.png');
    expect(image.fit, BoxFit.cover);
  });

  testWidgets('a background image can tile, which is what a texture is',
      (WidgetTester tester) async {
    // Grain, a hairline grid, a paper fibre: a texture is a small tile
    // repeated, and without repeat the only thing a background image can do
    // is stretch one picture over the box. A 96-pixel grain tile covered
    // over a page band is a blur, so a site that wanted texture reached for
    // a gradient instead, which is the thing texture exists to replace.
    await tester.pumpWidget(MaterialApp(
      home: const DVBox(DVText('Hero')).modifier(const DVModifier()
          .backgroundImage(_Asset.logoSmall,
              repeat: ImageRepeat.repeat, fit: .none, opacity: 0.06)),
    ));

    tester.takeException();
    final DecoratedBox box = tester.widgetList<DecoratedBox>(
      find.byType(DecoratedBox),
    ).firstWhere((DecoratedBox b) =>
        (b.decoration as BoxDecoration).image != null);
    final DecorationImage image = (box.decoration as BoxDecoration).image!;
    expect(image.repeat, ImageRepeat.repeat);
    expect(image.fit, BoxFit.none);
    expect(image.opacity, 0.06);
  });

  testWidgets('a background video plays behind its box',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: const DVBox(DVText('Hero')).modifier(
          const DVModifier().backgroundVideo(_Asset.marketingVideo)),
    ));
    await tester.pump();

    tester.takeException();
    expect(find.byType(DVBackgroundVideo), findsOneWidget);
    expect(
        tester
            .widget<DVBackgroundVideo>(find.byType(DVBackgroundVideo))
            .source
            .reference,
        'assets/video/marketing.mp4');
  });

  test('a background video refuses anything but a video', () {
    expect(
      () => const DVModifier().backgroundVideo(_Asset.logoSmall),
      throwsA(isA<ArgumentError>()),
    );
  });

  // Dartvel Cloud's landing (3.50.13) framed each screenshot under a line of
  // text, the way a browser window shows its address, in the page's
  // scrolling list. The capture found no image node there, so the
  // server-rendered document had no description for any screenshot: each
  // went out as an alt="" picture in the aria-hidden paint layer and nothing
  // else.
  testWidgets('a labelled image is its own image node, beside other text',
      (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    const String alt = 'A finished Linux build: status, download and log.';
    await tester.pumpWidget(MaterialApp(
      home: DVBox.scrollableList(<Widget>[
        DVBox(
          DVBox.list(<Widget>[
            DVBox.row(<Widget>[
              DVBox(null, const DVModifier().width(10).height(10).rounded(5)),
              const DVText('cloud.dartvel.dev'),
            ], spacing: 6),
            // Sized, so the box is on screen whether or not the file decodes
            // here: a node with an empty box is dropped from the tree
            // whatever it says.
            DVBox.image(_Asset.logoSmall, alt: alt, width: 320, height: 200),
          ], spacing: 0),
          const DVModifier().rounded(14).clipContent(),
        ),
      ]),
    ));

    final List<SemanticsNode> images = <SemanticsNode>[];
    void visit(SemanticsNode node) {
      if (node.flagsCollection.isImage) images.add(node);
      node.visitChildren((SemanticsNode child) {
        visit(child);
        return true;
      });
    }

    visit(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
    expect(images, hasLength(1));
    expect(images.single.label, alt);
    // And only there: not also merged into the frame around it.
    expect(find.bySemanticsLabel(RegExp(RegExp.escape(alt))), findsOneWidget);
    // The address line is still read as its own text, once.
    expect(find.bySemanticsLabel('cloud.dartvel.dev'), findsOneWidget);
    handle.dispose();
  });
}
