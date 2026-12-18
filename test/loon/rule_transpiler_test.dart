import 'package:flutter_test/flutter_test.dart';
import 'package:luma_x/loon/loon.dart';

void main() {
  const parser = LoonPluginParser();
  const transpiler = RuleTranspiler();

  group('RuleTranspiler', () {
    test('transpiles rules, maps policies, normalizes reject & logic rules', () {
      const sample = '''
#!name = Transpile Test
[Argument]
target = select, "PROXY", "DIRECT"

[Rule]
DOMAIN-SUFFIX, google.com, {{{target}}} # inline comment
DEST-PORT, 443, PROXY
IP-CIDR, 1.1.1.0/24, PROXY, no-resolve
DOMAIN, tracker.example.com, REJECT-TINYGIF
AND, ((DOMAIN-SUFFIX, example.com), (DEST-PORT, 8443)), PROXY
URL-REGEX, ^https://ads\\.example\\.com, REJECT
FINAL, PROXY
''';
      final plugin = parser.parse(
        sample,
        id: 'transpile-test',
        policyMapping: const {'PROXY': '🚀 节点选择'},
      );

      final result = transpiler.transpilePlugin(plugin);

      expect(result.mihomoRules, [
        'DOMAIN-SUFFIX,google.com,🚀 节点选择',
        'DST-PORT,443,🚀 节点选择',
        'IP-CIDR,1.1.1.0/24,🚀 节点选择,no-resolve',
        'DOMAIN,tracker.example.com,REJECT',
        'AND,((DOMAIN-SUFFIX, example.com), (DST-PORT, 8443)),🚀 节点选择',
      ]);

      expect(result.skippedRules, hasLength(2));
      expect(result.skippedRules[0].rawLine, contains('URL-REGEX'));
      expect(result.skippedRules[1].rawLine, contains('FINAL'));
      expect(result.warnings, hasLength(1));
      expect(result.warnings.first, contains('REJECT-TINYGIF'));
    });
  });
}
