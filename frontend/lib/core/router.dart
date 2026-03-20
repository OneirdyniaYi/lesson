import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_provider.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/register_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/materials/material_list_screen.dart';
import '../screens/materials/material_detail_screen.dart';
import '../screens/templates/template_list_screen.dart';
import '../screens/templates/template_detail_screen.dart';
import '../screens/templates/template_editor_screen.dart';
import '../screens/lesson_plans/lesson_plan_list_screen.dart';
import '../screens/lesson_plans/lesson_plan_create_screen.dart';
import '../screens/lesson_plans/lesson_plan_detail_screen.dart';
import '../screens/lesson_plans/lesson_plan_export_screen.dart';
import '../screens/admin/admin_dashboard_screen.dart';
import '../screens/admin/site_config_screen.dart';
import '../screens/admin/crawler_screen.dart';
import '../screens/admin/user_management_screen.dart';

// 路由名称常量
class AppRoutes {
  AppRoutes._();
  static const login = '/login';
  static const register = '/register';
  static const home = '/';
  static const materials = '/materials';
  static const materialDetail = '/materials/:id';
  static const templates = '/templates';
  static const templateDetail = '/templates/:id';
  static const templateEditor = '/templates/:id/edit';
  static const templateCreate = '/templates/create';
  static const lessonPlans = '/lesson-plans';
  static const lessonPlanCreate = '/lesson-plans/create';
  static const lessonPlanDetail = '/lesson-plans/:id';
  static const lessonPlanExport = '/lesson-plans/:id/export';
  static const adminDashboard = '/admin';
  static const adminSiteConfig = '/admin/site-config';
  static const adminCrawler = '/admin/crawler';
  static const adminUsers = '/admin/users';
}

final routerProvider = Provider<GoRouter>((ref) {
  final authNotifier = ref.watch(authNotifierProvider.notifier);

  return GoRouter(
    initialLocation: AppRoutes.home,
    refreshListenable: GoRouterRefreshStream(
      ref.watch(authNotifierProvider.stream),
    ),
    redirect: (context, state) {
      final authState = ref.read(authNotifierProvider);
      final isLoggedIn = authState.maybeWhen(
        authenticated: (_) => true,
        orElse: () => false,
      );
      final isLoading = authState.maybeWhen(
        loading: () => true,
        orElse: () => false,
      );

      if (isLoading) return null;

      final isOnAuthPage = state.matchedLocation == AppRoutes.login ||
          state.matchedLocation == AppRoutes.register;

      if (!isLoggedIn && !isOnAuthPage) {
        return AppRoutes.login;
      }
      if (isLoggedIn && isOnAuthPage) {
        return AppRoutes.home;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.login,
        name: 'login',
        builder: (_, __) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.register,
        name: 'register',
        builder: (_, __) => const RegisterScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => HomeScreen(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.home,
            redirect: (_, __) => AppRoutes.materials,
          ),
          GoRoute(
            path: AppRoutes.materials,
            name: 'materials',
            builder: (_, __) => const MaterialListScreen(),
            routes: [
              GoRoute(
                path: ':id',
                name: 'materialDetail',
                builder: (_, state) => MaterialDetailScreen(
                  materialId: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.lessonPlans,
            name: 'lessonPlans',
            builder: (_, __) => const LessonPlanListScreen(),
            routes: [
              GoRoute(
                path: 'create',
                name: 'lessonPlanCreate',
                builder: (_, state) => LessonPlanCreateScreen(
                  preselectedMaterialId:
                      state.uri.queryParameters['materialId'],
                ),
              ),
              GoRoute(
                path: ':id',
                name: 'lessonPlanDetail',
                builder: (_, state) => LessonPlanDetailScreen(
                  planId: state.pathParameters['id']!,
                ),
                routes: [
                  GoRoute(
                    path: 'export',
                    name: 'lessonPlanExport',
                    builder: (_, state) => LessonPlanExportScreen(
                      planId: state.pathParameters['id']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.templates,
            name: 'templates',
            builder: (_, __) => const TemplateListScreen(),
            routes: [
              GoRoute(
                path: 'create',
                name: 'templateCreate',
                builder: (_, __) => const TemplateEditorScreen(templateId: null),
              ),
              GoRoute(
                path: ':id',
                name: 'templateDetail',
                builder: (_, state) => TemplateDetailScreen(
                  templateId: state.pathParameters['id']!,
                ),
              ),
              GoRoute(
                path: ':id/edit',
                name: 'templateEditor',
                builder: (_, state) => TemplateEditorScreen(
                  templateId: state.pathParameters['id'],
                ),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.adminDashboard,
            name: 'adminDashboard',
            builder: (_, __) => const AdminDashboardScreen(),
            routes: [
              GoRoute(
                path: 'site-config',
                name: 'adminSiteConfig',
                builder: (_, __) => const SiteConfigScreen(),
              ),
              GoRoute(
                path: 'crawler',
                name: 'adminCrawler',
                builder: (_, __) => const CrawlerScreen(),
              ),
              GoRoute(
                path: 'users',
                name: 'adminUsers',
                builder: (_, __) => const UserManagementScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text('页面不存在: ${state.uri}'),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => context.go(AppRoutes.home),
              child: const Text('返回首页'),
            ),
          ],
        ),
      ),
    ),
  );
});

/// 让 GoRouter 监听 Stream 变化触发路由刷新
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final dynamic _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
