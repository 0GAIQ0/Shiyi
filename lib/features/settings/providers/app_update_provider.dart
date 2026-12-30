import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/app_updater_platform.dart';

const String kShiyiRepoOwner = '0GAIQ0';
const String kShiyiRepoName = 'Shiyi';
const String kShiyiRepoUrl = 'https://github.com/$kShiyiRepoOwner/$kShiyiRepoName';
const String kShiyiReleasesUrl = '$kShiyiRepoUrl/releases';
const String kShiyiLatestReleaseApi =
    'https://api.github.com/repos/$kShiyiRepoOwner/$kShiyiRepoName/releases/latest';

// Must stay synced with pubspec.yaml version
const String kShiyiBuildVersionName = '0.1.11';
const int kShiyiBuildVersionCode = 12;

/// Compares two semantic version strings such as "v0.1.3" and "0.1.2".
/// Returns > 0 if [latest] is newer than [current], 0 if equal, < 0 if older.
int compareSemver(String latest, String current) {
  List<int> parseParts(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final core = cleaned.split(RegExp(r'[-+]')).first;
    final segments = core.split('.');
    return List<int>.generate(
      3,
      (i) => i < segments.length ? (int.tryParse(segments[i]) ?? 0) : 0,
    );
  }

  final a = parseParts(latest);
  final b = parseParts(current);
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i].compareTo(b[i]);
  }
  return 0;
}

class GitHubReleaseInfo {
  const GitHubReleaseInfo({
    required this.tagName,
    required this.title,
    required this.body,
    required this.htmlUrl,
    this.publishedAt,
    this.apkAssetName,
    this.apkDownloadUrl,
    this.apkSizeBytes = 0,
  });

  final String tagName;
  final String title;
  final String body;
  final String htmlUrl;
  final DateTime? publishedAt;
  final String? apkAssetName;
  final String? apkDownloadUrl;
  final int apkSizeBytes;

  factory GitHubReleaseInfo.fromJson(Map<String, dynamic> json) {
    final assets = (json['assets'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();

    Map<String, dynamic>? chosenApk;
    for (final a in assets) {
      final name = (a['name'] as String? ?? '').toLowerCase();
      if (name.endsWith('.apk') && name.contains('arm64')) {
        chosenApk = a;
        break;
      }
    }
    chosenApk ??= assets.cast<Map<String, dynamic>?>().firstWhere(
          (a) => (a?['name'] as String? ?? '').toLowerCase().endsWith('.apk'),
          orElse: () => null,
        );

    return GitHubReleaseInfo(
      tagName: (json['tag_name'] as String? ?? '').trim(),
      title: (json['name'] as String? ?? json['tag_name'] as String? ?? '').trim(),
      body: (json['body'] as String? ?? '').trim(),
      htmlUrl: (json['html_url'] as String? ?? kShiyiReleasesUrl).trim(),
      publishedAt: DateTime.tryParse(json['published_at'] as String? ?? ''),
      apkAssetName: chosenApk?['name'] as String?,
      apkDownloadUrl: chosenApk?['browser_download_url'] as String?,
      apkSizeBytes: (chosenApk?['size'] as num?)?.toInt() ?? 0,
    );
  }
}

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  readyToInstall,
  needsPermission,
  error,
}

class AppUpdateState {
  const AppUpdateState({
    this.currentVersion = kShiyiBuildVersionName,
    this.currentBuild = kShiyiBuildVersionCode,
    this.phase = UpdatePhase.idle,
    this.latestRelease,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.downloadedApkPath,
    this.downloadedTag,
    this.statusMessage,
    this.autoCheckEnabled = true,
    this.mirrorPrefix = '',
  });

  final String currentVersion;
  final int currentBuild;
  final UpdatePhase phase;
  final GitHubReleaseInfo? latestRelease;
  final int receivedBytes;
  final int totalBytes;
  final String? downloadedApkPath;
  final String? downloadedTag;
  final String? statusMessage;
  final bool autoCheckEnabled;
  final String mirrorPrefix;

  bool get hasUpdate =>
      latestRelease != null &&
      compareSemver(latestRelease!.tagName, currentVersion) > 0;

  double? get downloadProgress {
    if (totalBytes <= 0) return null;
    return (receivedBytes / totalBytes).clamp(0.0, 1.0);
  }

