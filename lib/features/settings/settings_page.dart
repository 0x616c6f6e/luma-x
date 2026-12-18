import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/app_providers.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final merged = ref.watch(mergedConfigProvider);
    final logs = ref.watch(coreControllerProvider).logs;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: const Text('强制使用 Mock 预览模式'),
                subtitle: const Text('未放置 mihomo.exe 时会自动回退到 Mock 模式'),
                value: settings.preferMockMode,
                onChanged: (val) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(preferMockMode: val)),
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('启用 TUN 模式覆写'),
                subtitle: const Text('iOS 必须开启；Windows 桌面端测试建议先关闭以使用本地混合端口'),
                value: settings.enableTun,
                onChanged: (val) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(enableTun: val)),
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('iOS 低内存 GeoData 加载器'),
                subtitle: const Text('注入 geodata-loader: memconservative（推荐）'),
                value: settings.memoryConservativeGeoData,
                onChanged: (val) => ref
                    .read(appSettingsProvider.notifier)
                    .update((s) => s.copyWith(memoryConservativeGeoData: val)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextFormField(
                  initialValue: settings.mihomoExecutablePath,
                  decoration: const InputDecoration(
                    labelText: 'Windows mihomo.exe 路径（留空则自动探测）',
                    hintText: r'例如: C:\tools\mihomo.exe',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (val) => ref
                      .read(appSettingsProvider.notifier)
                      .update((s) => s.copyWith(mihomoExecutablePath: val)),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: settings.externalController,
                  decoration: const InputDecoration(
                    labelText: 'External Controller 地址',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (val) => ref
                      .read(appSettingsProvider.notifier)
                      .update((s) => s.copyWith(externalController: val)),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: settings.githubMirrorPrefix,
                  decoration: const InputDecoration(
                    labelText: 'GitHub 镜像加速前缀（可选）',
                    hintText: '例如: https://gh-proxy.com/',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (val) => ref
                      .read(appSettingsProvider.notifier)
                      .update((s) => s.copyWith(githubMirrorPrefix: val)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.code),
                title: const Text('预览最终合并的 runtime.yaml'),
                subtitle: Text(
                  merged == null
                      ? '当前配置无效'
                      : '含 ${merged.injectedRules.length} 条 Loon 注入规则',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: merged == null
                    ? null
                    : () => _showYamlPreview(context, merged.yamlContent),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.terminal),
                title: const Text('查看内核运行日志'),
                subtitle: Text('最近 ${logs.length} 条记录'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showLogsDialog(context, logs),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showYamlPreview(BuildContext context, String yamlContent) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('runtime.yaml 预览'),
        content: SizedBox(
          width: 640,
          height: 460,
          child: SingleChildScrollView(
            child: SelectableText(
              yamlContent,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  void _showLogsDialog(BuildContext context, List<String> logs) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('内核运行日志'),
        content: SizedBox(
          width: 640,
          height: 420,
          child: logs.isEmpty
              ? const Center(child: Text('暂无日志'))
              : SingleChildScrollView(
                  child: SelectableText(
                    logs.join('\n'),
                    style:
                        const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}
