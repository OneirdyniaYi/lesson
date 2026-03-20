/// 应用常量配置
class AppConstants {
  AppConstants._();

  // ── API ──────────────────────────────────────────────────────────
  static const String kApiBaseUrl = 'http://localhost:8000/api/v1';
  static const int kConnectTimeout = 15000; // ms
  static const int kReceiveTimeout = 30000; // ms

  // ── 本地存储 Key ─────────────────────────────────────────────────
  static const String kAccessTokenKey = 'access_token';
  static const String kRefreshTokenKey = 'refresh_token';
  static const String kUserIdKey = 'user_id';
  static const String kUserRoleKey = 'user_role';

  // ── 分页 ─────────────────────────────────────────────────────────
  static const int kPageSize = 20;

  // ── 响应式断点 ───────────────────────────────────────────────────
  static const double kMobileBreakpoint = 600;
  static const double kTabletBreakpoint = 1200;

  // ── 科目列表 ─────────────────────────────────────────────────────
  static const List<String> kSubjects = [
    '语文', '数学', '英语', '物理', '化学',
    '生物', '历史', '地理', '政治', '音乐', '美术', '体育',
  ];

  // ── 年级列表 ─────────────────────────────────────────────────────
  static const List<String> kGrades = [
    '一年级', '二年级', '三年级', '四年级', '五年级', '六年级',
    '初一', '初二', '初三',
    '高一', '高二', '高三',
  ];
}
