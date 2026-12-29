import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/token_storage.dart';
import '../../../core/theme/theme_controller.dart';
import '../data/auth_repository.dart';
import '../models/auth_models.dart';

final localStorageProvider = Provider<LocalStorageService>(
  (ref) => LocalStorageService(),
);

final apiClientProvider = Provider<ShiyiApiClient>((ref) {
  final storage = ref.watch(localStorageProvider);
  return ShiyiApiClient(
    storage: storage,
    onSessionExpired: () {
      ref.read(authProvider.notifier).handleSessionExpired();
    },
  );
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(apiClientProvider));
});

enum AuthStatus {
  initializing,
  unauthenticated,
  mfaRequired,
  authenticated,
  previewMode,
}

@immutable
class AuthState {
  const AuthState({
    this.status = AuthStatus.initializing,
    this.user,
    this.serverUrl = '',
    this.mfaChallengeToken,
    this.pendingUsername,
    this.errorMessage,
    this.isBusy = false,
  });

  final AuthStatus status;
  final UserProfile? user;
  final String serverUrl;
  final String? mfaChallengeToken;
  final String? pendingUsername;
  final String? errorMessage;
  final bool isBusy;

  bool get canAccessApp =>
      status == AuthStatus.authenticated || status == AuthStatus.previewMode;
  bool get isPreviewMode => status == AuthStatus.previewMode;

  AuthState copyWith({
    AuthStatus? status,
    UserProfile? user,
    bool clearUser = false,
    String? serverUrl,
    String? mfaChallengeToken,
    bool clearMfa = false,
    String? pendingUsername,
    String? errorMessage,
    bool clearError = false,
    bool? isBusy,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      serverUrl: serverUrl ?? this.serverUrl,
      mfaChallengeToken: clearMfa
          ? null
          : (mfaChallengeToken ?? this.mfaChallengeToken),
      pendingUsername: clearMfa
          ? null
          : (pendingUsername ?? this.pendingUsername),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isBusy: isBusy ?? this.isBusy,
    );
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future.microtask(_restoreSession);
    return const AuthState(status: AuthStatus.initializing);
  }

  LocalStorageService get _storage => ref.read(localStorageProvider);
  AuthRepository get _repo => ref.read(authRepositoryProvider);

  String _detectPlatformTag() {
    if (kIsWeb) return 'web';
    return defaultTargetPlatform == TargetPlatform.android
        ? 'android'
        : defaultTargetPlatform.name;
  }

  String _detectDeviceName() {
    if (kIsWeb) return 'Web 浏览器';
    return defaultTargetPlatform == TargetPlatform.android
        ? 'Android 设备'
        : defaultTargetPlatform.name;
  }

  Future<void> _restoreSession() async {
    final url = await _storage.getServerUrl();
    final token = await _storage.getAccessToken();
    if (token == null || token.isEmpty) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        serverUrl: url,
      );
      return;
    }

    try {
      final profile = await _repo.getMe();
      ref
          .read(themeControllerProvider.notifier)
          .applyCloudTheme(profile.themeConfig);
      state = AuthState(
        status: AuthStatus.authenticated,
        user: profile,
        serverUrl: url,
      );
    } catch (_) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        serverUrl: url,
      );
    }
  }

  Future<void> setServerUrl(String url) async {
    final cleaned = LocalStorageService.normalizeServerUrl(url);
    await _storage.setServerUrl(cleaned);
    state = state.copyWith(serverUrl: cleaned, clearError: true);
  }

  void enterLocalPreviewMode() {
    final previewUser = UserProfile(
      id: 'preview-local',
      username: 'preview',
      displayName: '拾遗体验用户（本地预览）',
      role: 'admin',
      totpEnabled: false,
      recoveryCodesRemaining: 0,
      themeConfig: ref.read(themeControllerProvider).config,
      createdAt: DateTime.now(),
    );
    state = state.copyWith(
      status: AuthStatus.previewMode,
      user: previewUser,
      clearError: true,
      clearMfa: true,
    );
  }

  Future<bool> register({
    required String username,
    required String password,
    String? displayName,
    String? inviteCode,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final res = await _repo.register(
        username: username.trim(),
        password: password,
        displayName: displayName,
        inviteCode: inviteCode,
        deviceName: _detectDeviceName(),
        platform: _detectPlatformTag(),
      );
      await _applyLoginResult(res, username: username.trim());
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> login({
    required String username,
    required String password,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final res = await _repo.login(
        username: username.trim(),
        password: password,
        deviceName: _detectDeviceName(),
        platform: _detectPlatformTag(),
      );
      await _applyLoginResult(res, username: username.trim());
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> submitMfa({String? totpCode, String? recoveryCode}) async {
    final challenge = state.mfaChallengeToken;
    if (challenge == null) return false;
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final res = await _repo.verifyMfaLogin(
        challengeToken: challenge,
        totpCode: totpCode,
        recoveryCode: recoveryCode,
      );
      await _applyLoginResult(res, username: state.pendingUsername ?? '');
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: e.toString());
      return false;
    }
  }

  void cancelMfa() {
    state = state.copyWith(
      status: AuthStatus.unauthenticated,
      clearMfa: true,
      clearError: true,
    );
  }

  Future<void> _applyLoginResult(
    AuthLoginResult res, {
    required String username,
  }) async {
    if (res.mfaRequired && res.mfaChallengeToken != null) {
      state = state.copyWith(
        status: AuthStatus.mfaRequired,
        mfaChallengeToken: res.mfaChallengeToken,
        pendingUsername: username,
        isBusy: false,
        clearError: true,
      );
      return;
    }

    if (res.accessToken != null &&
        res.refreshToken != null &&
        res.sessionId != null &&
        res.user != null) {
      await _storage.saveTokens(
        accessToken: res.accessToken!,
        refreshToken: res.refreshToken!,
        sessionId: res.sessionId!,
      );
      ref
          .read(themeControllerProvider.notifier)
          .applyCloudTheme(res.user!.themeConfig);
      state = state.copyWith(
        status: AuthStatus.authenticated,
        user: res.user,
        isBusy: false,
        clearMfa: true,
        clearError: true,
      );
    } else {
      state = state.copyWith(
        isBusy: false,
        errorMessage: '服务器返回的登录凭证不完整',
      );
    }
  }

  Future<void> refreshProfile() async {
    if (state.status != AuthStatus.authenticated) return;
    try {
      final profile = await _repo.getMe();
      state = state.copyWith(user: profile);
    } catch (_) {}
  }

  Future<void> logout() async {
    if (state.status == AuthStatus.authenticated) {
      await _repo.logout();
    }
    await _storage.clearTokens();
    state = AuthState(
      status: AuthStatus.unauthenticated,
      serverUrl: state.serverUrl,
    );
  }

  void handleSessionExpired() {
    if (state.status == AuthStatus.authenticated) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        serverUrl: state.serverUrl,
        errorMessage: '登录状态已失效，请重新登录',
      );
    }
  }
}
