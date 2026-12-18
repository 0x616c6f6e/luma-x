import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

import '../models/loon_plugin.dart';
import '../transpiler/rule_transpiler.dart';

/// Runtime overrides applied when compiling the final mihomo `runtime.yaml`.
class RuntimeOverrideOptions {
  const RuntimeOverrideOptions({
    this.enableTun = true,
    this.tunStack = 'gvisor',
    this.externalController = '127.0.0.1:9090',
    this.memoryConservativeGeoData = true,
    this.deduplicateRules = true,
  });

  final bool enableTun;
  final String tunStack;
  final String? externalController;

  /// Sets `geodata-loader: memconservative` to stay under iOS 50MB limit.
  final bool memoryConservativeGeoData;
  final bool deduplicateRules;
}

/// Output of merging a base Clash/mihomo config with enabled Loon plugins.
class ConfigMergeResult {
  const ConfigMergeResult({
    required this.yamlContent,
    required this.injectedRules,
    this.skippedRules = const [],
    this.warnings = const [],
  });

  final String yamlContent;
  final List<String> injectedRules;
  final List<SkippedRule> skippedRules;
  final List<String> warnings;
}

/// Merges a base Clash/mihomo YAML profile, enabled [LoonPlugin]s, and
/// [RuntimeOverrideOptions] into a runnable mihomo configuration.
class ConfigMerger {
  const ConfigMerger({
    this.transpiler = const RuleTranspiler(),
  });

  final RuleTranspiler transpiler;

  ConfigMergeResult merge({
    required String baseYaml,
    required List<LoonPlugin> plugins,
    RuntimeOverrideOptions options = const RuntimeOverrideOptions(),
  }) {
    final parsed = loadYaml(baseYaml);
    if (parsed is! YamlMap) {
      throw const FormatException('Base Clash configuration must be a YAML mapping.');
    }

    // 1. Collect and sort enabled plugins by priority ascending.
    final activePlugins = plugins.where((p) => p.enabled).toList()
      ..sort((a, b) => a.priority.compareTo(b.priority));

    final injectedRules = <String>[];
    final skippedRules = <SkippedRule>[];
    final warnings = <String>[];

    for (final plugin in activePlugins) {
      final result = transpiler.transpilePlugin(plugin);
      injectedRules.addAll(result.mihomoRules);
      skippedRules.addAll(result.skippedRules);
      warnings.addAll(result.warnings);
    }

    // 2. Read existing base rules.
    final baseRulesNode = parsed['rules'];
    final existingRules = <String>[];
    if (baseRulesNode is YamlList) {
      for (final item in baseRulesNode) {
        if (item != null) {
          existingRules.add(item.toString());
        }
      }
    }

    // 3. Prepend Loon plugin rules ahead of base rules so plugin routing takes precedence.
    final mergedRules = <String>[];
    final seen = <String>{};

    void addRule(String rule) {
      if (options.deduplicateRules) {
        if (seen.add(rule)) {
          mergedRules.add(rule);
        }
      } else {
        mergedRules.add(rule);
      }
    }

    for (final rule in injectedRules) {
      addRule(rule);
    }
    for (final rule in existingRules) {
      addRule(rule);
    }

    // 4. Apply edits via YamlEditor to preserve unrelated base config sections.
    final editor = YamlEditor(baseYaml);
    editor.update(['rules'], mergedRules);

    if (options.memoryConservativeGeoData) {
      editor.update(['geodata-loader'], 'memconservative');
    }

    if (options.externalController != null &&
        options.externalController!.isNotEmpty) {
      editor.update(['external-controller'], options.externalController);
    }

    if (options.enableTun) {
      final existingTun = parsed['tun'];
      final tunMap = <String, Object?>{
        if (existingTun is YamlMap)
          for (final entry in existingTun.entries)
            entry.key.toString(): _toPlainValue(entry.value),
        'enable': true,
        'stack': options.tunStack,
        'auto-route': false,
        'auto-detect-interface': false,
      };
      editor.update(['tun'], tunMap);
    }

    return ConfigMergeResult(
      yamlContent: editor.toString(),
      injectedRules: List.unmodifiable(injectedRules),
      skippedRules: List.unmodifiable(skippedRules),
      warnings: List.unmodifiable(warnings),
    );
  }

  Object? _toPlainValue(Object? value) {
    if (value is YamlMap) {
      return {
        for (final entry in value.entries)
          entry.key.toString(): _toPlainValue(entry.value),
      };
    }
    if (value is YamlList) {
      return value.map(_toPlainValue).toList();
    }
    return value;
  }
}
