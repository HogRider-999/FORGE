import 'update_downloader.dart';

/// Web stub: in-app APK download is Android-only.
class UpdateDownload implements UpdateDownloader {
  @override
  void cancel() {}

  @override
  Future<String> run({
    required String url,
    required int code,
    required int expectedBytes,
    required void Function(int received, int total) onProgress,
  }) => throw UnsupportedError('Android only');
}

UpdateDownloader createUpdateDownloader() => UpdateDownload();
