// The request a backend function is answering, as it arrived.
//
// A payment provider signs the exact bytes it sent: Paystack puts the
// HMAC-SHA512 of the raw body in x-paystack-signature, Flutterwave's newer
// webhooks an HMAC-SHA256 in flutterwave-signature. A backend function had
// its parsed parameters and nothing else, so no webhook could be verified:
// the bytes were gone by the time it ran, and so were the headers. The
// silent failures these cover:
//
//  * a body handed over re-encoded -- decoded as UTF-8 and encoded again --
//    which still looks like the body and no longer matches the signature;
//  * a header looked up by the case the sender happened to use;
//  * a signature compared as text, so an uppercase hex digest or a base64
//    one is refused while a forged one of the same length is merely slower;
//  * an empty secret, which every sender can sign with.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

DVBackendRequest webhook(List<int> body, Map<String, String> headers) =>
    DVBackendRequest(
      method: 'POST',
      url: Uri.parse('http://localhost/webhooks/paystack'),
      headers: Headers(headers),
      rawBody: Uint8List.fromList(body),
    );

void main() {
  const String secret = 'sk_test_0123456789';
  // Not UTF-8: 0xff and a lone continuation byte. Decoding and re-encoding
  // these turns each into U+FFFD, three different bytes.
  final List<int> bytes = <int>[
    ...utf8.encode('{"event":"charge.success","amount":5000}'),
    0xff,
    0x80,
    0x00,
  ];
  final String sha512Hex =
      Hmac(sha512, utf8.encode(secret)).convert(bytes).toString();

  test('a backend function context carries the request it is answering', () {
    final DVBackendRequest request =
        webhook(bytes, <String, String>{'X-Paystack-Signature': sha512Hex});
    final DVContext context = DVContext(request: request);

    expect(context.request, same(request));
    expect(context.request.method, 'POST');
    expect(context.request.url.path, '/webhooks/paystack');
  });

  test('the raw body is the bytes that arrived, not a re-encoding of them',
      () {
    final DVContext context =
        DVContext(request: webhook(bytes, const <String, String>{}));

    expect(context.request.rawBody, bytes);
    expect(context.request.rawBody, isA<Uint8List>());
    // The trap: what a body that went through a string looks like.
    expect(utf8.encode(utf8.decode(bytes, allowMalformed: true)),
        isNot(bytes));
  });

  test('headers are found whatever case the sender used', () {
    final DVBackendRequest request = webhook(
        bytes, <String, String>{'X-Paystack-Signature': sha512Hex});

    expect(request.headers.get('x-paystack-signature'), sha512Hex);
    expect(request.headers.get('X-PAYSTACK-SIGNATURE'), sha512Hex);
  });

  test('the body as text, for a verifier that takes a string', () {
    final DVBackendRequest request = webhook(
        utf8.encode('{"event":"charge.success"}'), const <String, String>{});

    expect(request.text, '{"event":"charge.success"}');
  });

  group('verifyHmac', () {
    test('accepts the sender\'s signature over the exact bytes', () {
      final DVBackendRequest request = webhook(
          bytes, <String, String>{'X-Paystack-Signature': sha512Hex});

      expect(
          request.verifyHmac('x-paystack-signature',
              secret: secret, algorithm: .sha512),
          isTrue);
    });

    test('refuses a signature made with another secret', () {
      final String forged =
          Hmac(sha512, utf8.encode('guessed')).convert(bytes).toString();
      final DVBackendRequest request =
          webhook(bytes, <String, String>{'x-paystack-signature': forged});

      expect(
          request.verifyHmac('x-paystack-signature',
              secret: secret, algorithm: .sha512),
          isFalse);
    });

    test('refuses a signature over a body that was changed', () {
      final List<int> changed = <int>[...bytes]..[12] ^= 1;
      final DVBackendRequest request =
          webhook(changed, <String, String>{'x-paystack-signature': sha512Hex});

      expect(
          request.verifyHmac('x-paystack-signature',
              secret: secret, algorithm: .sha512),
          isFalse);
    });

    test('refuses when the header is missing or empty', () {
      expect(
          webhook(bytes, const <String, String>{})
              .verifyHmac('x-paystack-signature', secret: secret),
          isFalse);
      expect(
          webhook(bytes, <String, String>{'x-paystack-signature': ''})
              .verifyHmac('x-paystack-signature', secret: secret),
          isFalse);
    });

    test('refuses the right digest under the wrong algorithm', () {
      final DVBackendRequest request = webhook(
          bytes, <String, String>{'x-paystack-signature': sha512Hex});

      // sha256 is the default.
      expect(request.verifyHmac('x-paystack-signature', secret: secret),
          isFalse);
    });

    test('reads a base64 signature and an uppercase hex one', () {
      final Digest digest = Hmac(sha256, utf8.encode(secret)).convert(bytes);
      expect(
          webhook(bytes, <String, String>{
            'flutterwave-signature': base64.encode(digest.bytes),
          }).verifyHmac('flutterwave-signature', secret: secret),
          isTrue);
      expect(
          webhook(bytes, <String, String>{
            'x-signature': digest.toString().toUpperCase(),
          }).verifyHmac('x-signature', secret: secret),
          isTrue);
    });

    test('strips a declared prefix and refuses a signature without it', () {
      final String hex =
          Hmac(sha256, utf8.encode(secret)).convert(bytes).toString();
      expect(
          webhook(bytes, <String, String>{'x-hub-signature-256': 'sha256=$hex'})
              .verifyHmac('x-hub-signature-256',
                  secret: secret, prefix: 'sha256='),
          isTrue);
      expect(
          webhook(bytes, <String, String>{'x-hub-signature-256': hex})
              .verifyHmac('x-hub-signature-256',
                  secret: secret, prefix: 'sha256='),
          isFalse);
    });

    test('refuses to check against an empty secret', () {
      // Anybody can sign with an empty key, so a missing environment variable
      // would otherwise turn into a webhook that believes everyone.
      final String emptyKeyed =
          Hmac(sha256, const <int>[]).convert(bytes).toString();
      final DVBackendRequest request =
          webhook(bytes, <String, String>{'x-signature': emptyKeyed});

      expect(() => request.verifyHmac('x-signature', secret: ''),
          throwsStateError);
    });
  });

  test('outside a request there is no request to read', () {
    expect(() => DVContext().request, throwsStateError);
  });

  test('a request whose body the function streams itself has no raw body', () {
    final DVBackendRequest request = DVBackendRequest(
      method: 'POST',
      url: Uri.parse('http://localhost/upload'),
      headers: Headers(<String, String>{'content-type': 'video/mp4'}),
    );

    expect(request.headers.get('Content-Type'), 'video/mp4');
    expect(() => request.rawBody, throwsStateError);
  });
}
