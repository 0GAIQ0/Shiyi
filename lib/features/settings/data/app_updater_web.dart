import 'package:dio/dio.dart';
import 'package:web/web.dart' as web;

class InstalledAppVersion {
  const InstalledAppVersion({
    required this.versionName,
    required this.versionCode,
  });

  final String versionName;
  final int versionCode;
}

enum ApkInstallOutcome {
  launched,
  needsPermission,
  unsupported,
}

class PlatformAppUpdater {
  static bool get isAndroidNative => false;

  static Future<InstalledAppVersion?> getInstalledVersion() async => null;

  static Future<String> downloadApk({
    required Dio dio,
    required String url,
    required String filename,
    required int expectedBytes,
    required void Function(int received, int total) onProgress,
    required CancelToken cancelToken,
  }) async {
    web.window.open(url, '_blank');
    throw UnsupportedError('Web 端已在新标签页打开 APK 下载链接');
  }

  static Future<bool> fileExists(String path) async => false;

  static Future<ApkInstallOutcome> installApk(String filePath) async =>
      ApkInstallOutcome.unsupported;

  static Future<bool> openExternalUrl(String url) async {
    web.window.open(url, '_blank');
    return true;
  }
}
