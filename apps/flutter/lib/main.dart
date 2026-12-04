import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoIcons, CupertinoTabBar;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'bench.dart';
import 'detail.dart';
import 'feed.dart';
import 'lab.dart';
import 'theme.dart';

final GlobalKey<NavigatorState> _rootKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);

final GoRouter _router = GoRouter(
  navigatorKey: _rootKey,
  initialLocation: '/feed',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => TabShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/feed',
              builder: (context, state) => const FeedScreen(),
              routes: [
                GoRoute(
                  path: 'photo/:id',
                  parentNavigatorKey: _rootKey,
                  pageBuilder: (context, state) => CustomTransitionPage<void>(
                    key: state.pageKey,
                    opaque: false,
                    child: DetailScreen(
                      photoId: int.parse(state.pathParameters['id']!),
                    ),
                    transitionsBuilder: (
                      context,
                      animation,
                      secondary,
                      child,
                    ) => FadeTransition(opacity: animation, child: child),
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/lab',
              builder: (context, state) => const LabScreen(),
            ),
          ],
        ),
      ],
    ),
  ],
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LaunchConfig.load();
  // Memory cache limit for decoded images (cached_network_image uses Flutter's ImageCache).
  PaintingBinding.instance.imageCache.maximumSizeBytes = 50 * 1024 * 1024;
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const ProviderScope(child: LensApp()));
}

class LensApp extends StatelessWidget {
  const LensApp({super.key});

  @override
  Widget build(BuildContext context) {
    final config = LaunchConfig.current;
    return MaterialApp.router(
      title: 'Lens Flutter',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ThemeMode.system,
      routerConfig: _router,
      builder: (context, child) {
        final padding = MediaQuery.paddingOf(context);
        return Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              child ?? const SizedBox.shrink(),
              if (config.overlay)
                Positioned(
                  left: 8,
                  bottom: padding.bottom + 56,
                  child: const DebugOverlay(),
                ),
              if (config.bench)
                Positioned(
                  top: padding.top,
                  left: padding.left,
                  child: const BenchStatus(),
                ),
            ],
          ),
        );
      },
    );
  }
}

class TabShell extends StatelessWidget {
  const TabShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static List<BottomNavigationBarItem> items() => [
    BottomNavigationBarItem(
      icon: Semantics(
        identifier: 'tab_feed',
        label: 'Feed',
        child: const Icon(CupertinoIcons.photo_on_rectangle),
      ),
      label: 'Feed',
    ),
    BottomNavigationBarItem(
      icon: Semantics(
        identifier: 'tab_lab',
        label: 'Lab',
        child: const Icon(CupertinoIcons.lab_flask),
      ),
      label: 'Lab',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = LensColors.of(context);
    return Scaffold(
      body: shell,
      // Like the native iOS tab bar, labels do not grow with Dynamic Type.
      bottomNavigationBar: MediaQuery.withNoTextScaling(
        child: CupertinoTabBar(
          currentIndex: shell.currentIndex,
          activeColor: colors.accent,
          inactiveColor: colors.textSecondary,
          backgroundColor: colors.background.withValues(alpha: 0.94),
          onTap: (i) =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
          items: items(),
        ),
      ),
    );
  }
}
