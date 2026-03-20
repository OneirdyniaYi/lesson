import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/lesson_plan_provider.dart';

class CrawlerScreen extends ConsumerStatefulWidget {
  const CrawlerScreen({super.key});

  @override
  ConsumerState<CrawlerScreen> createState() => _CrawlerScreenState();
}

class _CrawlerScreenState extends ConsumerState<CrawlerScreen> {
  String? _selectedConfigId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(lessonPlanNotifierProvider.notifier).loadSiteConfigs();
      ref.read(lessonPlanNotifierProvider.notifier).loadCrawlerJobs();
    });
  }

  Future<void> _startCrawl() async {
    if (_selectedConfigId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先选择要爬取的网站配置')));
      return;
    }
    try {
      await ref.read(lessonPlanNotifierProvider.notifier).startCrawler(_selectedConfigId!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('爬取任务已启动')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('启动失败：$e')));
      }
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'running': return Colors.blue;
      case 'completed': return Colors.green;
      case 'failed': return Colors.red;
      default: return Colors.grey;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'pending': return '等待中';
      case 'running': return '爬取中';
      case 'completed': return '已完成';
      case 'failed': return '失败';
      default: return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(lessonPlanNotifierProvider);
    final activeConfigs = state.siteConfigs.where((c) => c.isActive).toList();
    final jobs = state.crawlerJobs;

    return Scaffold(
      appBar: AppBar(
        title: const Text('爬虫管理'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.read(lessonPlanNotifierProvider.notifier).loadCrawlerJobs(),
            tooltip: '刷新任务列表',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 启动爬取
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('启动爬取任务', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _selectedConfigId,
                    decoration: const InputDecoration(
                      labelText: '选择网站配置',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.language),
                    ),
                    items: activeConfigs.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
                    onChanged: (v) => setState(() => _selectedConfigId = v),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _startCrawl,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('开始爬取'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // 任务历史
          Text('任务历史', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          if (state.isLoadingJobs)
            const Center(child: CircularProgressIndicator())
          else if (jobs.isEmpty)
            const Center(child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('暂无爬取记录', style: TextStyle(color: Colors.grey)),
            ))
          else
            ...jobs.map((job) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: _statusColor(job.status).withOpacity(0.1),
                      child: job.status == 'running'
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(
                              job.status == 'completed' ? Icons.check_circle : job.status == 'failed' ? Icons.error : Icons.hourglass_empty,
                              color: _statusColor(job.status),
                            ),
                    ),
                    title: Text(job.siteName ?? '未知网站', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${job.startedAt ?? ''}  已抓取 ${job.crawledCount ?? 0} 条'),
                        if (job.errorMessage != null)
                          Text(job.errorMessage!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                      ],
                    ),
                    trailing: Chip(
                      label: Text(_statusLabel(job.status), style: const TextStyle(fontSize: 12)),
                      backgroundColor: _statusColor(job.status).withOpacity(0.1),
                      side: BorderSide(color: _statusColor(job.status).withOpacity(0.3)),
                    ),
                    isThreeLine: job.errorMessage != null,
                  ),
                )),
        ],
      ),
    );
  }
}
