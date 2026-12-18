import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/proxy_models.dart';
import '../../core/utils/formatters.dart';
import '../../providers/app_providers.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  static const double _iosMemoryLimitBytes = 50 * 1024 * 1024;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final core = ref.watch(coreControllerProvider);
    final profiles = ref.watch(profilesProvider);
    final plugins = ref.watch(loonPluginsProvider);
    final merged = ref.watch(mergedConfigProvider);

    final activePluginsCount = plugins.where((p) => p.enabled).length;
    final injectedRulesCount = merged?.injectedRules.length ?? 0;
    final colorScheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Hero Connect Card (Clash Mi style)
        Card(
          color: core.isRunning
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Chip(
                      avatar: Icon(
                        core.backendKind == CoreBackendKind.windowsMihomo
                            ? Icons.memory
                            : Icons.science_outlined,
                        size: 16,
                      ),
                      label: Text(core.backendKind.label),
                    ),
                    if (core.isRunning)
                      FilledButton.tonalIcon(
                        onPressed: () => ref
                            .read(coreControllerProvider.notifier)
                            .reloadIfRunning(),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('热重载配置'),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: () => ref
                      .read(coreControllerProvider.notifier)
                      .toggleConnect(),
                  borderRadius: BorderRadius.circular(56),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 108,
                    height: 108,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: core.isRunning
                          ? colorScheme.primary
                          : colorScheme.surface,
                      boxShadow: [
                        BoxShadow(
                          color: (core.isRunning
                                  ? colorScheme.primary
                                  : Colors.black)
                              .withValues(alpha: 0.16),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: core.runState == CoreRunState.starting
                        ? const Padding(
                            padding: EdgeInsets.all(32),
                            child: CircularProgressIndicator(strokeWidth: 3),
                          )
                        : Icon(
                            Icons.power_settings_new_rounded,
                            size: 48,
                            color: core.isRunning
                                ? colorScheme.onPrimary
                                : colorScheme.primary,
                          ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  core.runState.label,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  profiles.activeProfile?.name ?? '未选择配置',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                ),
                if (core.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      core.errorMessage!,
                      style: TextStyle(color: colorScheme.onErrorContainer),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Proxy Mode Selector
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '代理模式',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ProxyMode>(
                    segments: [
                      for (final mode in ProxyMode.values)
                        ButtonSegment<ProxyMode>(
                          value: mode,
                          label: Text(mode.label),
                        ),
                    ],
                    selected: {core.mode},
                    onSelectionChanged: (selection) {
                      if (selection.isNotEmpty) {
                        ref
                            .read(coreControllerProvider.notifier)
                            .setMode(selection.first);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Telemetry Cards (Traffic + iOS 50MB Memory Monitor)
        Row(
          children: [
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.swap_vert,
                              size: 18, color: colorScheme.primary),
                          const SizedBox(width: 6),
                          Text('实时速率',
                              style: Theme.of(context).textTheme.titleSmall),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '↑ ${LumaFormatters.formatSpeed(core.traffic.upBytesPerSec)}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '↓ ${LumaFormatters.formatSpeed(core.traffic.downBytesPerSec)}',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MemoryCard(
                memoryBytes: core.memoryBytes,
                limitBytes: _iosMemoryLimitBytes,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Loon Plugin & Rule Injection Overview
        Card(
          child: ListTile(
            leading: Icon(Icons.extension, color: colorScheme.primary),
            title: Text('Loon 插件已启用 $activePluginsCount 个'),
            subtitle: Text(
              '已前置注入 $injectedRulesCount 条 Mihomo 规则'
              '${merged != null && merged.skippedRules.isNotEmpty ? '（跳过 ${merged.skippedRules.length} 条）' : ''}',
            ),
          ),
        ),
      ],
    );
  }
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({
    required this.memoryBytes,
    required this.limitBytes,
  });

  final int memoryBytes;
  final double limitBytes;

  @override
  Widget build(BuildContext context) {
    final ratio = (memoryBytes / limitBytes).clamp(0.0, 1.0);
    final isHigh = ratio >= 0.75;
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.memory_rounded,
                  size: 18,
                  color: isHigh ? colorScheme.error : colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Text('内核内存', style: Theme.of(context).textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${LumaFormatters.formatMemory(memoryBytes)} / 50 MB',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: ratio,
              borderRadius: BorderRadius.circular(4),
              color: isHigh ? colorScheme.error : colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}