  AppUpdateState copyWith({
    String? currentVersion,
    int? currentBuild,
    UpdatePhase? phase,
    GitHubReleaseInfo? latestRelease,
    int? receivedBytes,
    int? totalBytes,
    String? downloadedApkPath,
    String? downloadedTag,
    String? statusMessage,
    bool clearMessage = false,
    bool? autoCheckEnabled,
    String? mirrorPrefix,
  }) {
    return AppUpdateState(
      currentVersion: currentVersion ?? this.currentVersion,
      currentBuild: currentBuild ?? this.currentBuild,
      phase: phase ?? this.phase,
      latestRelease: latestRelease ?? this.latestRelease,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      downloadedApkPath: downloadedApkPath ?? this.downloadedApkPath,
      downloadedTag: downloadedTag ?? this.downloadedTag,
      statusMessage: clearMessage ? null : (statusMessage ?? this.statusMessage),
      autoCheckEnabled: autoCheckEnabled ?? this.autoCheckEnabled,
      mirrorPrefix: mirrorPrefix ?? this.mirrorPrefix,
    );
  }
}

class AppUpdateNotifier extends Notifier<AppUpdateState> {
  static const _kAutoCheckKey = 'shiyi_auto_check_update';
  static const _kMirrorPrefixKey = 'shiyi_github_mirror_prefix';

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: kIsWeb ? null : const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 25),
      headers: const {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'Shiyi-App',
      },
    ),
  );

  CancelToken? _downloadCancel;
  bool _startupChecked = false;

  @override
  AppUpdateState build() {
    ref.onDispose(() {
      _downloadCancel?.cancel();
      _dio.close();
    });
    Future.microtask(_loadInitialInfo);
    return const AppUpdateState();
  }

  Future<void> _loadInitialInfo() async {
    final prefs = await SharedPreferences.getInstance();
    final autoCheck = prefs.getBool(_kAutoCheckKey) ?? true;
    final mirror = prefs.getString(_kMirrorPrefixKey) ?? '';
    final installed = await PlatformAppUpdater.getInstalledVersion();

    state = state.copyWith(
      currentVersion: installed?.versionName ?? kShiyiBuildVersionName,
      currentBuild: installed?.versionCode ?? kShiyiBuildVersionCode,
      autoCheckEnabled: autoCheck,
      mirrorPrefix: mirror,
    );

    if (autoCheck && !_startupChecked && PlatformAppUpdater.isAndroidNative) {
      _startupChecked = true;
      await checkForUpdates(silent: true);
    }
  }

  Future<void> setAutoCheckEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoCheckKey, enabled);
    state = state.copyWith(autoCheckEnabled: enabled);
  }

  Future<void> setMirrorPrefix(String prefix) async {
    final cleaned = prefix.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kMirrorPrefixKey, cleaned);
    state = state.copyWith(mirrorPrefix: cleaned);
  }

  String resolveDownloadUrl(String rawUrl) {
    final mirror = state.mirrorPrefix.trim();
    if (mirror.isEmpty) return rawUrl;
    final normalized = mirror.endsWith('/') ? mirror : '$mirror/';
    return '$normalized$rawUrl';
  }

  Future<void> checkForUpdates({bool silent = false}) async {
    if (state.phase == UpdatePhase.checking ||
        state.phase == UpdatePhase.downloading) {
      return;
    }

    if (!silent) {
      state = state.copyWith(
        phase: UpdatePhase.checking,
        statusMessage: '正在从 GitHub 仓库检查最新版本…',
      );
    }

    try {
      final resp = await _dio.get<Map<String, dynamic>>(kShiyiLatestReleaseApi);
      final data = resp.data;
      if (data == null || data['tag_name'] == null) {
        if (!silent) {
          state = state.copyWith(
            phase: UpdatePhase.error,
            statusMessage: '未能解析 GitHub Release 信息',
          );
        }
        return;
      }

      final release = GitHubReleaseInfo.fromJson(data);
      final isNewer = compareSemver(release.tagName, state.currentVersion) > 0;

      if (!isNewer) {
        state = state.copyWith(
          latestRelease: release,
          phase: UpdatePhase.upToDate,
          statusMessage: '当前已是最新版本（v${state.currentVersion}）',
        );
        return;
      }

      // Check if we already downloaded this exact version earlier
      final existingPath = state.downloadedApkPath;
      if (existingPath != null &&
          state.downloadedTag == release.tagName &&
          await PlatformAppUpdater.fileExists(existingPath)) {
        state = state.copyWith(
          latestRelease: release,
          phase: UpdatePhase.readyToInstall,
          statusMessage: '已缓存 ${release.tagName} 安装包，可直接调用系统安装器安装',
        );
        return;
      }

      state = state.copyWith(
        latestRelease: release,
        phase: UpdatePhase.available,
        statusMessage: '发现新版本 ${release.tagName}',
      );
    } on DioException catch (e) {
      if (silent) return;
      final status = e.response?.statusCode;
      final msg = switch (status) {
        403 => 'GitHub API 请求频率受限（HTTP 403），请稍后再试',
        404 => '仓库暂未发布任何 Release 版本',
        _ => '检查更新失败，请检查网络连接（${e.message ?? '网络错误'}）',
      };
      state = state.copyWith(
        phase: UpdatePhase.error,
        statusMessage: msg,
      );
    } catch (e) {
      if (silent) return;
      state = state.copyWith(
        phase: UpdatePhase.error,
        statusMessage: '检查更新出错：$e',
      );
    }
  }

  Future<void> downloadAndInstall({bool forceRedownload = false}) async {
    final release = state.latestRelease;
    if (release == null ||
        release.apkDownloadUrl == null ||
        release.apkDownloadUrl!.isEmpty) {
      state = state.copyWith(
        phase: UpdatePhase.error,
        statusMessage: '当前 Release 中未找到可安装的 Android APK 文件',
      );
      return;
    }

    // Web opens download link directly
    if (!PlatformAppUpdater.isAndroidNative) {
      await PlatformAppUpdater.openExternalUrl(
        resolveDownloadUrl(release.apkDownloadUrl!),
      );
      return;
    }

    // Reuse already-downloaded APK if present and not forcing re-download
    if (!forceRedownload &&
        state.downloadedApkPath != null &&
        state.downloadedTag == release.tagName &&
        await PlatformAppUpdater.fileExists(state.downloadedApkPath!)) {
      await installDownloadedApk();
      return;
    }

    _downloadCancel?.cancel();
    _downloadCancel = CancelToken();

    final downloadUrl = resolveDownloadUrl(release.apkDownloadUrl!);
    final filename = release.apkAssetName ?? 'shiyi-${release.tagName}.apk';

    state = state.copyWith(
      phase: UpdatePhase.downloading,
      receivedBytes: 0,
      totalBytes: release.apkSizeBytes,
      statusMessage: '正在下载 $filename…',
    );

    try {
      final localPath = await PlatformAppUpdater.downloadApk(
        dio: _dio,
        url: downloadUrl,
        filename: filename,
        expectedBytes: release.apkSizeBytes,
        cancelToken: _downloadCancel!,
        onProgress: (received, total) {
          state = state.copyWith(
            receivedBytes: received,
            totalBytes: total > 0 ? total : release.apkSizeBytes,
          );
        },
      );

      state = state.copyWith(
        phase: UpdatePhase.readyToInstall,
        downloadedApkPath: localPath,
        downloadedTag: release.tagName,
        receivedBytes: release.apkSizeBytes > 0 ? release.apkSizeBytes : state.receivedBytes,
        statusMessage: '下载完成，正在调用系统安装包管理器…',
      );

      await installDownloadedApk();
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        state = state.copyWith(
          phase: UpdatePhase.available,
          receivedBytes: 0,
          statusMessage: '已取消下载',
        );
        return;
      }
      state = state.copyWith(
        phase: UpdatePhase.error,
        statusMessage: '安装包下载失败（${e.message ?? '网络中断'}），若国内直连较慢可在下方配置镜像前缀',
      );
    } catch (e) {
      state = state.copyWith(
        phase: UpdatePhase.error,
        statusMessage: '$e',
      );
    } finally {
      _downloadCancel = null;
    }
  }

  void cancelDownload() {
    _downloadCancel?.cancel('user_cancelled');
  }

  Future<void> installDownloadedApk() async {
    final path = state.downloadedApkPath;
    if (path == null || !await PlatformAppUpdater.fileExists(path)) {
      state = state.copyWith(
        phase: UpdatePhase.available,
        statusMessage: '本地安装包缓存已失效，请重新下载',
      );
      return;
    }

    try {
      final outcome = await PlatformAppUpdater.installApk(path);
      switch (outcome) {
        case ApkInstallOutcome.launched:
          state = state.copyWith(
            phase: UpdatePhase.readyToInstall,
            statusMessage: '已拉起系统安装包管理器，请在系统弹窗中确认更新',
          );
        case ApkInstallOutcome.needsPermission:
          state = state.copyWith(
            phase: UpdatePhase.needsPermission,
            statusMessage: '请在打开的系统设置中允许「拾遗」安装未知应用，返回后点击「立即安装」即可（无需重新下载）',
          );
        case ApkInstallOutcome.unsupported:
          state = state.copyWith(
            phase: UpdatePhase.error,
            statusMessage: '当前平台不支持直接调用 Android 安装器',
          );
      }
    } catch (e) {
      state = state.copyWith(
        phase: UpdatePhase.error,
        statusMessage: '拉起系统安装器失败：$e',
      );
    }
  }

  Future<bool> openUrl(String url) => PlatformAppUpdater.openExternalUrl(url);
}

final appUpdateProvider =
    NotifierProvider<AppUpdateNotifier, AppUpdateState>(AppUpdateNotifier.new);
