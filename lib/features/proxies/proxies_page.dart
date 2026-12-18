import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/proxy_models.dart';
import '../../providers/app_providers.dart';

class ProxiesPage extends ConsumerWidget {
  const ProxiesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final core = ref.watch(coreControllerProvider);

    if (!core.isRunning) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.public_off_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 12),
            const Text('请先在首页启动内核以加载策略组与节点'),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () =>
                  ref.read(coreControllerProvider.notifier).start(),
              icon: const Icon(Icons.play_arrow),
              label: const Text('立即启动'),
            ),
          ],
        ),
      );
    }

    if (core.proxyGroups.isEmpty) {
      return const Center(child: Text('当前配置未包含可选策略组'));
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: core.proxyGroups.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final group = core.proxyGroups[index];
        return _ProxyGroupCard(group: group);
      },
    );
  }
}

class _ProxyGroupCard extends ConsumerWidget {
  const _ProxyGroupCard({required this.group});

  final ProxyGroupModel group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.name,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      Text(
                        '${group.type} · 当前: ${group.now}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: '一键测速',
                  onPressed: () => ref
                      .read(coreControllerProvider.notifier)
                      .testGroupDelays(group),
                  icon: const Icon(Icons.speed),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final node in group.all)
                  _ProxyNodeChip(
                    name: node,
                    selected: group.now == node,
                    delayMs: group.delays[node],
                    onTap: () => ref
                        .read(coreControllerProvider.notifier)
                        .selectProxy(group.name, node),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProxyNodeChip extends StatelessWidget {
  const _ProxyNodeChip({
    required this.name,
    required this.selected,
    required this.delayMs,
    required this.onTap,
  });

  final String name;
  final bool selected;
  final int? delayMs;
  final VoidCallback onTap;

  Color _delayColor(int ms) {
    if (ms < 0) return Colors.red;
    if (ms < 100) return Colors.green;
    if (ms < 250) return Colors.orange;
    return Colors.red;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: selected
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerHighest,
          border: Border.all(
            color: selected ? colorScheme.primary : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              name,
              style: TextStyle(
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            if (delayMs != null) ...[
              const SizedBox(width: 8),
              Text(
                delayMs! < 0 ? '超时' : '${delayMs}ms',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _delayColor(delayMs!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
