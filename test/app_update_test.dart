import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shiyi_app/features/settings/presentation/about_update_screen.dart';
import 'package:shiyi_app/features/settings/providers/app_update_provider.dart';

void main() {
  test('compareSemver handles v-prefix, multi-digit minor/patch, and suffixes', () {
    expect(compareSemver('v0.1.3', '0.1.2'), greaterThan(0));
    expect(compareSemver('v0.1.10', '0.1.9'), greaterThan(0));
    expect(compareSemver('v0.2.0', '0.1.99'), greaterThan(0));
    expect(compareSemver('v0.1.3', '0.1.3'), equals(0));
    expect(compareSemver('0.1.2', 'v0.1.3'), lessThan(0));
    expect(compareSemver('v1.0.0-beta.1', '0.9.9'), greaterThan(0));
  });

  test('GitHubReleaseInfo prefers arm64-v8a APK asset', () {
    final info = GitHubReleaseInfo.fromJson({
      'tag_name': 'v0.2.0',
      'name': '拾遗 v0.2.0',
      'body': '- 修复与更新',
      'html_url': 'https://github.com/0GAIQ0/Shiyi/releases/tag/v0.2.0',
      'assets': [
        {
          'name': 'shiyi-v0.2.0-armeabi-v7a.apk',
          'browser_download_url': 'https://example.com/v7a.apk',
          'size': 18000000,
        },
        {
          'name': 'shiyi-v0.2.0-arm64-v8a.apk',
          'browser_download_url': 'https://example.com/arm64.apk',
          'size': 21000000,
        },
      ],
    });

    expect(info.tagName, 'v0.2.0');
    expect(info.apkAssetName, 'shiyi-v0.2.0-arm64-v8a.apk');
    expect(info.apkDownloadUrl, 'https://example.com/arm64.apk');
    expect(info.apkSizeBytes, 21000000);
  });

  testWidgets('AboutUpdateScreen renders version, GitHub link, and update controls',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: AboutUpdateScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('关于与检查更新'), findsOneWidget);
    expect(find.text('拾遗 Shiyi'), findsOneWidget);
    expect(find.textContaining('v$kShiyiBuildVersionName'), findsOneWidget);
    expect(find.text('检查更新'), findsOneWidget);
    expect(find.text(kShiyiRepoUrl), findsOneWidget);
  });
}
