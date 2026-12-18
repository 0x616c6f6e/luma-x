import '../models/loon_plugin.dart';
import '../resolver/argument_resolver.dart';

/// Describes a rule skipped during Loon -> mihomo transpilation.
class SkippedRule {
  const SkippedRule({
    required this.pluginId,
    required this.lineNumber,
    required this.rawLine,
    required this.reason,
  });

  final String pluginId;
  final int lineNumber;
  final String rawLine;
  final String reason;
}

/// Output of transpiling all `[Rule]` entries from a [LoonPlugin].
class RuleTranspileResult {
  const RuleTranspileResult({
    required this.mihomoRules,
    this.skippedRules = const [],
    this.warnings = const [],
  });

  final List<String> mihomoRules;
  final List<SkippedRule> skippedRules;
  final List<String> warnings;
}

/// Transpiles Loon `[Rule]` definitions into mihomo-compatible rules.
class RuleTranspiler {
  const RuleTranspiler({
    this.argumentResolver = const ArgumentResolver(),
  });

  final ArgumentResolver argumentResolver;

  static const Set<String> _directSupportedTypes = {
    'DOMAIN',
    'DOMAIN-SUFFIX',
    'DOMAIN-KEYWORD',
    'DOMAIN-WILDCARD',
    'DOMAIN-REGEX',
    'IP-CIDR',
    'IP-CIDR6',
    'IP-ASN',
    'GEOIP',
    'GEOSITE',
    'SRC-IP-CIDR',
    'IN-PORT',
    'DST-PORT',
    'PROCESS-NAME',
    'RULE-SET',
  };

  static const Map<String, String> _typeAliases = {
    'DEST-PORT': 'DST-PORT',
  };

  static const Set<String> _logicTypes = {'AND', 'OR', 'NOT'};

  static const Set<String> _unsupportedTypes = {
    'FINAL',
    'URL-REGEX',
    'USER-AGENT',
    'PROTOCOL',
  };

  static const Set<String> _loonRejectVariants = {
    'REJECT-TINYGIF',
    'REJECT-IMG',
    'REJECT-DICT',
    'REJECT-ARRAY',
    'REJECT-NO-DROP',
  };

  RuleTranspileResult transpilePlugin(LoonPlugin plugin) {
    final mihomoRules = <String>[];
    final skippedRules = <SkippedRule>[];
    final warnings = <String>[];

    for (final entry in plugin.rawRules) {
      final resolved = argumentResolver.resolveString(entry.rawLine, plugin);
      for (final key in resolved.unresolvedKeys) {
        warnings.add(
          '[${plugin.metadata.name}] Line ${entry.lineNumber}: unresolved argument "{{{$key}}}".',
        );
      }

      final cleaned = _stripInlineComment(resolved.output).trim();
      if (cleaned.isEmpty) continue;

      final firstComma = cleaned.indexOf(',');
      if (firstComma <= 0) {
        skippedRules.add(
          SkippedRule(
            pluginId: plugin.id,
            lineNumber: entry.lineNumber,
            rawLine: entry.rawLine,
            reason: 'Malformed rule (missing comma separator).',
          ),
        );
        continue;
      }

      final rawType = cleaned.substring(0, firstComma).trim().toUpperCase();
      final mappedType = _typeAliases[rawType] ?? rawType;

      if (_unsupportedTypes.contains(mappedType)) {
        skippedRules.add(
          SkippedRule(
            pluginId: plugin.id,
            lineNumber: entry.lineNumber,
            rawLine: entry.rawLine,
            reason: mappedType == 'FINAL'
                ? 'FINAL rule is skipped to preserve base Clash MATCH rule.'
                : 'Rule type "$mappedType" is not supported in lightweight mihomo mode.',
          ),
        );
        continue;
      }

      if (_logicTypes.contains(mappedType)) {
        final transpiled = _transpileLogicRule(
          mappedType,
          cleaned.substring(firstComma + 1).trim(),
          plugin,
          entry,
          warnings,
        );
        if (transpiled != null) {
          mihomoRules.add(transpiled);
        } else {
          skippedRules.add(
            SkippedRule(
              pluginId: plugin.id,
              lineNumber: entry.lineNumber,
              rawLine: entry.rawLine,
              reason: 'Malformed compound logic rule "$mappedType".',
            ),
          );
        }
        continue;
      }

      if (!_directSupportedTypes.contains(mappedType)) {
        skippedRules.add(
          SkippedRule(
            pluginId: plugin.id,
            lineNumber: entry.lineNumber,
            rawLine: entry.rawLine,
            reason: 'Unknown or unsupported rule type "$rawType".',
          ),
        );
        continue;
      }

      final parts = cleaned.split(',').map((p) => p.trim()).toList();
      if (parts.length < 3) {
        skippedRules.add(
          SkippedRule(
            pluginId: plugin.id,
            lineNumber: entry.lineNumber,
            rawLine: entry.rawLine,
            reason: 'Rule must have at least TYPE,PAYLOAD,POLICY.',
          ),
        );
        continue;
      }

      final payload = parts[1];
      if (payload.isEmpty) {
        skippedRules.add(
          SkippedRule(
            pluginId: plugin.id,
            lineNumber: entry.lineNumber,
            rawLine: entry.rawLine,
            reason: 'Empty rule payload.',
          ),
        );
        continue;
      }

      final rawPolicy = parts[2];
      final policy = _resolvePolicy(rawPolicy, plugin, entry.lineNumber, warnings);
      final trailingFlags = parts.length > 3
          ? parts.sublist(3).where((f) => f.isNotEmpty).toList()
          : const <String>[];

      final normalizedFlags = <String>[];
      for (final flag in trailingFlags) {
        if (flag.toLowerCase() == 'no-resolve') {
          normalizedFlags.add('no-resolve');
        }
      }

      final rebuilt = <String>[mappedType, payload, policy, ...normalizedFlags];
      mihomoRules.add(rebuilt.join(','));
    }

    return RuleTranspileResult(
      mihomoRules: List.unmodifiable(mihomoRules),
      skippedRules: List.unmodifiable(skippedRules),
      warnings: List.unmodifiable(warnings),
    );
  }

