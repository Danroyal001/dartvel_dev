// Pictures uploaded through Studio's Media library get resized copies the way
// the application's own images do: the server answers
// `_dartvel/image?src=_dartvel/media/<key>&w=` from the Media library, the
// app asks for the width its slot needs, and the server-rendered `<img>`
// lists the same addresses in its `srcset`, so the browser and the app fetch
// one file, not two.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  const DVImageVariants served = DVImageVariants(media: true);

  group('a Media upload', () {
    test('is resized by the server on a build that serves media', () {
      expect(
        served.variantUrl('/_dartvel/media/uploads/beach-a1b2c3.jpg', 600),
        '_dartvel/image?src=_dartvel%2Fmedia%2Fuploads%2Fbeach-a1b2c3.jpg&w=640&q=75',
      );
    });

    test('is the same address with or without its leading slash', () {
      expect(
        served.variantUrl('_dartvel/media/uploads/beach-a1b2c3.jpg', 600),
        served.variantUrl('/_dartvel/media/uploads/beach-a1b2c3.jpg', 600),
      );
    });

    test('is fetched as it is where no server resizes it', () {
      expect(const DVImageVariants().variantUrl('/_dartvel/media/uploads/beach-a1b2c3.jpg', 600), isNull);
    });

    test('makes a build active, so the app is handed the variants', () {
      expect(served.isActive, isTrue);
      expect(const DVImageVariants().isActive, isFalse);
    });

    test('does not route the application\'s other images through the server', () {
      expect(served.variantUrl('assets/assets/hero.png', 600), isNull);
      expect(served.variantUrl('/elsewhere/picture.png', 600), isNull);
    });

    test('is recognised by its key, and nothing else is', () {
      expect(dvMediaImageKey('/_dartvel/media/uploads/beach-a1b2c3.jpg'), 'uploads/beach-a1b2c3.jpg');
      expect(dvMediaImageKey('_dartvel/media/uploads/beach-a1b2c3.jpg'), 'uploads/beach-a1b2c3.jpg');
      expect(dvMediaImageKey('/_dartvel/media/../secrets.png'), isNull);
      expect(dvMediaImageKey('/_dartvel/media/uploads/notes.pdf'), isNull);
      expect(dvMediaImageKey('/p1.jpg'), isNull);
      expect(dvMediaImageKey('https://cdn.example.com/_dartvel/media/uploads/a.jpg'), isNull);
    });

    test('survives the trip to the app and the server', () {
      final DVImageVariants back = DVImageVariants.fromJson(served.toDartDefine());
      expect(back.media, isTrue);
      expect(DVImageVariants.fromJson(const DVImageVariants().toJson()).media, isFalse);
    });

    test('is a request the server accepts', () {
      final ({DVImageVariantRequest? request, String? refusal}) parsed = DVImageVariantRequest.parse(
        <String, String>{'src': '_dartvel/media/uploads/beach-a1b2c3.jpg', 'w': '640'},
        served,
      );
      expect(parsed.refusal, isNull);
      expect(parsed.request!.mediaKey, 'uploads/beach-a1b2c3.jpg');
    });
  });

  group('a srcset', () {
    test('lists the widths below the picture\'s own, then the picture itself', () {
      final String? srcset = served.srcset('/_dartvel/media/uploads/beach-a1b2c3.jpg', width: 1000);
      expect(srcset, isNotNull);
      final List<String> entries = srcset!.split(', ');
      expect(entries.first, '_dartvel/image?src=_dartvel%2Fmedia%2Fuploads%2Fbeach-a1b2c3.jpg&w=256&q=75 256w');
      expect(entries, contains('_dartvel/image?src=_dartvel%2Fmedia%2Fuploads%2Fbeach-a1b2c3.jpg&w=640&q=75 640w'));
      expect(entries.any((String entry) => entry.contains('w=1080')), isFalse);
      expect(entries.last, '/_dartvel/media/uploads/beach-a1b2c3.jpg 1000w');
    });

    test('of a picture whose width is unknown goes up to 2048', () {
      final List<String> entries = served.srcset('/_dartvel/media/uploads/beach-a1b2c3.jpg')!.split(', ');
      expect(entries.last, endsWith('&w=2048&q=75 2048w'));
      expect(entries.any((String entry) => entry.contains('w=3840')), isFalse);
    });

    test('is null where there is nothing smaller to offer', () {
      expect(const DVImageVariants().srcset('/_dartvel/media/uploads/beach-a1b2c3.jpg', width: 1000), isNull);
      expect(served.srcset('/_dartvel/media/uploads/icon-a1b2c3.png', width: 100), isNull);
    });
  });

  group('a document image', () {
    const DVDocumentBlock block = DVDocumentBlock.image('The beach', '/_dartvel/media/uploads/beach-a1b2c3.jpg',
        width: 1000, height: 600, sizes: '(max-width: 600px) 100vw, 25vw');

    test('carries a srcset and sizes on a server that resizes it', () {
      final String html = block.toHtml(variants: served);
      expect(html, contains(' srcset="_dartvel/image?src=_dartvel%2Fmedia%2Fuploads%2Fbeach-a1b2c3.jpg&amp;w=256&amp;q=75 256w, '));
      expect(html, contains(' sizes="(max-width: 600px) 100vw, 25vw"'));
      expect(html, contains('src="/_dartvel/media/uploads/beach-a1b2c3.jpg"'));
      expect(html, contains('width="1000" height="600"'));
    });

    test('is 100vw wide unless it says otherwise', () {
      const DVDocumentBlock plain = DVDocumentBlock.image('The beach', '/_dartvel/media/uploads/beach-a1b2c3.jpg', width: 1000);
      expect(plain.toHtml(variants: served), contains(' sizes="100vw"'));
    });

    test('is written exactly as before where nothing is resized', () {
      expect(
        block.toHtml(),
        '<img src="/_dartvel/media/uploads/beach-a1b2c3.jpg" alt="The beach" width="1000" height="600" loading="lazy" decoding="async">',
      );
    });

    test('keeps its sizes through JSON', () {
      expect(DVDocumentBlock.fromJson(block.toJson()).sizes, '(max-width: 600px) 100vw, 25vw');
    });
  });
}
