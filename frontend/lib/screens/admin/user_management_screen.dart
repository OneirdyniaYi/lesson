import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/lesson_plan_provider.dart';

class UserManagementScreen extends ConsumerStatefulWidget {
  const UserManagementScreen({super.key});

  @override
  ConsumerState<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends ConsumerState<UserManagementScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(lessonPlanNotifierProvider.notifier).loadUsers();
    });
  }

  Future<void> _changeRole(String userId, String currentRole) async {
    final newRole = await showDialog<String>(
      context: context,
      builder: (_) => SimpleDialog(
        title: const Text('修改角色'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'user'),
            child: const ListTile(leading: Icon(Icons.person), title: Text('普通用户')),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'admin'),
            child: const ListTile(leading: Icon(Icons.admin_panel_settings), title: Text('管理员')),
          ),
        ],
      ),
    );
    if (newRole != null && newRole != currentRole) {
      try {
        await ref.read(lessonPlanNotifierProvider.notifier).updateUserRole(userId, newRole);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已修改为 ${newRole == 'admin' ? '管理员' : '普通用户'}')));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('修改失败：$e')));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(lessonPlanNotifierProvider);
    final users = state.users;

    return Scaffold(
      appBar: AppBar(
        title: const Text('用户管理'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.read(lessonPlanNotifierProvider.notifier).loadUsers(),
          ),
        ],
      ),
      body: state.isLoadingUsers
          ? const Center(child: CircularProgressIndicator())
          : users.isEmpty
              ? const Center(child: Text('暂无用户数据'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: users.length,
                  itemBuilder: (_, i) {
                    final user = users[i];
                    final isAdmin = user.role == 'admin';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isAdmin ? Colors.indigo.shade100 : Colors.grey.shade200,
                          child: Text(
                            (user.username?.isNotEmpty == true ? user.username![0] : user.email[0]).toUpperCase(),
                            style: TextStyle(color: isAdmin ? Colors.indigo : Colors.grey.shade700, fontWeight: FontWeight.bold),
                          ),
                        ),
                        title: Text(user.username ?? user.email, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(user.email),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Chip(
                              label: Text(isAdmin ? '管理员' : '用户', style: const TextStyle(fontSize: 12)),
                              backgroundColor: isAdmin ? Colors.indigo.shade50 : Colors.grey.shade100,
                              side: BorderSide(color: isAdmin ? Colors.indigo.shade200 : Colors.grey.shade300),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 20),
                              onPressed: () => _changeRole(user.id, user.role ?? 'user'),
                              tooltip: '修改角色',
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
