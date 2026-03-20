import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/lesson_plan_provider.dart';

class LessonPlanExportScreen extends ConsumerStatefulWidget {
  final String planId;
  const LessonPlanExportScreen({super.key, required this.planId});

  @override
  ConsumerState<LessonPlanExportScreen> createState() =>
      _LessonPlanExportScreenState();
}

class _LessonPlanExportScreenState
    extends ConsumerState<LessonPlanExportScreen> {
  final Map<String, bool> _loading = {'html': false, 'pdf': false, 'docx': false};

  Future<void> _export(String format) async {
    setState(() => _loading[format] = true);
    try {
      await ref
          .read(lessonPlanNotifierProvider.notifier)
          .exportLessonPlan(widget.planId, format);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$format 导出成功，已保存到下载目录')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('导出失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _loading[format] = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('导出教案')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('选择导出格式', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text('导出文件将保存到设备下载目录，或通过系统分享发送。',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 32),
          _ExportTile(
            icon: Icons.html,
            title: 'HTML 网页',
            subtitle: '适合在浏览器中查看，支持打印样式',
            color: Colors.orange,
            loading: _loading['html']!,
            onTap: () => _export('html'),
          ),
          const SizedBox(height: 16),
          _ExportTile(
            icon: Icons.picture_as_pdf,
            title: 'PDF 文档',
            subtitle: '适合打印和存档，排版精美',
            color: Colors.red,
            loading: _loading['pdf']!,
            onTap: () => _export('pdf'),
          ),
          const SizedBox(height: 16),
          _ExportTile(
            icon: Icons.article,
            title: 'Word 文档（.docx）',
            subtitle: '适合在 Word 中二次编辑',
            color: Colors.blue,
            loading: _loading['docx']!,
            onTap: () => _export('docx'),
          ),
        ],
      ),
    );
  }
}

class _ExportTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final bool loading;
  final VoidCallback onTap;

  const _ExportTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.loading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      child: InkWell(
        onTap: loading ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 32),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(subtitle,
                        style: TextStyle(
                            color: Colors.grey[600], fontSize: 13)),
                  ],
                ),
              ),
              loading
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(Icons.chevron_right, color: Colors.grey[400]),
            ],
          ),
        ),
      ),
    );
  }
}
