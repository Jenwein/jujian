import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:material_ui/material_ui.dart';

import 'pages/compare.dart';
import 'pages/detail.dart';
import 'pages/detail_records.dart';
import 'pages/library.dart';
import 'pages/needs.dart';
import 'pages/search.dart';
import 'pages/settings.dart';
import 'services.dart';
import 'strings/common.dart';
import 'theme.dart';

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

  /// 换语言时让已经建好的界面全部重新取文字。
  void _rebuildAll() {
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = ref.watch(appearanceProvider);
    final language = ref.watch(languageProvider);
    ref.listen(languageProvider, (_, _) => _rebuildAll());
    return MaterialApp.router(
      title: S.appName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(look.palette, Brightness.light, look.fontFamily),
      darkTheme: buildTheme(look.palette, Brightness.dark, look.fontFamily),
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
      locale: language == AppLanguage.zh
          ? const Locale('zh', 'CN')
          : const Locale('en'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: _router,
    );
  }
}

class _Shell extends ConsumerStatefulWidget {
  const _Shell({required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  ConsumerState<_Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<_Shell> {
  static const _panelWidth = 420.0;

  /// 内容区不小于这个宽度时，修改历史面板占位显示，否则盖在内容上。
  static const _dockWidth = 1240.0;

  bool _historyOpen = false;

  @override
  Widget build(BuildContext context) {
    final location = widget.location;
    final child = widget.child;
    final projects = ref.watch(projectsProvider);
    final currentId = ref.watch(currentProjectIdProvider);
    final theme = Theme.of(context);
    final inSettings = location.startsWith('/settings');

    Widget entry(
      IconData icon,
      String label, {
      required bool selected,
      required VoidCallback? onTap,
    }) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: ListTile(
          dense: true,
          selected: selected,
          selectedTileColor: theme.colorScheme.secondaryContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          leading: Icon(icon, size: 20),
          title: Text(label),
          onTap: onTap,
        ),
      );
    }

    Widget item(String path, IconData icon, String label) => entry(
      icon,
      label,
      selected: location.startsWith(path),
      onTap: () => context.go(path),
    );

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
                          child: Text(S.newProject),
                        ),
                      ],
                    ),
                  ),
                  item('/needs', Icons.tune, S.navNeeds),
                  item('/library', Icons.home_work_outlined, S.navLibrary),
                  item('/compare', Icons.compare_arrows, S.navCompare),
                  item('/search', Icons.travel_explore, S.navSearch),
                  const Spacer(),
                  if (currentId != null)
                    entry(
                      Icons.history,
                      S.navHistory,
                      selected: _historyOpen,
                      onTap: () => setState(() => _historyOpen = !_historyOpen),
                    ),
                  item('/settings', Icons.settings_outlined, S.navSettings),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final open = _historyOpen && currentId != null;
                final docked = open && box.maxWidth >= _dockWidth;
                return Stack(
                  children: [
                    Positioned.fill(
                      right: docked ? _panelWidth : 0,
                      child: currentId == null && !inSettings
                          ? const WelcomePage()
                          : child,
                    ),
                    if (open)
                      Positioned(
                        top: 0,
                        bottom: 0,
                        right: 0,
                        width: min(_panelWidth, box.maxWidth),
                        child: HistoryPanel(
                          key: ValueKey(currentId),
                          projectId: currentId,
                          elevated: !docked,
                          onClose: () => setState(() => _historyOpen = false),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
