import 'dart:convert';
import 'dart:io';

Future<Object?> _getJson(Uri uri) async {
  const timeout = Duration(seconds: 10);
  final client = HttpClient()
    ..userAgent = 'FORGE-Android'
    ..connectionTimeout = timeout;
  try {
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    final response = await request.close();
    if (response.statusCode != 200) {
      throw const HttpException('GitHub unavailable');
    }
    final body = await response.transform(utf8.decoder).join().timeout(timeout);
    return jsonDecode(body);
  } finally {
    client.close(force: true);
  }
}

Future<Object?> latestRelease() => _getJson(
  Uri.https('api.github.com', '/repos/HogRider-999/FORGE/releases/latest'),
);

/// Commits between the installed build's tag and the new build's tag, so
/// "What's changed" shows the real changes of this update instead of the
/// static release-notes text.
Future<Object?> compareCommits(int fromCode, int toCode) => _getJson(
  Uri.https(
    'api.github.com',
    '/repos/HogRider-999/FORGE/compare/android-$fromCode...android-$toCode',
  ),
);
