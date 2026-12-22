import 'dart:convert';
import 'dart:io';

Future<Object?> latestRelease() async {
  const timeout = Duration(seconds: 10);
  final client = HttpClient()
    ..userAgent = 'FORGE-Android'
    ..connectionTimeout = timeout;
  Future<Object?> fetch() async {
    final request = await client.getUrl(
      Uri.https('api.github.com', '/repos/HogRider-999/FORGE/releases/latest'),
    );
    request.followRedirects = false;
    final response = await request.close();
    if (response.statusCode != 200) {
      throw const HttpException('Release unavailable');
    }
    return jsonDecode(await response.transform(utf8.decoder).join());
  }

  try {
    return await fetch().timeout(timeout);
  } finally {
    client.close(force: true);
  }
}
