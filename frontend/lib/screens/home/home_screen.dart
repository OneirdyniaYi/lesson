import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants.dart';
import '../../core/router.dart';
import '../../providers/auth_provider.dart';

class HomeScreen extends ConsumerWidget {
  final Widget child;

  const HomeScreen({super.key, required this.child});

  static const _navItems = [
    _NavItem(
      route: AppRoutes.materials,
      icon: Icons.library_books_outlined,
      selectedIcon: Icons.library_books,
      label: '教材库',
    ),
    _NavItem(
      route: AppRoutes.lessonPlans,
      icon: Icons.description_outlined,
      selectedIcon: Icons.description,
      label: '我的教案',
    ),
    _NavItem(
      route: AppRoutes.templates,
      icon: Icons.dashboard_customize_outlined,
      selectedIcon: Icons.dashboard_customize,
      label: '模板',
    ),
  ];

  int _getSelectedIndex(String location) {
    if (location.startsWith(AppRoutes.materials)) return 0;
    if (location.startsWith(AppRoutes.lessonPlans)) return 1;
    if (location.startsWith(AppRoutes.templates)) return 2;
    if (location.startsWith(AppRoutes.adminDashboard)) return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAdminProvider);
    final currentUser = ref.watch(currentUserProvider);
    final location = GoRouterState.of(context).uri.path;
    final selectedIndex = _getSelectedIndex(location);
    final width = MediaQuery.of(context).size.width;
    final isMobile = width < AppConstants.kMobileBreakpoint;
    final isTablet = width >= AppConstants.kMobileBreakpoint &&
        width < AppConstants.kTabletBreakpoint;

    final navItems = [
      ..._navItems,
      if (isAdmin)
        const _NavItem(
          route: AppRoutes.adminDashboard,
          icon: Icons.admin_panel_settings_outlined,
          selectedIcon: Icons.admin_panel_settings,
          label: '管理',
        ),
    ];

    if (isMobile) {
      return Scaffold(
        body: child,
        bottomNavigationBar: NavigationBar(
          selectedIndex: selectedIndex.clamp(0, navItems.length - 1),
          destinations: navItems
              .map((item) => NavigationDestination(
                    icon: Icon(item.icon),
                    selectedIcon: Icon(item.selectedIcon),
                    label: item.label,
                  ))
              .toList(),
          onDestinationSelected: (i) => context.go(navItems[i].route),
        ),
      );
    }

    // 平板 / 桌面：侧边导航栏
    final isDesktop = width >= AppConstants.kTabletBreakpoint;

    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: isDesktop,
            minExtendedWidth: 220,
            selectedIndex: selectedIndex.clamp(0, navItems.length - 1),
            destinations: navItems
                .map((item) => NavigationRailDestination(
                      icon: Icon(item.icon),
                      selectedIcon: Icon(item.selectedIcon),
                      label: Text(item.label),
                    ))
                .toList(),
            onDestinationSelected: (i) => context.go(navItems[i].route),
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                children: [
                  const Icon(Icons.menu_book_rounded, size: 32),
                  if (isDesktop) ...[
                    const SizedBox(height: 8),
                    const Text(
                      '教案平台',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ],
              ),
            ),
            trailing: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: isDesktop
                  ? _UserTrailing(user: currentUser)
                  : const Icon(Icons.person_outline),
            ),
          ),
          const VerticalDivider(thickness: 1, width: 1),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _UserTrailing extends ConsumerWidget {
  final dynamic user;

  const _UserTrailing({required this.user});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 16,
              child: Text(
                user?.username?.substring(0, 1).toUpperCase() ?? '?',
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                user?.username ?? '',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'logout',
          child: const Row(
            children: [
              Icon(Icons.logout),
              SizedBox(width: 8),
              Text('退出登录'),
            ],
          ),
        ),
      ],
      onSelected: (val) {
        if (val == 'logout') {
          ref.read(authNotifierProvider.notifier).logout();
        }
      },
    );
  }
}

class _NavItem {
  final String route;
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const _NavItem({
    required this.route,
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
}
