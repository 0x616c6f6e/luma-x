import '../models/loon_plugin.dart';

/// Parses Loon `.plugin` / `.lpx` files into [LoonPlugin] models.
class LoonPluginParser {
  const LoonPluginParser();

  static final RegExp _headerPattern = RegExp(r'^#!([A-Za-z0-9_-]+)\s*=\s*(.*)$');
  static final RegExp _sectionPattern = RegExp(r'^\[([A-Za-z0-9_-]+)\]\s*$');

  LoonPlugin parse(
    String content, {
    required String id,
    String? sourceUrl,
    bool enabled = true,
    int priority = 0,
    Map<String, String> argumentValues = const {},
    Map<String, String> policyMapping = const {},
  }) {
    final normalized = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');

    final headers = <String, String>{};
    final arguments = <LoonArgument>[];
    final rawRules = <LoonSectionEntry>[];
    final warnings = <String>[];

    var skippedRewrite = 0;
    var skippedMitm = 0;
    var skippedScript = 0;
    var skippedGeneral = 0;

    String? currentSection;

    for (var i = 0; i < lines.length; i++) {
      final lineNumber = i + 1;
      final trimmed = lines[i].trim();
      if (trimmed.isEmpty) continue;

      // 1. Metadata directives (`#!key = value`)
      final headerMatch = _headerPattern.firstMatch(trimmed);
      if (headerMatch != null) {
        final key = headerMatch.group(1)!.trim().toLowerCase();
        final value = headerMatch.group(2)!.trim();
        headers[key] = value;
        continue;
      }

      // 2. Skip standard comments
      if (trimmed.startsWith('#') ||
          trimmed.startsWith('//') ||
          trimmed.startsWith(';')) {
        continue;
      }

      // 3. Section header (`[Rule]`, `[Argument]`, etc.)
      final sectionMatch = _sectionPattern.firstMatch(trimmed);
      if (sectionMatch != null) {
        currentSection = sectionMatch.group(1)!.trim().toLowerCase();
        continue;
      }

      if (currentSection == null) {
        warnings.add('Line $lineNumber: content outside any section was ignored.');
        continue;
      }

      switch (currentSection) {
        case 'argument':
          final parsedArg = _parseArgumentLine(trimmed, lineNumber, warnings);
          if (parsedArg != null) {
            arguments.add(parsedArg);
          }
          break;
        case 'rule':
          rawRules.add(
            LoonSectionEntry(
              section: 'Rule',
              rawLine: trimmed,
              lineNumber: lineNumber,
            ),
          );
          break;
        case 'rewrite':
          skippedRewrite++;
          break;
        case 'mitm':
          skippedMitm++;
          break;
        case 'script':
          skippedScript++;
          break;
        case 'general':
          skippedGeneral++;
          break;
        default:
          warnings.add(
            'Line $lineNumber: unsupported section [$currentSection] ignored.',
          );
          break;
      }
    }

    final metadata = LoonPluginMetadata(
      name: headers['name']?.isNotEmpty == true ? headers['name']! : id,
      desc: headers['desc'] ?? '',
      author: headers['author'] ?? '',
      homepage: headers['homepage'] ?? '',
      icon: headers['icon'] ?? '',
      openUrl: headers['openurl'] ?? '',
      date: headers['date'] ?? '',
      tags: _splitCsv(headers['tag']),
      systems: _splitCsv(headers['system']),
      rawHeaders: Map.unmodifiable(headers),
    );

    final compatibility = CompatibilityReport(
      rawRuleCount: rawRules.length,
      skippedRewriteCount: skippedRewrite,
      skippedMitmCount: skippedMitm,
      skippedScriptCount: skippedScript,
      skippedGeneralCount: skippedGeneral,
      warnings: List.unmodifiable(warnings),
    );

    return LoonPlugin(
      id: id,
      sourceUrl: sourceUrl,
      enabled: enabled,
      priority: priority,
      metadata: metadata,
      arguments: List.unmodifiable(arguments),
      argumentValues: Map.unmodifiable(argumentValues),
      policyMapping: Map.unmodifiable(policyMapping),
      rawRules: List.unmodifiable(rawRules),
      compatibility: compatibility,
      rawContent: content,
    );
  }

