import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/presentation/auth_screen.dart';
import '../features/auth/presentation/security_settings_screen.dart';
import '../features/auth/providers/auth_provider.dart';
import '../features/cards/presentation/review_screen.dart';
import '../features/exams/presentation/crop_workbench_screen.dart';
import '../features/settings/presentation/about_update_screen.dart';
import '../features/settings/presentation/ai_settings_screen.dart';
import '../features/settings/presentation/appearance_settings_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/workspace/presentation/cards_page.dart';
import '../features/workspace/presentation/exams_page.dart';
import '../features/workspace/presentation/notes_page.dart';
import '../features/workspace/presentation/today_page.dart';
import 'app_scaffold.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = ValueNotifier<int>(0);
  ref.onDispose(refreshNotifier.dispose);

  ref.listen<AuthState>(authProvider, (_, _) {
    refreshNotifier.value++;
  });

  return GoRouter(
    initialLocation: '/today',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final onAuthRoute = state.matchedLocation == '/auth';

      if (auth.status == AuthStatus.initializing) {
        return null;
      }
      if (!auth.canAccessApp && !onAuthRoute) {
        return '/auth';
      }
      if (auth.canAccessApp && onAuthRoute) {
        return '/today';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/auth',
        builder: (context, state) => const AuthScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            ShiyiAppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/today',
                builder: (context, state) => const TodayPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/cards',
                builder: (context, state) => const CardsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/exams',
                builder: (context, state) => const ExamsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/notes',
                builder: (context, state) => const NotesPage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/cards/review',
        builder: (context, state) => ReviewScreen(
          deckId: state.uri.queryParameters['deckId'],
          deckName: state.uri.queryParameters['deckName'],
          practiceMode: state.uri.queryParameters['practice'] == 'true',
          startCardId: state.uri.queryParameters['cardId'],
        ),
      ),
      GoRoute(
        path: '/exams/crop/:paperId',
        builder: (context, state) => CropWorkbenchScreen(
          paperId: state.pathParameters['paperId'] ?? '',
        ),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/settings/ai',
        builder: (context, state) => const AiSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/appearance',
        builder: (context, state) => const AppearanceSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/security',
        builder: (context, state) => const SecuritySettingsScreen(),
      ),
      GoRoute(
        path: '/settings/about',
        builder: (context, state) => const AboutUpdateScreen(),
      ),
    ],
  );
});
