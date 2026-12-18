import 'package:flutter_test/flutter_test.dart';
import 'package:luma_x/loon/loon.dart';
import 'package:yaml/yaml.dart';

void main() {
  const parser = LoonPluginParser();
  const merger = ConfigMerger();

  group('ConfigMerger', () {
    test('prepends enabled plugin rules by priority and applies iOS overrides', () {
      const baseYaml = '''
port: 7890
mode: rule
proxies: []
proxy-groups:
  - name: 🚀 节点选择
    type: select
    proxies:
      - DIRECT
rules:
  - DOMAIN-SUFFIX, apple.com, DIRECT
  - MATCH, 🚀 节点选择
''';

      final highPriority = parser.parse(
        '''
#!name = High Priority
[Rule]
DOMAIN, ad.example.com, REJECT
''',
        id: 'p1',
        priority: 1,
      );

      final lowPriority = parser.parse(
        '''
#!name = Low Priority
[Rule]
DOMAIN, ad.example.com, REJECT
DOMAIN-SUFFIX, openai.com, PROXY
''',
        id: 'p2',
        priority: 10,
        policyMapping: const {'PROXY': '🚀 节点选择'},
      );

      final disabledPlugin = parser.parse(
        '''
#!name = Disabled
[Rule]
DOMAIN, ignored.example.com, REJECT
''',
        id: 'p3',
        enabled: false,
        priority: 0,
      );

      final merged = merger.merge(
        baseYaml: baseYaml,
        plugins: [lowPriority, disabledPlugin, highPriority],
      );

      final doc = loadYaml(merged.yamlContent) as YamlMap;
      final rules = (doc['rules'] as YamlList).cast<String>().toList();

      // Deduplicated & ordered: highPriority -> lowPriority -> base rules
      expect(rules, [
        'DOMAIN,ad.example.com,REJECT',
        'DOMAIN-SUFFIX,openai.com,🚀 节点选择',
        'DOMAIN-SUFFIX, apple.com, DIRECT',
        'MATCH, 🚀 节点选择',
      ]);

      expect(doc['geodata-loader'], 'memconservative');
      expect(doc['external-controller'], '127.0.0.1:9090');
      expect((doc['tun'] as YamlMap)['enable'], isTrue);
      expect((doc['tun'] as YamlMap)['stack'], 'gvisor');
    });
  });
}
