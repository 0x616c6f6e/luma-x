import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../loon/loon.dart';
import '../../providers/app_providers.dart';

class PluginDetailPage extends ConsumerWidget {
  const PluginDetailPage({super.key, required this.pluginId});

  final String pluginId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plugins = ref.watch(loonPluginsProvider);
    final plugin = plugins.cast<LoonPlugin?>().firstWhere(
          (p) => p?.id == pluginId,
          orElse: () => null,
        );

    if (plugin == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('插件详情')),
        body: const Center(child: Text('插件不存在或已被删除')),
      );
    }

    final activeProfile = ref.watch(profilesProvider).activeProfile;
    final availableGroups =
        activeProfile?.extractProxyGroupNames() ?? const ['DIRECT', 'REJECT'];

    const transpiler = RuleTranspiler();
    final transpileResult = transpiler.transpilePlugin(plugin);
    final referencedPolicies = _extractReferencedPolicies(plugin);
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(plugin.metadata.name),
        actions: [
          IconButton(
            tooltip: '删除插件',
            icon: const Icon(Icons.delete_outline),
            onPressed: () {
              ref.read(loonPluginsProvider.notifier).removePlugin(plugin.id);
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Metadata & Compatibility Report
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plugin.metadata.desc.isEmpty
                        ? '无描述信息'
                        : plugin.metadata.desc,
                  ),
                  const SizedBox(height: 10),
                  if (plugin.compatibility.hasSkippedFeatures)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '轻量模式兼容说明：已生效 ${transpileResult.mihomoRules.length} 条分流规则；'
                        '已跳过 [Rewrite] ${plugin.compatibility.skippedRewriteCount} 条、'
                        '[MITM] ${plugin.compatibility.skippedMitmCount} 条、'
                        '[Script] ${plugin.compatibility.skippedScriptCount} 条。',
                        style: TextStyle(color: colorScheme.onTertiaryContainer),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 2. Dynamic [Argument] Form
          if (plugin.arguments.isNotEmpty) ...[
            Text(
              '插件参数 ([Argument])',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    for (final arg in plugin.arguments) ...[
                      _ArgumentField(plugin: plugin, argument: arg),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // 3. Policy Mapping to Active Clash Profile
          if (referencedPolicies.isNotEmpty) ...[
            Text(
              '策略组映射 (Loon → 当前 Clash 配置)',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    for (final loonPolicy in referencedPolicies) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              loonPolicy,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w500),
                            ),
                          ),
                          const Icon(Icons.arrow_forward, size: 16),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey(
                                '${plugin.id}-$loonPolicy-${plugin.policyMapping[loonPolicy]}',
                              ),
                              initialValue: availableGroups.contains(
                                      plugin.policyMapping[loonPolicy])
                                  ? plugin.policyMapping[loonPolicy]
                                  : null,
                              hint: Text('保持原值 ($loonPolicy)'),
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: [
                                for (final group in availableGroups)
                                  DropdownMenuItem(
                                    value: group,
                                    child: Text(group),
                                  ),
                              ],
                              onChanged: (selected) {
                                if (selected != null) {
                                  ref
                                      .read(loonPluginsProvider.notifier)
                                      .updatePolicyMapping(
                                        plugin.id,
                                        loonPolicy,
                                        selected,
                                      );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // 4. Transpiled Mihomo Rules Preview
          Text(
            '转译后的 Mihomo 规则预览 (${transpileResult.mihomoRules.length} 条)',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: transpileResult.mihomoRules.isEmpty
                  ? const Text('无可用规则')
                  : SelectableText(
                      transpileResult.mihomoRules.join('\n'),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                        height: 1.5,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  /// Collects unique non-builtin policy names referenced in `[Rule]`.
  List<String> _extractReferencedPolicies(LoonPlugin plugin) {
    const resolver = ArgumentResolver();
    final policies = <String>{};
    const builtins = {
      'DIRECT',
      'REJECT',
      'REJECT-DROP',
      'REJECT-TINYGIF',
      'REJECT-IMG',
      'REJECT-DICT',
      'REJECT-ARRAY',
      'REJECT-NO-DROP',
    };

    for (final entry in plugin.rawRules) {
      final line = resolver.resolveString(entry.rawLine, plugin).output.trim();
      final parts = line.split(',').map((e) => e.trim()).toList();
      if (parts.length < 3) continue;
      final candidate = parts[2];
      if (candidate.isNotEmpty &&
          !candidate.startsWith('(') &&
          !builtins.contains(candidate.toUpperCase())) {
        policies.add(candidate);
      }
    }
    return policies.toList();
  }
}

class _ArgumentField extends ConsumerWidget {
  const _ArgumentField({
    required this.plugin,
    required this.argument,
  });

  final LoonPlugin plugin;
  final LoonArgument argument;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentValue =
        plugin.effectiveArgumentValue(argument.key) ?? argument.defaultValue;
    final label = argument.tag.isNotEmpty ? argument.tag : argument.key;

    switch (argument.type) {
      case LoonArgumentType.switchType:
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          subtitle: argument.desc.isNotEmpty ? Text(argument.desc) : null,
          value: currentValue.toLowerCase() == 'true',
          onChanged: (val) => ref
              .read(loonPluginsProvider.notifier)
              .updateArgumentValue(plugin.id, argument.key, val.toString()),
        );
      case LoonArgumentType.select:
        final options = argument.options.isEmpty
            ? [currentValue]
            : argument.options;
        final safeValue =
            options.contains(currentValue) ? currentValue : options.first;
        return DropdownButtonFormField<String>(
          key: ValueKey('${plugin.id}-${argument.key}-$safeValue'),
          initialValue: safeValue,
          decoration: InputDecoration(
            labelText: label,
            helperText: argument.desc.isNotEmpty ? argument.desc : null,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final opt in options)
              DropdownMenuItem(value: opt, child: Text(opt)),
          ],
          onChanged: (val) {
            if (val != null) {
              ref
                  .read(loonPluginsProvider.notifier)
                  .updateArgumentValue(plugin.id, argument.key, val);
            }
          },
        );
      case LoonArgumentType.input:
        return TextFormField(
          initialValue: currentValue,
          decoration: InputDecoration(
            labelText: label,
            helperText: argument.desc.isNotEmpty ? argument.desc : null,
            border: const OutlineInputBorder(),
          ),
          onChanged: (val) => ref
              .read(loonPluginsProvider.notifier)
              .updateArgumentValue(plugin.id, argument.key, val),
        );
    }
  }
}
