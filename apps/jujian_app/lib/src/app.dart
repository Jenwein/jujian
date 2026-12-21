import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'pages/compare.dart';
import 'pages/detail.dart';
import 'pages/library.dart';
import 'pages/needs.dart';
import 'pages/search.dart';
import 'pages/settings.dart';
import 'services.dart';
import 'strings/common.dart';

GoRouter _buildRouter() => GoRouter(
  initialLocation: '/library',
  routes: [
    ShellRoute(
      builder: (context, state, child) =>
          _Shell(location: state.uri.path, child: child),
      routes: [
        GoRoute(
          path: '/needs',
          pageBuilder: (_, _) => const NoTransitionPage(child: NeedsPage()),
        ),
        GoRoute(
          path: '/library',
          pageBuilder: (_, _) => const NoTransitionPage(child: LibraryPage()),
          routes: [
            GoRoute(
              path: ':id',
              pageBuilder: (_, state) => NoTransitionPage(
                child: DetailPage(
                  key: ValueKey(state.pathParameters['id']),
                  listingId: state.pathParameters['id']!,
                ),
              ),
            ),
          ],
        ),
        GoRoute(
          path: '/compare',
          pageBuilder: (_, _) => const NoTransitionPage(child: ComparePage()),
        ),
        GoRoute(
          path: '/search',
          pageBuilder: (_, _) => const NoTransitionPage(child: SearchPage()),
        ),
        GoRoute(
          path: '/settings',
          pageBuilder: (_, _) => const NoTransitionPage(child: SettingsPage()),
        ),
      ],
    ),
  ],
);

class JujianApp extends ConsumerStatefulWidget {
  const JujianApp({super.key});

  @override
  ConsumerState<JujianApp> createState() => _JujianAppState();
}

class _JujianAppState extends ConsumerState<JujianApp> {
  late final GoRouter _router = _buildRouter();

  ThemeData _theme(Brightness brightness, String? fontFamily) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF2F6F5E),
      brightness: brightness,
    );
    return ThemeData(
      colorScheme: scheme,
      fontFamily: fontFamily,
      visualDensity: VisualDensity.compact,
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        isDense: true,
      ),
    );
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = ref.watch(appearanceProvider);
    return MaterialApp.router(
      title: S.appName,
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light, look.fontFamily),
      darkTheme: _theme(Brightness.dark, look.fontFamily),
      themeMode: switch (look.themeMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      // 在系统的文字缩放之上再乘以设置里选的文字大小。
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final system = media.textScaler.scale(100) / 100;
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(system * look.textScale),
          ),
          child: child!,
        );
      },
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: _router,
    );
  }
}

class _Shell extends ConsumerWidget {
  const _Shell({required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectsProvider);
    final currentId = ref.watch(currentProjectIdProvider);
    final theme = Theme.of(context);
    final inSettings = location.startsWith('/settings');

    Widget item(String path, IconData icon, String label) {
      final selected = location.startsWith(path);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: ListTile(
          dense: true,
          selected: selected,
          selectedTileColor: theme.colorScheme.secondaryContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          leading: Icon(icon, size: 20),
          title: Text(label),
          onTap: () => context.go(path),
        ),
      );
    }

    String projectLabel(String id) {
      for (final p in projects) {
        if (p.id == id) return p.name;
      }
      return S.newProject;
    }

    return Scaffold(
      body: Row(
        children: [
          Material(
            color: theme.colorScheme.surfaceContainer,
            child: SizedBox(
              width: 208,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: Text(
                      S.appName,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                    child: MenuAnchor(
                      builder: (context, controller, _) => OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                        onPressed: () => controller.isOpen
                            ? controller.close()
                            : controller.open(),
                        child: Row(
                          children: [
                            Expanded(
                              child: Tooltip(
                                message: S.switchProject,
                                child: Text(
                                  currentId == null
                                      ? S.newProject
                                      : projectLabel(currentId),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            const Icon(Icons.unfold_more, size: 18),
                          ],
                        ),
                      ),
                      menuChildren: [
                        for (final p in projects)
                          MenuItemButton(
                            leadingIcon: Icon(
                              p.id == currentId ? Icons.check : null,
                              size: 18,
                            ),
                            onPressed: () {
                              ref
                                  .read(currentProjectIdProvider.notifier)
                                  .select(p.id);
                              ref
                                  .read(compareSelectionProvider.notifier)
                                  .clear();
                              if (location.startsWith('/library/')) {
                                context.go('/library');
                              }
                            },
                            child: Text(
                              p.status.code == 'closed'
                                  ? '${p.name}${S.projectClosedMark}'
                                  : p.name,
                            ),
                          ),
                        MenuItemButton(
                          leadingIcon: const Icon(Icons.add, size: 18),
                          onPressed: () => createProjectDialog(context, ref),
                          child: const Text(S.newProject),
                        ),
                      ],
                    ),
                  ),
                  item('/needs', Icons.tune, S.navNeeds),
                  item('/library', Icons.home_work_outlined, S.navLibrary),
                  item('/compare', Icons.compare_arrows, S.navCompare),
                  item('/search', Icons.travel_explore, S.navSearch),
                  const Spacer(),
                  item('/settings', Icons.settings_outlined, S.navSettings),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: currentId == null && !inSettings
                ? const WelcomePage()
                : child,
          ),
        ],
      ),
    );
  }
}
