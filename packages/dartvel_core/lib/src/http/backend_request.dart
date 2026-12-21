import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

import 'wintercg.dart' show Headers;

/// The hash an HMAC signature is made with, for
/// [DVBackendRequest.verifyHmac].
///
/// The ones webhook senders use: SHA-256 for most (Flutterwave, GitHub,
/// Shopify), SHA-512 for Paystack, SHA-1 for the senders that still sign
/// with it (Twilio).
enum DVHmacAlgorithm {
  sha1,
  sha256,
  sha512;

  crypto.Hash get _hash => switch (this) {
        .sha1 => crypto.sha1,
        .sha256 => crypto.sha256,
        .sha512 => crypto.sha512,
      };
}

/// The request a backend function is answering, as it arrived:
/// `context.request` on the `DVContext` the function is handed.
///
/// A webhook sender signs the exact bytes it sent, so verifying one needs
/// those bytes and the header the signature is in. The parsed parameters are
/// neither: a body decoded as text and encoded again is a different body
/// wherever it was not valid UTF-8, and a signature over it no longer
/// matches. So the generated backend reads the body once, keeps the bytes,
/// and hands the same bytes to the parameter decoder and to this.
final class DVBackendRequest {
  /// [rawBody] is null for a function that takes the `Request` and reads its
  /// body itself, as a stream: the bytes were never held, and [rawBody] says
  /// so rather than answering an empty body.
  DVBackendRequest({
    required this.method,
    required this.url,
    required this.headers,
    Uint8List? rawBody,
  }) : _rawBody = rawBody;

  /// The HTTP method, uppercase as it arrived.
  final String method;

  /// The URL the request named, with its query.
  final Uri url;

  /// The request's headers. `headers.get(name)` matches the name without
  /// regard to case, as HTTP header names are.
  final Headers headers;

  final Uint8List? _rawBody;

  /// The body exactly as it arrived, byte for byte. Empty for a request
  /// without one.
  ///
  /// Held to the route's body limit like the parameters are: the limit is
  /// applied while the body is read, before any of it reaches here.
  Uint8List get rawBody {
    final Uint8List? body = _rawBody;
    if (body == null) {
      throw StateError(
        'This backend function takes the Request and reads its body itself, '
        'so the body was never held: read it from the Request.',
      );
    }
    return body;
  }

  /// The body as UTF-8 text, for a verifier that takes a string, such as
  /// `DV.Billing.handleWebhook`.
  ///
  /// A byte that is not UTF-8 becomes U+FFFD rather than an error, so a body
  /// that was not text fails the signature check it is handed to instead of
  /// failing the request.
  String get text => utf8.decode(rawBody, allowMalformed: true);

  /// Whether the [header] carries the HMAC of [rawBody] keyed with [secret].
  ///
  /// The signature may be hex, in either case, or base64, which covers how
  /// senders write it; [prefix] is a label the sender puts before it, such as
  /// GitHub's `sha256=`, and a signature without it is refused. Compared in
  /// constant time, so a forgery learns nothing from how long the refusal
  /// took. False when the header is missing or empty.
  ///
  /// Throws a [StateError] when [secret] is empty: anybody can sign with an
  /// empty key, and an unset environment variable must not turn into a
  /// webhook that believes every sender.
  ///
  /// Payments do not need this: `DV.Billing.handleWebhook` verifies with the
  /// configured provider's own secret and applies the event.
  bool verifyHmac(
    String header, {
    required String secret,
    DVHmacAlgorithm algorithm = .sha256,
    String prefix = '',
  }) {
    if (secret.isEmpty) {
      throw StateError(
        'verifyHmac was given an empty secret, which anybody can sign with. '
        'Set the webhook secret before accepting webhooks.',
      );
    }
    String? given = headers.get(header)?.trim();
    if (given == null || given.isEmpty) return false;
    if (prefix.isNotEmpty) {
      if (!given.startsWith(prefix)) return false;
      given = given.substring(prefix.length);
    }
    final List<int> expected =
        crypto.Hmac(algorithm._hash, utf8.encode(secret)).convert(rawBody).bytes;
    final List<int>? signature = _signatureBytes(given, expected.length);
    if (signature == null) return false;
    return _constantTimeEquals(signature, expected);
  }

  /// [text] decoded as hex when it is [length] bytes of hex, else as base64;
  /// null when it is neither.
  static List<int>? _signatureBytes(String text, int length) {
    if (text.length == length * 2 &&
        RegExp(r'^[0-9a-fA-F]+$').hasMatch(text)) {
      return <int>[
        for (int at = 0; at < text.length; at += 2)
          int.parse(text.substring(at, at + 2), radix: 16),
      ];
    }
    try {
      return base64.decode(base64.normalize(text));
    } on FormatException {
      return null;
    }
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    int difference = a.length ^ b.length;
    final int length = a.length < b.length ? a.length : b.length;
    for (int i = 0; i < length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }
}
