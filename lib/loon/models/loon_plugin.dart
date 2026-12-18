import 'package:equatable/equatable.dart';

/// Metadata parsed from Loon `#!key = value` header directives.
class LoonPluginMetadata extends Equatable {
  const LoonPluginMetadata({
    required this.name,
    this.desc = '',
    this.author = '',
    this.homepage = '',
    this.icon = '',
    this.openUrl = '',
    this.date = '',
    this.tags = const [],
    this.systems = const [],
    this.rawHeaders = const {},
  });

  final String name;
  final String desc;
  final String author;
  final String homepage;
  final String icon;
  final String openUrl;
  final String date;
  final List<String> tags;
  final List<String> systems;
  final Map<String, String> rawHeaders;

  @override
  List<Object?> get props => [
        name,
        desc,
        author,
        homepage,
        icon,
        openUrl,
        date,
        tags,
        systems,
        rawHeaders,
      ];
}

/// Supported Loon `[Argument]` UI control types.
enum LoonArgumentType {
  switchType,
  select,
  input,
}

/// A user-configurable parameter declared in Loon's `[Argument]` section.
class LoonArgument extends Equatable {
  const LoonArgument({
    required this.key,
    required this.type,
    required this.defaultValue,
    this.options = const [],
    this.tag = '',
    this.desc = '',
  });

  final String key;
  final LoonArgumentType type;
  final String defaultValue;

  /// Available choices when [type] is [LoonArgumentType.select].
  final List<String> options;
  final String tag;
  final String desc;

  @override
  List<Object?> get props => [key, type, defaultValue, options, tag, desc];
}

/// Raw entry preserved with source line information for diagnostics.
class LoonSectionEntry extends Equatable {
  const LoonSectionEntry({
    required this.section,
    required this.rawLine,
    required this.lineNumber,
  });

  final String section;
  final String rawLine;
  final int lineNumber;

  @override
  List<Object?> get props => [section, rawLine, lineNumber];
}

/// Summary of what is supported vs skipped in lightweight mode.
class CompatibilityReport extends Equatable {
  const CompatibilityReport({
    this.rawRuleCount = 0,
    this.skippedRewriteCount = 0,
    this.skippedMitmCount = 0,
    this.skippedScriptCount = 0,
    this.skippedGeneralCount = 0,
    this.warnings = const [],
  });

  final int rawRuleCount;
  final int skippedRewriteCount;
  final int skippedMitmCount;
  final int skippedScriptCount;
  final int skippedGeneralCount;
  final List<String> warnings;

  bool get hasSkippedFeatures =>
      skippedRewriteCount > 0 ||
      skippedMitmCount > 0 ||
      skippedScriptCount > 0 ||
      skippedGeneralCount > 0;

  @override
  List<Object?> get props => [
        rawRuleCount,
        skippedRewriteCount,
        skippedMitmCount,
        skippedScriptCount,
        skippedGeneralCount,
        warnings,
      ];
}

/// Complete representation of a parsed Loon `.plugin` / `.lpx` file.
class LoonPlugin extends Equatable {
  const LoonPlugin({
    required this.id,
    required this.metadata,
    required this.rawContent,
    this.sourceUrl,
    this.enabled = true,
    this.priority = 0,
    this.arguments = const [],
    this.argumentValues = const {},
    this.policyMapping = const {},
    this.rawRules = const [],
    this.compatibility = const CompatibilityReport(),
  });

  final String id;
  final String? sourceUrl;
  final bool enabled;

  /// Lower number means higher priority (rules placed closer to top of `rules:`).
  final int priority;
  final LoonPluginMetadata metadata;
  final List<LoonArgument> arguments;

  /// User-configured values for [arguments], keyed by [LoonArgument.key].
  final Map<String, String> argumentValues;

  /// Maps Loon policy names (e.g. `PROXY`, `广告拦截`) to target Clash policy groups.
  final Map<String, String> policyMapping;
  final List<LoonSectionEntry> rawRules;
  final CompatibilityReport compatibility;
  final String rawContent;

  /// Effective value for [key], falling back to the argument's default value.
  String? effectiveArgumentValue(String key) {
    if (argumentValues.containsKey(key)) {
      return argumentValues[key];
    }
    for (final arg in arguments) {
      if (arg.key == key) {
        return arg.defaultValue;
      }
    }
    return null;
  }

  LoonPlugin copyWith({
    String? id,
    String? sourceUrl,
    bool? enabled,
    int? priority,
    LoonPluginMetadata? metadata,
    List<LoonArgument>? arguments,
    Map<String, String>? argumentValues,
    Map<String, String>? policyMapping,
    List<LoonSectionEntry>? rawRules,
    CompatibilityReport? compatibility,
    String? rawContent,
  }) {
    return LoonPlugin(
      id: id ?? this.id,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      enabled: enabled ?? this.enabled,
      priority: priority ?? this.priority,
      metadata: metadata ?? this.metadata,
      arguments: arguments ?? this.arguments,
      argumentValues: argumentValues ?? this.argumentValues,
      policyMapping: policyMapping ?? this.policyMapping,
      rawRules: rawRules ?? this.rawRules,
      compatibility: compatibility ?? this.compatibility,
      rawContent: rawContent ?? this.rawContent,
    );
  }

  @override
  List<Object?> get props => [
        id,
        sourceUrl,
        enabled,
        priority,
        metadata,
        arguments,
        argumentValues,
        policyMapping,
        rawRules,
        compatibility,
        rawContent,
      ];
}