  LoonArgument? _parseArgumentLine(
    String line,
    int lineNumber,
    List<String> warnings,
  ) {
    final eqIndex = line.indexOf('=');
    if (eqIndex <= 0) {
      warnings.add('Line $lineNumber: invalid [Argument] syntax "$line".');
      return null;
    }

    final key = line.substring(0, eqIndex).trim();
    final rhs = line.substring(eqIndex + 1).trim();
    final tokens = splitRespectingQuotes(rhs);
    if (tokens.isEmpty) {
      warnings.add('Line $lineNumber: empty [Argument] definition for "$key".');
      return null;
    }

    final rawType = tokens.first.trim().toLowerCase();
    final LoonArgumentType type;
    switch (rawType) {
      case 'switch':
        type = LoonArgumentType.switchType;
        break;
      case 'select':
        type = LoonArgumentType.select;
        break;
      case 'input':
        type = LoonArgumentType.input;
        break;
      default:
        warnings.add(
          'Line $lineNumber: unknown [Argument] type "$rawType" for "$key".',
        );
        return null;
    }

    final positionalValues = <String>[];
    var tag = '';
    var desc = '';

    for (var i = 1; i < tokens.length; i++) {
      final token = tokens[i].trim();
      if (token.isEmpty) continue;

      final kv = _tryParseNamedParam(token);
      if (kv != null) {
        if (kv.$1 == 'tag') {
          tag = _unquote(kv.$2);
          continue;
        }
        if (kv.$1 == 'desc') {
          desc = _unquote(kv.$2);
          continue;
        }
      }
      positionalValues.add(_unquote(token));
    }

    switch (type) {
      case LoonArgumentType.switchType:
        final def = positionalValues.isNotEmpty
            ? positionalValues.first.toLowerCase()
            : 'false';
        return LoonArgument(
          key: key,
          type: type,
          defaultValue: def == 'true' ? 'true' : 'false',
          tag: tag,
          desc: desc,
        );
      case LoonArgumentType.select:
        final def = positionalValues.isNotEmpty ? positionalValues.first : '';
        return LoonArgument(
          key: key,
          type: type,
          defaultValue: def,
          options: List.unmodifiable(positionalValues),
          tag: tag,
          desc: desc,
        );
      case LoonArgumentType.input:
        final def = positionalValues.isNotEmpty ? positionalValues.first : '';
        return LoonArgument(
          key: key,
          type: type,
          defaultValue: def,
          tag: tag,
          desc: desc,
        );
    }
  }

  /// Splits a comma-separated string while keeping quoted segments intact.
  static List<String> splitRespectingQuotes(String input) {
    final result = <String>[];
    final buffer = StringBuffer();
    String? activeQuote;

    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (activeQuote != null) {
        if (ch == r'\' && i + 1 < input.length) {
          buffer.write(input[++i]);
        } else if (ch == activeQuote) {
          buffer.write(ch);
          activeQuote = null;
        } else {
          buffer.write(ch);
        }
      } else {
        if (ch == '"' || ch == "'") {
          activeQuote = ch;
          buffer.write(ch);
        } else if (ch == ',') {
          result.add(buffer.toString().trim());
          buffer.clear();
        } else {
          buffer.write(ch);
        }
      }
    }

    if (buffer.isNotEmpty) {
      result.add(buffer.toString().trim());
    }
    return result;
  }

  (String, String)? _tryParseNamedParam(String token) {
    final eqIndex = token.indexOf('=');
    if (eqIndex <= 0) return null;
    final name = token.substring(0, eqIndex).trim().toLowerCase();
    if (name != 'tag' && name != 'desc') return null;
    final value = token.substring(eqIndex + 1).trim();
    return (name, value);
  }

  String _unquote(String value) {
    final trimmed = value.trim();
    if (trimmed.length >= 2) {
      final first = trimmed[0];
      final last = trimmed[trimmed.length - 1];
      if ((first == '"' && last == '"') || (first == "'" && last == "'")) {
        return trimmed.substring(1, trimmed.length - 1);
      }
    }
    return trimmed;
  }

  List<String> _splitCsv(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    return List.unmodifiable(
      raw
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty),
    );
  }
}
