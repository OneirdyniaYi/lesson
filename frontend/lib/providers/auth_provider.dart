import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/constants.dart';
import '../core/di.dart';
import '../models/user.dart';
import '../services/auth_service.dart';
import '../services/api_client.dart';

// ── Auth 状态 ─────────────────────────────────────────────────────

sealed class AuthState {
  const AuthState();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class AuthAuthenticated extends AuthState {
  final User user;
  const AuthAuthenticated(this.user);
}

class AuthUnauthenticated extends AuthState {
  const AuthUnauthenticated();
}

class AuthError extends AuthState {
  final String message;
  const AuthError(this.message);
}

// ── Notifier ─────────────────────────────────────────────────────

class AuthNotifier extends AsyncNotifier<AuthState> {
  @override
  Future<AuthState> build() async {
    return _tryRestoreSession();
  }

  Future<AuthState> _tryRestoreSession() async {
    final apiClient = ref.read(apiClientProvider);
    final token = await apiClient.getAccessToken();

    if (token == null) return const AuthUnauthenticated();

    try {
      final authService = ref.read(authServiceProvider);
      final user = await authService.getCurrentUser();
      return AuthAuthenticated(user);
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        // 尝试刷新
        final refreshed = await apiClient.refreshTokenSafely();
        if (refreshed) {
          try {
            final authService = ref.read(authServiceProvider);
            final user = await authService.getCurrentUser();
            return AuthAuthenticated(user);
          } catch (_) {}
        }
        await apiClient.clearTokens();
      }
      return const AuthUnauthenticated();
    } catch (_) {
      return const AuthUnauthenticated();
    }
  }

  Future<void> login(String username, String password) async {
    state = const AsyncValue.data(AuthLoading());
    try {
      final authService = ref.read(authServiceProvider);
      final apiClient = ref.read(apiClientProvider);

      final tokens = await authService.login(username, password);
      await apiClient.saveTokens(tokens.accessToken, tokens.refreshToken);

      final user = await authService.getCurrentUser();

      // 存储角色供路由判断
      await ref
          .read(secureStorageProvider)
          .write(key: AppConstants.kUserRoleKey, value: user.role);

      state = AsyncValue.data(AuthAuthenticated(user));
    } on ApiException catch (e) {
      state = AsyncValue.data(AuthError(e.message));
      rethrow;
    }
  }

  Future<void> register(
      String username, String email, String password) async {
    state = const AsyncValue.data(AuthLoading());
    try {
      final authService = ref.read(authServiceProvider);
      await authService.register(
        RegisterRequest(username: username, email: email, password: password),
      );
      // 注册成功后自动登录
      await login(username, password);
    } on ApiException catch (e) {
      state = AsyncValue.data(AuthError(e.message));
      rethrow;
    }
  }

  Future<void> logout() async {
    final apiClient = ref.read(apiClientProvider);
    await apiClient.clearTokens();
    state = const AsyncValue.data(AuthUnauthenticated());
  }
}

final authNotifierProvider =
    AsyncNotifierProvider<AuthNotifier, AuthState>(() => AuthNotifier());

// ── 便捷 Provider ──────────────────────────────────────────────

/// 当前用户（仅在已登录时有值）
final currentUserProvider = Provider<User?>((ref) {
  final auth = ref.watch(authNotifierProvider).valueOrNull;
  if (auth is AuthAuthenticated) return auth.user;
  return null;
});

/// 是否为管理员
final isAdminProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.isAdmin ?? false;
});
