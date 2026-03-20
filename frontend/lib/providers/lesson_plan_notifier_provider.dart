import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import '../core/di.dart';
import '../models/lesson_plan.dart';
import '../models/material.dart' as mat;
import '../models/template.dart' as tpl;
import '../models/site_config.dart';
import '../models/user.dart';
import '../services/lesson_plan_service.dart';
import '../services/material_service.dart';
import '../services/template_service.dart';
import '../services/admin_service.dart';

// ─── State ────────────────────────────────────────────────────────────────────

class LessonPlanState {
  // 教案列表
  final List<LessonPlan> lessonPlans;
  final bool isLoadingPlans;

  // 教案详情
  final LessonPlan? currentPlan;
  final bool isLoadingDetail;

  // 模板列表（给创建页用）
  final List<tpl.Template> templates;

  // 教材列表（给创建页用）
  final List<mat.Material> materials;
  final bool isLoadingMeta;

  // 网站配置
  final List<SiteConfigVM> siteConfigs;
  final bool isLoadingSiteConfigs;

  // 爬虫任务
  final List<CrawlerJobVM> crawlerJobs;
  final bool isLoadingJobs;

  // 用户列表
  final List<UserVM> users;
  final bool isLoadingUsers;

  const LessonPlanState({
    this.lessonPlans = const [],
    this.isLoadingPlans = false,
    this.currentPlan,
    this.isLoadingDetail = false,
    this.templates = const [],
    this.materials = const [],
    this.isLoadingMeta = false,
    this.siteConfigs = const [],
    this.isLoadingSiteConfigs = false,
    this.crawlerJobs = const [],
    this.isLoadingJobs = false,
    this.users = const [],
    this.isLoadingUsers = false,
  });

  LessonPlanState copyWith({
    List<LessonPlan>? lessonPlans,
    bool? isLoadingPlans,
    LessonPlan? currentPlan,
    bool? isLoadingDetail,
    List<tpl.Template>? templates,
    List<mat.Material>? materials,
    bool? isLoadingMeta,
    List<SiteConfigVM>? siteConfigs,
    bool? isLoadingSiteConfigs,
    List<CrawlerJobVM>? crawlerJobs,
    bool? isLoadingJobs,
    List<UserVM>? users,
    bool? isLoadingUsers,
  }) =>
      LessonPlanState(
        lessonPlans: lessonPlans ?? this.lessonPlans,
        isLoadingPlans: isLoadingPlans ?? this.isLoadingPlans,
        currentPlan: currentPlan ?? this.currentPlan,
        isLoadingDetail: isLoadingDetail ?? this.isLoadingDetail,
        templates: templates ?? this.templates,
        materials: materials ?? this.materials,
        isLoadingMeta: isLoadingMeta ?? this.isLoadingMeta,
        siteConfigs: siteConfigs ?? this.siteConfigs,
        isLoadingSiteConfigs: isLoadingSiteConfigs ?? this.isLoadingSiteConfigs,
        crawlerJobs: crawlerJobs ?? this.crawlerJobs,
        isLoadingJobs: isLoadingJobs ?? this.isLoadingJobs,
        users: users ?? this.users,
        isLoadingUsers: isLoadingUsers ?? this.isLoadingUsers,
      );
}

// ─── View Models ──────────────────────────────────────────────────────────────

class SiteConfigVM {
  final String id;
  final String name;
  final String baseUrl;
  final String? description;
  final Map<String, dynamic> selectors;
  final bool isActive;

  const SiteConfigVM({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.description,
    required this.selectors,
    required this.isActive,
  });

  factory SiteConfigVM.fromModel(SiteConfig m) => SiteConfigVM(
        id: m.id.toString(),
        name: m.name,
        baseUrl: m.baseUrl,
        description: m.description,
        selectors: m.selectors,
        isActive: m.isActive,
      );
}

class CrawlerJobVM {
  final String id;
  final String status;
  final String? siteName;
  final String? startedAt;
  final int? crawledCount;
  final String? errorMessage;

  const CrawlerJobVM({
    required this.id,
    required this.status,
    this.siteName,
    this.startedAt,
    this.crawledCount,
    this.errorMessage,
  });

  factory CrawlerJobVM.fromMap(Map<String, dynamic> m) => CrawlerJobVM(
        id: m['id'].toString(),
        status: m['status'] ?? 'unknown',
        siteName: m['site_name'],
        startedAt: m['started_at'],
        crawledCount: m['crawled_count'],
        errorMessage: m['error_message'],
      );
}

class UserVM {
  final String id;
  final String email;
  final String? username;
  final String? role;

  const UserVM({required this.id, required this.email, this.username, this.role});

  factory UserVM.fromModel(User u) => UserVM(
        id: u.id.toString(),
        email: u.email,
        username: u.username,
        role: u.role,
      );
}

// ─── Notifier ─────────────────────────────────────────────────────────────────

class LessonPlanNotifier extends Notifier<LessonPlanState> {
  @override
  LessonPlanState build() => const LessonPlanState();

  LessonPlanService get _lpService => ref.read(lessonPlanServiceProvider);
  MaterialService get _matService => ref.read(materialServiceProvider);
  TemplateService get _tplService => ref.read(templateServiceProvider);
  AdminService get _adminService => ref.read(adminServiceProvider);
  Dio get _dio => ref.read(dioProvider);

  // ── 教案列表 ──────────────────────────────────────────────────
  Future<void> loadLessonPlans({String? search}) async {
    state = state.copyWith(isLoadingPlans: true);
    try {
      final resp = await _lpService.getLessonPlans(page: 1, size: 50, search: search);
      state = state.copyWith(lessonPlans: resp.items, isLoadingPlans: false);
    } catch (_) {
      state = state.copyWith(isLoadingPlans: false);
    }
  }

