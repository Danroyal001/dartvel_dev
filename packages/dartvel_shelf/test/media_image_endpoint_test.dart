// A picture uploaded through Studio's Media library is resized by the same
// endpoint as the application's own images, read from the Media library
// rather than from the site: `/_dartvel/image?src=_dartvel/media/<key>&w=`.
import 'dart:io';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_shelf/src/image_endpoint.dart';
import 'package:image/image.dart' as img;
import 'package:test/test.dart';

List<int> jpeg(int width, int height) => img.encodeJpg(
      img.fill(img.Image(width: width, height: height), color: img.ColorRgb8(20, 120, 220)),
    );

Future<List<int>> bytesOf(Response response) async => <int>[
      for (final List<int> chunk in await response.body!.stream.toList()) ...chunk,
    ];

void main() {
  late Directory web;
  late List<String> read;
  final Map<String, List<int>> library = <String, List<int>>{
    'uploads/beach-a1b2c3.jpg': jpeg(1600, 900),
  };

  setUp(() {
    web = Directory.systemTemp.createTempSync('dv_media_img_');
    addTearDown(() => web.deleteSync(recursive: true));
    File('${web.path}/assets/hero.jpg')
      ..createSync(recursive: true)
      ..writeAsBytesSync(jpeg(1600, 900));
    read = <String>[];
  });

  Future<Response?> ask(String src, int width, {DVImageVariants variants = const DVImageVariants(media: true), bool reader = true}) =>
      dvImageVariantResponse(
        Request(
          method: 'GET',
          url: Uri.parse('http://example.com/$dvImageEndpointPath?src=${Uri.encodeQueryComponent(src)}&w=$width'),
          headers: Headers(),
          bodyStream: const Stream<List<int>>.empty(),
        ),
        webRoot: web.path,
        variants: variants,
        readMedia: reader
            ? (String key) async {
                read.add(key);
                return library[key];
              }
            : null,
      );

  test('an upload is read from the Media library and resized', () async {
    final Response? response = await ask('_dartvel/media/uploads/beach-a1b2c3.jpg', 640);
    expect(response!.status, 200);
    expect(read, <String>['uploads/beach-a1b2c3.jpg']);
    final img.Image? made = img.decodeImage(Uint8List.fromList(await bytesOf(response)));
    expect(made!.width, 640);
  });

  test('an upload that is not there is not found', () async {
    final Response? response = await ask('_dartvel/media/uploads/gone-zzzzzz.jpg', 640);
    expect(response!.status, 404);
  });

  test('with no Media library to read, an upload is not found', () async {
    final Response? response = await ask('_dartvel/media/uploads/beach-a1b2c3.jpg', 640, reader: false);
    expect(response!.status, 404);
  });

  test('serving media resizes none of the site\'s own files', () async {
    final Response? response = await ask('assets/hero.jpg', 640);
    expect(response!.status, 404);
    expect(read, isEmpty);
  });

  test('a build that serves no media answers the address like any other', () async {
    expect(await ask('_dartvel/media/uploads/beach-a1b2c3.jpg', 640, variants: const DVImageVariants()), isNull);
  });

  test('the Media library is never asked for a key outside it', () async {
    final Response? response = await ask('_dartvel/media/../assets/hero.jpg', 640);
    expect(response!.status, 400);
    expect(read, isEmpty);
  });
}
