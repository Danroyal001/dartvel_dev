import 'dart:convert';
import 'dart:io';

/// Posts one batch from a device to the application's backend.
Future<bool> dvPostInteractions(Uri endpoint, String body) async {
  final HttpClient client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10);
  try {
    final HttpClientRequest request = await client.postUrl(endpoint);
    request.headers.contentType = ContentType('text', 'plain', charset: 'utf-8');
    request.add(utf8.encode(body));
    final HttpClientResponse response = await request.close();
    await response.drain<void>();
    return response.statusCode < 500 && response.statusCode != 429;
  } on Object {
    return false;
  } finally {
    client.close();
  }
}
