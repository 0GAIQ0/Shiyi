import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/providers/auth_provider.dart';
import '../network/token_storage.dart';
import 'theme_models.dart';

@immutable
class ThemeControllerState {
  const ThemeControllerState({
    this.config = const ShiyiThemeConfig(),
    this.wallpaperBytes,
    this.isSyncing = false,
  });

  final ShiyiThemeConfig config;
  final Uint8List? wallpaperBytes;
  final bool isSyncing;

  ThemeControllerState copyWith({
    ShiyiThemeConfig? config,
    Uint8List? wallpaperBytes,
    bool clearWallpaperBytes = false,
    bool? isSyncing,
  }) {
    return ThemeControllerState(
      config: config ?? this.config,
      wallpaperBytes: clearWallpaperBytes
          ? null
          : (wallpaperBytes ?? this.wallpaperBytes),
      isSyncing: isSyncing ?? this.isSyncing,
    );
  }
}

final themeControllerProvider =
    NotifierProvider<ThemeController, ThemeControllerState>(
  ThemeController.new,
);

class ThemeController extends Notifier<ThemeControllerState> {
  Timer? _syncTimer;

  @override
  ThemeControllerState build() {
    ref.onDispose(() => _syncTimer?.cancel());
    Future.microtask(_loadLocalCache);
    return const ThemeControllerState();
  }

  LocalStorageService get _storage => ref.read(localStorageProvider);

  Future<void> _loadLocalCache() async {
    final cachedJson = await _storage.getCachedThemeJson();
    final wallpaper = await _storage.getLocalWallpaperBytes();
    state = state.copyWith(
      config: cachedJson != null
          ? ShiyiThemeConfig.fromJson(cachedJson)
          : state.config,
      wallpaperBytes: wallpaper,
    );
  }

  void applyCloudTheme(ShiyiThemeConfig cloudConfig) {
    state = state.copyWith(config: cloudConfig);
    unawaited(_storage.saveCachedThemeJson(cloudConfig.toJson()));
  }

  void updateConfig(
    ShiyiThemeConfig Function(ShiyiThemeConfig current) transform,
  ) {
    final next = transform(state.config);
    state = state.copyWith(config: next);
    unawaited(_storage.saveCachedThemeJson(next.toJson()));
    _scheduleCloudSync(next);
  }

  Future<void> setLocalWallpaper(Uint8List bytes) async {
    await _storage.saveLocalWallpaperBytes(bytes);
    final next = state.config.copyWith(wallpaperEnabled: true);
    state = state.copyWith(config: next, wallpaperBytes: bytes);
    unawaited(_storage.saveCachedThemeJson(next.toJson()));
    _scheduleCloudSync(next);
  }

  Future<void> clearLocalWallpaper() async {
    await _storage.saveLocalWallpaperBytes(null);
    final next = state.config.copyWith(
      wallpaperEnabled: false,
      clearWallpaperAssetId: true,
    );
    state = state.copyWith(config: next, clearWallpaperBytes: true);
    unawaited(_storage.saveCachedThemeJson(next.toJson()));
    _scheduleCloudSync(next);
  }

  void _scheduleCloudSync(ShiyiThemeConfig config) {
    _syncTimer?.cancel();
    if (ref.read(authProvider).status != AuthStatus.authenticated) return;

    _syncTimer = Timer(const Duration(milliseconds: 500), () async {
      state = state.copyWith(isSyncing: true);
      try {
        await ref.read(authRepositoryProvider).patchTheme(config);
      } catch (_) {
        // Keep local preference even when offline; will sync on next change.
      } finally {
        state = state.copyWith(isSyncing: false);
      }
    });
  }
}
