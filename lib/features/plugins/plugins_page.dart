import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/app_providers.dart';
import 'plugin_detail_page.dart';

class PluginsPage extends ConsumerWidget {
  const PluginsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plugins = ref.watch(loonPluginsProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: plugins.isEmpty
          ? const Center(child: Text('暂未安装 Loon 插件，点击右下角导入'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: plugins.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final plugin = plugins[index];
                final report = plugin.compatibility;

                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              PluginDetailPage(pluginId: plugin.id),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: colorScheme.primaryContainer,
                                child: Icon(
                                  Icons.extension,
                                  color: colorScheme.onPrimaryContainer,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      plugin.metadata.name,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.w600),
                                    ),
                                    if (plugin.metadata.author.isNotEmpty)
                                      Text(
                                        '作者: ${plugin.metadata.author}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                              Switch(
                                value: plugin.enabled,
                                onChanged: (enabled) async {
                                  ref
                                      .read(loonPluginsProvider.notifier)
                                      .toggleEnabled(plugin.id, enabled);
                                  await ref
                                      .read(coreControllerProvider.notifier)
                                      .reloadIfRunning();
                                },
                              ),
                            ],
                          ),
                          if (plugin.metadata.desc.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              plugin.metadata.desc,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  '规则 ${report.rawRuleCount} 条',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              if (plugin.arguments.isNotEmpty)
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    '参数 ${plugin.arguments.length} 项',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              if (report.hasSkippedFeatures)
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor:
                                      colorScheme.tertiaryContainer,
                                  label: Text(
                                    '轻量模式已跳过 '
                                    '${report.skippedRewriteCount + report.skippedMitmCount + report.skippedScriptCount} 项',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: colorScheme.onTertiaryContainer,
                                    ),
                                  ),
                                ),
                              for (final tag in plugin.metadata.tags.take(3))
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text('#$tag',
                                      style: const TextStyle(fontSize: 12)),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showImportPluginDialog(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('安装 Loon 插件'),
      ),
    );
  }

  Future<void> _showImportPluginDialog(
      BuildContext context, WidgetRef ref) async {
    final urlController = TextEditingController();
    final contentController = TextEditingController();
    var isUrlMode = true;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('安装 Loon 插件 (.plugin / .lpx)'),
              content: SizedBox(
                width: 480,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: true, label: Text('URL 链接')),
                        ButtonSegment(value: false, label: Text('粘贴插件源码')),
                      ],
                      selected: {isUrlMode},
                      onSelectionChanged: (v) =>
                          setState(() => isUrlMode = v.first),
                    ),
                    const SizedBox(height: 12),
                    if (isUrlMode)
                      TextField(
                        controller: urlController,
                        decoration: const InputDecoration(
                          labelText: '插件 URL (支持设置页的 GitHub 镜像加速)',
                          border: OutlineInputBorder(),
                        ),
                      )
                    else
                      TextField(
                        controller: contentController,
                        maxLines: 10,
                        decoration: const InputDecoration(
                          labelText: '粘贴 .plugin / .lpx 内容',
                          border: OutlineInputBorder(),
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () async {
                    try {
                      if (isUrlMode) {
                        await ref
                            .read(loonPluginsProvider.notifier)
                            .importFromUrl(urlController.text);
                      } else {
                        ref
                            .read(loonPluginsProvider.notifier)
                            .importRawContent(contentController.text);
                      }
                      if (dialogContext.mounted) {
                        Navigator.of(dialogContext).pop();
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('安装失败: $e')),
                        );
                      }
                    }
                  },
                  child: const Text('安装'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