  // ── 教案详情 ──────────────────────────────────────────────────
  Future<void> loadDetail(String planId) async {
    state = state.copyWith(isLoadingDetail: true, currentPlan: null);
    try {
      final plan = await _lpService.getLessonPlan(int.parse(planId));
      state = state.copyWith(currentPlan: plan, isLoadingDetail: false);
    } catch (_) {
      state = state.copyWith(isLoadingDetail: false);
    }
  }

  // ── 创建所需元数据 ─────────────────────────────────────────────
  Future<void> loadTemplates() async {
    try {
      final resp = await _tplService.getTemplates(page: 1, size: 100);
      state = state.copyWith(templates: resp.items);
    } catch (_) {}
  }

  Future<void> loadMaterials() async {
    state = state.copyWith(isLoadingMeta: true);
    try {
      final resp = await _matService.getMaterials(page: 1, size: 200);
      state = state.copyWith(materials: resp.items, isLoadingMeta: false);
    } catch (_) {
      state = state.copyWith(isLoadingMeta: false);
    }
  }

  // ── 创建教案 ───────────────────────────────────────────────────
  Future<LessonPlan> createLessonPlan({
    required String title,
    required String templateId,
    String? materialId,
    required Map<String, String> variablesData,
    bool useAi = false,
    String? promptHint,
  }) async {
    final req = LessonPlanCreateRequest(
      title: title,
      templateId: int.parse(templateId),
      materialId: materialId != null ? int.parse(materialId) : null,
      variables: variablesData,
      useAi: useAi,
    );
    return await _lpService.createLessonPlan(req);
  }

  // ── 更新教案 ───────────────────────────────────────────────────
  Future<void> updateLessonPlan({required String id, required String title, required String content}) async {
    final updated = await _lpService.updateLessonPlan(
      int.parse(id),
      LessonPlanUpdateRequest(title: title, content: content),
    );
    state = state.copyWith(currentPlan: updated);
  }

  // ── 删除教案 ───────────────────────────────────────────────────
  Future<void> deleteLessonPlan(String id) async {
    await _lpService.deleteLessonPlan(int.parse(id));
    state = state.copyWith(
      lessonPlans: state.lessonPlans.where((p) => p.id.toString() != id).toList(),
    );
  }

  // ── 导出教案 ───────────────────────────────────────────────────
  Future<void> exportLessonPlan(String planId, String format) async {
    final resp = await _dio.get(
      '/lesson-plans/$planId/export/$format',
      options: Options(responseType: ResponseType.bytes),
    );
    final dir = await getDownloadsDirectory() ?? await getTemporaryDirectory();
    final ext = format == 'docx' ? 'docx' : format;
    final file = File('${dir.path}/lesson_plan_$planId.$ext');
    await file.writeAsBytes(resp.data);
  }

  // ── 网站配置 ───────────────────────────────────────────────────
  Future<void> loadSiteConfigs() async {
    state = state.copyWith(isLoadingSiteConfigs: true);
    try {
      final list = await _adminService.getSiteConfigs();
      state = state.copyWith(
        siteConfigs: list.map(SiteConfigVM.fromModel).toList(),
        isLoadingSiteConfigs: false,
      );
    } catch (_) {
      state = state.copyWith(isLoadingSiteConfigs: false);
    }
  }

  Future<void> saveSiteConfig({
    String? id,
    required String name,
    required String baseUrl,
    String? description,
    required String selectorsJson,
  }) async {
    await _adminService.saveSiteConfig(
      id: id != null ? int.parse(id) : null,
      name: name,
      baseUrl: baseUrl,
      description: description,
      selectorsJson: selectorsJson,
    );
    await loadSiteConfigs();
  }

  Future<void> toggleSiteConfig(String id, bool active) async {
    await _adminService.toggleSiteConfig(int.parse(id), active);
    await loadSiteConfigs();
  }

  Future<void> deleteSiteConfig(String id) async {
    await _adminService.deleteSiteConfig(int.parse(id));
    state = state.copyWith(
      siteConfigs: state.siteConfigs.where((c) => c.id != id).toList(),
    );
  }

  // ── 爬虫 ──────────────────────────────────────────────────────
  Future<void> loadCrawlerJobs() async {
    state = state.copyWith(isLoadingJobs: true);
    try {
      final jobs = await _adminService.getCrawlerJobs();
      state = state.copyWith(
        crawlerJobs: jobs.map(CrawlerJobVM.fromMap).toList(),
        isLoadingJobs: false,
      );
    } catch (_) {
      state = state.copyWith(isLoadingJobs: false);
    }
  }

  Future<void> startCrawler(String configId) async {
    await _adminService.startCrawler(int.parse(configId));
    await loadCrawlerJobs();
  }

  // ── 用户管理 ───────────────────────────────────────────────────
  Future<void> loadUsers() async {
    state = state.copyWith(isLoadingUsers: true);
    try {
      final users = await _adminService.getUsers();
      state = state.copyWith(
        users: users.map(UserVM.fromModel).toList(),
        isLoadingUsers: false,
      );
    } catch (_) {
      state = state.copyWith(isLoadingUsers: false);
    }
  }

  Future<void> updateUserRole(String userId, String role) async {
    await _adminService.updateUserRole(int.parse(userId), role);
    await loadUsers();
  }
}

final lessonPlanNotifierProvider =
    NotifierProvider<LessonPlanNotifier, LessonPlanState>(LessonPlanNotifier.new);
