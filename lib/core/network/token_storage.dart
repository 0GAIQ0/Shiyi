import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists auth tokens securely (Android Keystore via flutter_secure_storage)
/// and non-sensitive settings (server URL, cached theme JSON, local wallpaper)
/// in SharedPreferences across Android & Web.
class LocalStorageService {
  static const _kAccessToken = 'shiyi_access_token';
  static const _kRefreshToken = 'shiyi_refresh_token';
  static const _kSessionId = 'shiyi_session_id';
  static const _kServerUrl = 'shiyi_server_url';
  static const _kThemeJson = 'shiyi_theme_config_json';
  static const _kWallpaperB64 = 'shiyi_wallpaper_bytes_b64';

  final FlutterSecureStorage _secure = const FlutterSecureStorage(
    aOptions: AndroidOptions(),
  );

  static String normalizeServerUrl(String raw) {
    var cleaned = raw.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) return '';
    if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(cleaned)) {
      final lower = cleaned.toLowerCase();
      final isLocal = lower.startsWith('localhost') ||
          lower.startsWith('127.') ||
          lower.startsWith('10.') ||
          lower.startsWith('192.168.');
      cleaned = '${isLocal ? 'http' : 'https'}://$cleaned';
    }
    return cleaned;
  }

  Future<String> getServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kServerUrl)?.trim();
    if (saved != null && saved.isNotEmpty) return normalizeServerUrl(saved);
    if (kIsWeb) {
      return Uri.base.origin;
    }
    // Android emulator default localhost bridge; user can change to their HTTPS domain anytime.
    return 'http://10.0.2.2:8088';
  }

  Future<void> setServerUrl(String url) async {
    final cleaned = normalizeServerUrl(url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServerUrl, cleaned);
  }

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    required String sessionId,
  }) async {
    await _secure.write(key: _kAccessToken, value: accessToken);
    await _secure.write(key: _kRefreshToken, value: refreshToken);
    await _secure.write(key: _kSessionId, value: sessionId);
  }

  Future<String?> getAccessToken() => _secure.read(key: _kAccessToken);
  Future<String?> getRefreshToken() => _secure.read(key: _kRefreshToken);
  Future<String?> getSessionId() => _secure.read(key: _kSessionId);

  Future<void> clearTokens() async {
    await _secure.delete(key: _kAccessToken);
    await _secure.delete(key: _kRefreshToken);
    await _secure.delete(key: _kSessionId);
  }

  Future<Map<String, dynamic>?> getCachedThemeJson() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kThemeJson);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> saveCachedThemeJson(Map<String, dynamic> json) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kThemeJson, jsonEncode(json));
  }

  Future<Uint8List?> getLocalWallpaperBytes() async {
    final prefs = await SharedPreferences.getInstance();
    final b64 = prefs.getString(_kWallpaperB64);
    if (b64 == null || b64.isEmpty) return null;
    try {
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLocalWallpaperBytes(Uint8List? bytes) async {
    final prefs = await SharedPreferences.getInstance();
    if (bytes == null || bytes.isEmpty) {
      await prefs.remove(_kWallpaperB64);
    } else {
      await prefs.setString(_kWallpaperB64, base64Encode(bytes));
    }
  }
}
