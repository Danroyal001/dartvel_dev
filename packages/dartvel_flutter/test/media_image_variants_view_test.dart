// Every web-server build resizes Studio Media uploads, so every one hands its
// app variants. That must not change how any other image renders: only an
// image the server can resize gets a layout pass (a LayoutBuilder throws
// inside intrinsic sizing), and a Media upload asks for the width its slot
// needs.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ImageProvider> providerIn(WidgetTester tester, DVImage image, {double slot = 320}) async {
  // At a pixel ratio of 1, so the slot is the width asked for.
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(devicePixelRatio: 1),
      child: Directionality(
        textDirection: .ltr,
        child: Align(alignment: .topLeft, child: SizedBox(width: slot, child: DVImageView(image))),
      ),
    ),
  );
  return tester.widget<Image>(find.byType(Image)).image;
}

void main() {
  setUp(() => DVImageView.variants = const DVImageVariants(media: true));
  tearDown(DVImageView.resetVariants);

  testWidgets('a Media upload asks the server for the width its slot needs', (WidgetTester tester) async {
    final ImageProvider provider = await providerIn(tester, const DVImage.network('/_dartvel/media/uploads/beach-a1b2c3.jpg'));
    expect(provider, const NetworkImage('_dartvel/image?src=_dartvel%2Fmedia%2Fuploads%2Fbeach-a1b2c3.jpg&w=384&q=75'));
  });

  testWidgets('any other image renders exactly as before, with no layout pass', (WidgetTester tester) async {
    for (final DVImage image in const <DVImage>[DVImage.asset('assets/hero.png'), DVImage.network('https://cdn.example.com/a.jpg')]) {
      await providerIn(tester, image);
      expect(find.byType(LayoutBuilder), findsNothing, reason: image.reference);
    }
  });

  testWidgets('so it still sizes inside an intrinsic layout', (WidgetTester tester) async {
    await tester.pumpWidget(const Directionality(
      textDirection: .ltr,
      child: IntrinsicHeight(child: Row(children: <Widget>[DVImageView(DVImage.asset('assets/hero.png'), width: 40, height: 40)])),
    ));
    expect(tester.takeException(), isNull);
  });
}
