/// In-app APK downloader interface (Android implementation via
/// conditional import; web stub throws).
abstract class UpdateDownloader {
  void cancel();
  Future<String> run({
    required String url,
    required int code,
    required int expectedBytes,
    required void Function(int received, int total) onProgress,
  });
}
