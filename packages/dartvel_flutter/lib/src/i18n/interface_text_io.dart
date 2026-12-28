/// Changed interface text for an installed app: from its own backend.
library;

import 'dart:convert';
import 'dart:io';

import '../../dartvel_flutter.dart' show DV;

String? dvInterfaceTextInPage() => null;

Future<String?> dvFetchInterfaceText(String path) async {
  final Uri uri = Uri.parse(DV.baseUrl).resolve(path);
  final HttpClient client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5);
  try {
    final HttpClientRequest request =
        await client.getUrl(uri).timeout(const Duration(seconds: 5));
    final HttpClientResponse response =
        await request.close().timeout(const Duration(seconds: 5));
    final String text = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 10));
    return response.statusCode == 200 ? text : null;
  } finally {
    client.close(force: true);
  }
}