  String? _transpileLogicRule(
    String logicType,
    String remainder,
    LoonPlugin plugin,
    LoonSectionEntry entry,
    List<String> warnings,
  ) {
    // Expect format: ((...)),POLICY
    final lastComma = _findTopLevelLastComma(remainder);
    if (lastComma <= 0) return null;

    var condition = remainder.substring(0, lastComma).trim();
    final rawPolicy = remainder.substring(lastComma + 1).trim();
    if (!condition.startsWith('(') || !condition.endsWith(')') || rawPolicy.isEmpty) {
      return null;
    }

    // Normalize DEST-PORT -> DST-PORT inside nested conditions.
    condition = condition.replaceAll(
      RegExp(r'\bDEST-PORT\b', caseSensitive: false),
      'DST-PORT',
    );

    final policy = _resolvePolicy(rawPolicy, plugin, entry.lineNumber, warnings);
    return '$logicType,$condition,$policy';
  }

  int _findTopLevelLastComma(String input) {
    var depth = 0;
    var lastComma = -1;
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (ch == '(') {
        depth++;
      } else if (ch == ')') {
        depth--;
      } else if (ch == ',' && depth == 0) {
        lastComma = i;
      }
    }
    return lastComma;
  }

  String _resolvePolicy(
    String rawPolicy,
    LoonPlugin plugin,
    int lineNumber,
    List<String> warnings,
  ) {
    // 1. Explicit user policy mapping (exact match first, then case-insensitive)
    if (plugin.policyMapping.containsKey(rawPolicy)) {
      return plugin.policyMapping[rawPolicy]!;
    }
    final upper = rawPolicy.toUpperCase();
    for (final entry in plugin.policyMapping.entries) {
      if (entry.key.toUpperCase() == upper) {
        return entry.value;
      }
    }

    // 2. Normalize Loon-specific REJECT-* variants to mihomo REJECT
    if (_loonRejectVariants.contains(upper)) {
      warnings.add(
        '[${plugin.metadata.name}] Line $lineNumber: normalized "$rawPolicy" to "REJECT".',
      );
      return 'REJECT';
    }

    return rawPolicy;
  }

  String _stripInlineComment(String line) {
    String? quote;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (quote != null) {
        if (ch == quote) quote = null;
        continue;
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
        continue;
      }
      if (ch == '#') {
        return line.substring(0, i);
      }
      if (ch == '/' && i + 1 < line.length && line[i + 1] == '/') {
        return line.substring(0, i);
      }
    }
    return line;
  }
}
