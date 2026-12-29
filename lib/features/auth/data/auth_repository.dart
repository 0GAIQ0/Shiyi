import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/theme_models.dart';
import '../models/auth_models.dart';

class AuthRepository {
  const AuthRepository(this._client);

  final ShiyiApiClient _client;

  Future<bool> checkHealth() async {
    try {
      final resp = await _client.dio.get<Map<String, dynamic>>(
        '/health',
        options: Options(extra: const {'skipAuth': true}),
      );
      return resp.statusCode == 200 && resp.data?['status'] == 'ok';
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<BootstrapStatus> getBootstrapStatus() async {
    try {
      final resp = await _client.dio.get<Map<String, dynamic>>(
        '/auth/bootstrap-status',
        options: Options(extra: const {'skipAuth': true}),
      );
      return BootstrapStatus.fromJson(resp.data ?? const {});
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<AuthLoginResult> register({
    required String username,
    required String password,
    String? displayName,
    String? inviteCode,
    required String deviceName,
    required String platform,
  }) async {
    try {
      final resp = await _client.dio.post<Map<String, dynamic>>(
        '/auth/register',
        data: {
          'username': username,
          'password': password,
          if (displayName != null && displayName.trim().isNotEmpty)
            'display_name': displayName.trim(),
          if (inviteCode != null && inviteCode.trim().isNotEmpty)
            'invite_code': inviteCode.trim(),
          'device_name': deviceName,
          'platform': platform,
        },
        options: Options(extra: const {'skipAuth': true}),
      );
      return AuthLoginResult.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<AuthLoginResult> login({
    required String username,
    required String password,
    required String deviceName,
    required String platform,
  }) async {
    try {
      final resp = await _client.dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {
          'username': username,
          'password': password,
          'device_name': deviceName,
          'platform': platform,
        },
        options: Options(extra: const {'skipAuth': true}),
      );
      return AuthLoginResult.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<AuthLoginResult> verifyMfaLogin({
    required String challengeToken,
    String? totpCode,
    String? recoveryCode,
  }) async {
    try {
      final resp = await _client.dio.post<Map<String, dynamic>>(
        '/auth/login/mfa',
        data: {
          'mfa_challenge_token': challengeToken,
          if (totpCode != null && totpCode.trim().isNotEmpty)
            'totp_code': totpCode.trim(),
          if (recoveryCode != null && recoveryCode.trim().isNotEmpty)
            'recovery_code': recoveryCode.trim(),
        },
        options: Options(extra: const {'skipAuth': true}),
      );
      return AuthLoginResult.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<void> logout() async {
    try {
      await _client.dio.post<void>('/auth/logout');
    } catch (_) {
      // Clear local session regardless of network reachability
    }
  }

  Future<UserProfile> getMe() async {
    try {
      final resp = await _client.dio.get<Map<String, dynamic>>('/users/me');
      return UserProfile.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<ShiyiThemeConfig> patchTheme(ShiyiThemeConfig config) async {
    try {
      final resp = await _client.dio.patch<Map<String, dynamic>>(
        '/users/me/theme',
        data: config.toJson(),
      );
      return ShiyiThemeConfig.fromJson(resp.data ?? config.toJson());
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<TotpSetupData> setupTotp() async {
    try {
      final resp = await _client.dio.post<Map<String, dynamic>>('/auth/totp/setup');
      return TotpSetupData.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<List<String>> confirmTotp(String totpCode) async {
    try {
      final resp = await _client.dio.post<Map<String, dynamic>>(
        '/auth/totp/confirm',
        data: {'totp_code': totpCode.trim()},
      );
      final raw = resp.data?['recovery_codes'] as List<dynamic>? ?? const [];
      return raw.map((e) => e.toString()).toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<void> disableTotp({
    required String password,
    String? totpCode,
    String? recoveryCode,
  }) async {
    try {
      await _client.dio.post<void>(
        '/auth/totp/disable',
        data: {
          'password': password,
          if (totpCode != null && totpCode.trim().isNotEmpty)
            'totp_code': totpCode.trim(),
          if (recoveryCode != null && recoveryCode.trim().isNotEmpty)
            'recovery_code': recoveryCode.trim(),
        },
      );
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<List<String>> regenerateRecoveryCodes({
    required String password,
    required String totpCode,
  }) async {
    try {
      final resp = await _client.dio.post<Map<String, dynamic>>(
        '/auth/totp/recovery-codes/regenerate',
        data: {'password': password, 'totp_code': totpCode.trim()},
      );
      final raw = resp.data?['recovery_codes'] as List<dynamic>? ?? const [];
      return raw.map((e) => e.toString()).toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    bool revokeOtherSessions = true,
  }) async {
    try {
      await _client.dio.post<void>(
        '/auth/password/change',
        data: {
          'current_password': currentPassword,
          'new_password': newPassword,
          'revoke_other_sessions': revokeOtherSessions,
        },
      );
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<void> resetPasswordSelf({
    required String username,
    required String totpCode,
    required String recoveryCode,
    required String newPassword,
  }) async {
    try {
      await _client.dio.post<void>(
        '/auth/password/reset-self',
        data: {
          'username': username.trim(),
          'totp_code': totpCode.trim(),
          'recovery_code': recoveryCode.trim(),
          'new_password': newPassword,
        },
        options: Options(extra: const {'skipAuth': true}),
      );
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<void> resetPasswordWithToken({
    required String username,
    required String resetToken,
    required String newPassword,
  }) async {
    try {
      await _client.dio.post<void>(
        '/auth/password/reset-with-token',
        data: {
          'username': username.trim(),
          'reset_token': resetToken.trim(),
          'new_password': newPassword,
        },
        options: Options(extra: const {'skipAuth': true}),
      );
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<List<SessionInfo>> listSessions() async {
    try {
      final resp = await _client.dio.get<List<dynamic>>('/sessions');
      return (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SessionInfo.fromJson)
          .toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<void> revokeSession(String sessionId) async {
    try {
      await _client.dio.delete<void>('/sessions/$sessionId');
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<void> revokeOtherSessions() async {
    try {
      await _client.dio.post<void>('/sessions/revoke-others');
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<List<InviteCodeInfo>> listInvites() async {
    try {
      final resp = await _client.dio.get<List<dynamic>>('/admin/invites');
      return (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(InviteCodeInfo.fromJson)
          .toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<InviteCodeInfo> createInvite({
    String note = '',
    int maxUses = 1,
    int expiresInHours = 72,
  }) async {
    try {
      final resp = await _client.dio.post<Map<String, dynamic>>(
        '/admin/invites',
        data: {
          'note': note,
          'max_uses': maxUses,
          'expires_in_hours': expiresInHours,
        },
      );
      return InviteCodeInfo.fromJson(resp.data!);
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<void> revokeInvite(String inviteId) async {
    try {
      await _client.dio.delete<void>('/admin/invites/$inviteId');
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<List<AdminUserSummary>> listUsers() async {
    try {
      final resp = await _client.dio.get<List<dynamic>>('/admin/users');
      return (resp.data ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AdminUserSummary.fromJson)
          .toList();
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }

  Future<String> issueResetToken(String userId) async {
    try {
      final resp = await _client.dio.post<Map<String, dynamic>>(
        '/admin/users/$userId/reset-token',
      );
      return resp.data!['reset_token'] as String;
    } catch (e) {
      throw ShiyiApiClient.mapDioError(e);
    }
  }
}
