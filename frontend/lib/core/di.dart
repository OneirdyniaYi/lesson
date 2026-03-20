import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/material_service.dart';
import '../services/template_service.dart';
import '../services/lesson_plan_service.dart';
import '../services/admin_service.dart';

// ── 基础设施 ──────────────────────────────────────────────────────

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(secureStorageProvider);
  return ApiClient(storage, ref);
});

// ── Services ─────────────────────────────────────────────────────

final authServiceProvider = Provider<AuthService>((ref) {
  final client = ref.watch(apiClientProvider);
  return AuthService(client.dio);
});

final materialServiceProvider = Provider<MaterialService>((ref) {
  final client = ref.watch(apiClientProvider);
  return MaterialService(client.dio);
});

final templateServiceProvider = Provider<TemplateService>((ref) {
  final client = ref.watch(apiClientProvider);
  return TemplateService(client.dio);
});

final lessonPlanServiceProvider = Provider<LessonPlanService>((ref) {
  final client = ref.watch(apiClientProvider);
  return LessonPlanService(client.dio);
});

final adminServiceProvider = Provider<AdminService>((ref) {
  final client = ref.watch(apiClientProvider);
  return AdminService(client.dio);
});

final dioProvider = Provider((ref) {
  final client = ref.watch(apiClientProvider);
  return client.dio;
});
