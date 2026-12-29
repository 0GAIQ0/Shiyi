import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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
  static const MethodChannel _channel = MethodChannel('shiyi/app_updater');

  static bool get isAndroidNative => !kIsWeb && Platform.isAndroid;

  static Future<InstalledAppVersion?> getInstalledVersion() async {
    if (!isAndroidNative) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
      if (raw == null) return null;
      final name = (raw['versionName'] as String?)?.trim();
      final code = (raw['versionCode'] as num?)?.toInt() ?? 0;
      if (name == null || name.isEmpty) return null;
      return InstalledAppVersion(versionName: name, versionCode: code);
    } catch (_) {
      return null;
    }
  }

  static Future<String> downloadApk({
    required Dio dio,
    required String url,
    required String filename,
    required int expectedBytes,
    required void Function(int received, int total) onProgress,
    required CancelToken cancelToken,
  }) async {
    if (!isAndroidNative) {
      throw UnsupportedError('当前平台不支持应用内 APK 下载安装');
    }

    final dirPath = await _channel.invokeMethod<String>('getUpdateCacheDir');
    if (dirPath == null || dirPath.isEmpty) {
      throw StateError('无法获取本地安装包缓存目录');
    }
    final dir = Directory(dirPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    // Clean stale APK files to save storage
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.apk')) {
        try {
          await entity.delete();
        } catch (_) {}
      }
    }

    final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final targetPath = '${dir.path}${Platform.pathSeparator}$safeName';
    final tmpPath = '$targetPath.part';

    final tmpFile = File(tmpPath);
    if (await tmpFile.exists()) {
      await tmpFile.delete();
    }

    try {
      await dio.download(
        url,
        tmpPath,
        cancelToken: cancelToken,
        deleteOnError: true,
        options: Options(
          followRedirects: true,
          receiveTimeout: const Duration(minutes: 10),
          headers: const {'Accept': 'application/octet-stream'},
        ),
        onReceiveProgress: (received, total) {
          onProgress(received, total > 0 ? total : expectedBytes);
        },
      );

      final stat = await tmpFile.stat();
      if (stat.size < 100 * 1024) {
        await tmpFile.delete();
        throw StateError('下载的安装包过小或损坏（${stat.size} 字节），请检查网络或镜像配置后重试');
      }
      if (expectedBytes > 0 && stat.size != expectedBytes) {
        await tmpFile.delete();
        throw StateError(
          '安装包校验失败（预期 $expectedBytes 字节，实际 ${stat.size} 字节），请重新下载',
        );
      }

      final finalFile = File(targetPath);
      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await tmpFile.rename(targetPath);
      return targetPath;
    } catch (_) {
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  static Future<bool> fileExists(String path) async {
    if (path.isEmpty) return false;
    return File(path).exists();
  }

  static Future<ApkInstallOutcome> installApk(String filePath) async {
    if (!isAndroidNative) return ApkInstallOutcome.unsupported;
    final res = await _channel.invokeMapMethod<String, dynamic>(
      'installApk',
      {'filePath': filePath},
    );
    final status = res?['status'] as String?;
    if (status == 'needs_permission') {
      return ApkInstallOutcome.needsPermission;
    }
    return ApkInstallOutcome.launched;
  }

  static Future<bool> openExternalUrl(String url) async {
    if (!isAndroidNative) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'openExternalUrl',
        {'url': url},
      );
      return ok == true;
    } catch (_) {
      return false;
    }
  }
}
