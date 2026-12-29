import '../../../core/theme/theme_models.dart';

class BootstrapStatus {
  const BootstrapStatus({
    required this.needsBootstrap,
    required this.bootstrapCodeRequired,
  });

  final bool needsBootstrap;
  final bool bootstrapCodeRequired;

  factory BootstrapStatus.fromJson(Map<String, dynamic> json) {
    return BootstrapStatus(
      needsBootstrap: (json['needs_bootstrap'] as bool?) ?? false,
      bootstrapCodeRequired: (json['bootstrap_code_required'] as bool?) ?? false,
    );
  }
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.totpEnabled,
    required this.recoveryCodesRemaining,
    required this.themeConfig,
    required this.createdAt,
  });

  final String id;
  final String username;
  final String displayName;
  final String role;
  final bool totpEnabled;
  final int recoveryCodesRemaining;
  final ShiyiThemeConfig themeConfig;
  final DateTime createdAt;

  bool get isAdmin => role == 'admin';

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      username: json['username'] as String,
      displayName: (json['display_name'] as String?) ?? (json['username'] as String),
      role: (json['role'] as String?) ?? 'member',
      totpEnabled: (json['totp_enabled'] as bool?) ?? false,
      recoveryCodesRemaining: (json['recovery_codes_remaining'] as int?) ?? 0,
      themeConfig: ShiyiThemeConfig.fromJson(
        (json['theme_config'] as Map<String, dynamic>?) ?? const {},
      ),
      createdAt: DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}

class AuthLoginResult {
  const AuthLoginResult({
    required this.mfaRequired,
    this.accessToken,
    this.refreshToken,
    this.sessionId,
    this.mfaChallengeToken,
    this.user,
  });

  final bool mfaRequired;
  final String? accessToken;
  final String? refreshToken;
  final String? sessionId;
  final String? mfaChallengeToken;
  final UserProfile? user;

  factory AuthLoginResult.fromJson(Map<String, dynamic> json) {
    return AuthLoginResult(
      mfaRequired: (json['mfa_required'] as bool?) ?? false,
      accessToken: json['access_token'] as String?,
      refreshToken: json['refresh_token'] as String?,
      sessionId: json['session_id'] as String?,
      mfaChallengeToken: json['mfa_challenge_token'] as String?,
      user: json['user'] is Map<String, dynamic>
          ? UserProfile.fromJson(json['user'] as Map<String, dynamic>)
          : null,
    );
  }
}

class TotpSetupData {
  const TotpSetupData({
    required this.secret,
    required this.otpauthUri,
    required this.issuer,
    required this.accountName,
  });

  final String secret;
  final String otpauthUri;
  final String issuer;
  final String accountName;

  factory TotpSetupData.fromJson(Map<String, dynamic> json) {
    return TotpSetupData(
      secret: json['secret'] as String,
      otpauthUri: json['otpauth_uri'] as String,
      issuer: json['issuer'] as String,
      accountName: json['account_name'] as String,
    );
  }
}

class SessionInfo {
  const SessionInfo({
    required this.id,
    required this.deviceName,
    required this.platform,
    required this.ipAddress,
    required this.isCurrent,
    required this.createdAt,
    required this.lastSeenAt,
  });

  final String id;
  final String deviceName;
  final String platform;
  final String ipAddress;
  final bool isCurrent;
  final DateTime createdAt;
  final DateTime lastSeenAt;

  factory SessionInfo.fromJson(Map<String, dynamic> json) {
    return SessionInfo(
      id: json['id'] as String,
      deviceName: (json['device_name'] as String?) ?? 'Unknown',
      platform: (json['platform'] as String?) ?? 'android',
      ipAddress: (json['ip_address'] as String?) ?? '',
      isCurrent: (json['is_current'] as bool?) ?? false,
      createdAt: DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
      lastSeenAt: DateTime.tryParse((json['last_seen_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}

class InviteCodeInfo {
  const InviteCodeInfo({
    required this.id,
    required this.code,
    required this.note,
    required this.maxUses,
    required this.usedCount,
    required this.isRevoked,
    this.expiresAt,
  });

  final String id;
  final String code;
  final String note;
  final int maxUses;
  final int usedCount;
  final bool isRevoked;
  final DateTime? expiresAt;

  factory InviteCodeInfo.fromJson(Map<String, dynamic> json) {
    return InviteCodeInfo(
      id: json['id'] as String,
      code: json['code'] as String,
      note: (json['note'] as String?) ?? '',
      maxUses: (json['max_uses'] as int?) ?? 1,
      usedCount: (json['used_count'] as int?) ?? 0,
      isRevoked: (json['is_revoked'] as bool?) ?? false,
      expiresAt: json['expires_at'] is String
          ? DateTime.tryParse(json['expires_at'] as String)
          : null,
    );
  }
}

class AdminUserSummary {
  const AdminUserSummary({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.totpEnabled,
  });

  final String id;
  final String username;
  final String displayName;
  final String role;
  final bool totpEnabled;

  factory AdminUserSummary.fromJson(Map<String, dynamic> json) {
    return AdminUserSummary(
      id: json['id'] as String,
      username: json['username'] as String,
      displayName: (json['display_name'] as String?) ?? '',
      role: (json['role'] as String?) ?? 'member',
      totpEnabled: (json['totp_enabled'] as bool?) ?? false,
    );
  }
}
