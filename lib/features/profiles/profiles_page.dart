import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/app_providers.dart';

class ProfilesPage extends ConsumerWidget {
  const ProfilesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(profilesProvider);

    return Scaffold(
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: state.profiles.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final profile = state.profiles[index];
          final isActive = profile.id == state.activeProfileId;
          final groups = profile.extractProxyGroupNames();

          return Card(
            child: ListTile(
              onTap: () async {
                ref.read(profilesProvider.notifier).selectProfile(profile.id);
                await ref
                    .read(coreControllerProvider.notifier)
                    .reloadIfRunning();
              },
              leading: Icon(
                isActive ? Icons.check_circle : Icons.radio_button_unchecked,
                color: isActive ? Theme.of(context).colorScheme.primary : null,
              ),
              title: Text(
                profile.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final group in groups.take(5))
                      Chip(
                        label: Text(group, style: const TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ),
              trailing: state.profiles.length > 1
                  ? IconButton(
                      tooltip: '删除配置',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => ref
                          .read(profilesProvider.notifier)
                          .removeProfile(profile.id),
                    )
                  : null,
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showImportDialog(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('导入订阅 / YAML'),
      ),
    );
  }

  Future<void> _showImportDialog(BuildContext context, WidgetRef ref) async {
    final nameController = TextEditingController();
    final urlController = TextEditingController();
    final yamlController = TextEditingController();
    var isUrlMode = true;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('导入 Clash 配置'),
              content: SizedBox(
                width: 460,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: true, label: Text('URL 订阅')),
                        ButtonSegment(value: false, label: Text('粘贴 YAML')),
                      ],
                      selected: {isUrlMode},
                      onSelectionChanged: (v) =>
                          setState(() => isUrlMode = v.first),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: '配置名称（可选）',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (isUrlMode)
                      TextField(
                        controller: urlController,
                        decoration: const InputDecoration(
                          labelText: '订阅链接 (https://...)',
                          border: OutlineInputBorder(),
                        ),
                      )
                    else
                      TextField(
                        controller: yamlController,
                        maxLines: 8,
                        decoration: const InputDecoration(
                          labelText: '粘贴 Clash YAML 内容',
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
                        await ref.read(profilesProvider.notifier).importFromUrl(
                              url: urlController.text,
                              name: nameController.text,
                            );
                      } else {
                        ref.read(profilesProvider.notifier).importRawYaml(
                              name: nameController.text,
                              yamlContent: yamlController.text,
                            );
                      }
                      if (dialogContext.mounted) {
                        Navigator.of(dialogContext).pop();
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('导入失败: $e')),
                        );
                      }
                    }
                  },
                  child: const Text('导入'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
