import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/router.dart';
import '../../providers/lesson_plan_provider.dart';

class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final stats = ref.watch(adminStatsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('管理后台')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('数据概览', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _StatCard(label: '教材总数', value: '${stats.materialsCount}', icon: Icons.book, color: Colors.blue)),
              const SizedBox(width: 12),
              Expanded(child: _StatCard(label: '模板总数', value: '${stats.templatesCount}', icon: Icons.description, color: Colors.green)),
              const SizedBox(width: 12),
              Expanded(child: _StatCard(label: '用户总数', value: '${stats.usersCount}', icon: Icons.people, color: Colors.purple)),
            ],
          ),
          const SizedBox(height: 24),
          Text('管理功能', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          _AdminMenuTile(
            icon: Icons.language,
            title: '网站配置',
            subtitle: '管理爬取目标网站和选择器配置',
            color: Colors.orange,
            onTap: () => context.go(AppRoutes.adminSiteConfig),
          ),
          const SizedBox(height: 8),
          _AdminMenuTile(
            icon: Icons.sync,
            title: '爬虫管理',
            subtitle: '触发爬取任务，查看进度和结果',
            color: Colors.teal,
            onTap: () => context.go(AppRoutes.adminCrawler),
          ),
          const SizedBox(height: 8),
          _AdminMenuTile(
            icon: Icons.manage_accounts,
            title: '用户管理',
            subtitle: '查看用户列表，管理权限角色',
            color: Colors.indigo,
            onTap: () => context.go(AppRoutes.adminUsers),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  const _StatCard({required this.label, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 8),
            Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}

class _AdminMenuTile extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final Color color;
  final VoidCallback onTap;
  const _AdminMenuTile({required this.icon, required this.title, required this.subtitle, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

// 简单的统计数据 provider
class AdminStats {
  final int materialsCount, templatesCount, usersCount;
  const AdminStats({this.materialsCount = 0, this.templatesCount = 0, this.usersCount = 0});
}

final adminStatsProvider = Provider<AdminStats>((ref) => const AdminStats());
