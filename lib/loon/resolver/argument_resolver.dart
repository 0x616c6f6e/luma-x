import '../models/loon_plugin.dart';

/// Result of resolving `{{{key}}}` placeholders in a template string.
class ArgumentResolveResult {
  const ArgumentResolveResult({
    required this.output,
    this.unresolvedKeys = const [],
  });

  final String output;
  final List<String> unresolvedKeys;
}

/// Resolves Loon `{{{key}}}` placeholders using plugin argument values
/// and declared defaults.
class ArgumentResolver {
  const ArgumentResolver();

  static final RegExp _placeholderPattern = RegExp(r'\{\{\{\s*([^{}]+?)\s*\}\}\}');

  ArgumentResolveResult resolveString(
    String input,
    LoonPlugin plugin,
  ) {
    final unresolved = <String>{};

    final output = input.replaceAllMapped(_placeholderPattern, (match) {
      final key = match.group(1)!.trim();
      final value = plugin.effectiveArgumentValue(key);
      if (value == null) {
        unresolved.add(key);
        return match.group(0)!;
      }
      return value;
    });

    return ArgumentResolveResult(
      output: output,
      unresolvedKeys: List.unmodifiable(unresolved),
    );
  }
}
