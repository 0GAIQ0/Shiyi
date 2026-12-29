import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/router.dart';
import 'core/theme/shiyi_theme.dart';
import 'core/theme/theme_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: ShiyiApp()));
}

class ShiyiApp extends ConsumerWidget {
  const ShiyiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(themeControllerProvider);
    final router = ref.watch(routerProvider);

    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        return MaterialApp.router(
          title: '拾遗 Shiyi',
          debugShowCheckedModeBanner: false,
          themeMode: themeState.config.brightnessMode.themeMode,
          theme: buildShiyiTheme(
            config: themeState.config,
            brightness: Brightness.light,
            dynamicScheme: lightDynamic,
          ),
          darkTheme: buildShiyiTheme(
            config: themeState.config,
            brightness: Brightness.dark,
            dynamicScheme: darkDynamic,
          ),
          routerConfig: router,
        );
      },
    );
  }
}
