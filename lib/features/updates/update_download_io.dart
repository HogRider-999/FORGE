import 'dart:io';

import 'update_downloader.dart';

import 'package:path_provider/path_provider.dart';

/// Downloads the release APK into the app cache with progress reporting.
/// Returns the final file path; throws on cancel, network error, or a
/// size mismatch so a partial file is never handed to the installer.
class UpdateDownload implements UpdateDownloader {
  HttpClient? _client;
  bool _cancelled = false;

  @override
  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  @override
  Future<String> run({
    required String url,
    required int code,
    required int expectedBytes,
    required void Function(int received, int total) onProgress,
  }) async {
    final cache = await getApplicationCacheDirectory();
    final dir = Directory('${cache.path}/updates');
    await dir.create(recursive: true);
    final part = File('${dir.path}/FORGE-$code.apk.part');
    final target = File('${dir.path}/FORGE-$code.apk');
    if (await target.exists() && await target.length() == expectedBytes) {
      onProgress(expectedBytes, expectedBytes);
      return target.path;
    }
    final client = _client = HttpClient()..userAgent = 'FORGE-Android';
    IOSink? sink;
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('Download failed (${response.statusCode})');
      }
      final total = response.contentLength > 0
          ? response.contentLength
          : expectedBytes;
      var received = 0;
      sink = part.openWrite();
      await for (final chunk in response) {
        if (_cancelled) throw const _Cancelled();
        sink.add(chunk);
        received += chunk.length;
        onProgress(received, total);
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (_cancelled) throw const _Cancelled();
      final size = await part.length();
      if (size != expectedBytes) {
        throw HttpException('Size mismatch: $size != $expectedBytes');
      }
      if (await target.exists()) await target.delete();
      await part.rename(target.path);
      return target.path;
    } catch (_) {
      await sink?.close();
      if (await part.exists()) await part.delete();
      rethrow;
    } finally {
      client.close(force: true);
      _client = null;
    }
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
  @override
  String toString() => 'Download cancelled';
}

UpdateDownloader createUpdateDownloader() => UpdateDownload();
