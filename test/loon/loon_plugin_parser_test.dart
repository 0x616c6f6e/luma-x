import 'package:flutter_test/flutter_test.dart';
import 'package:luma_x/loon/loon.dart';

void main() {
  const parser = LoonPluginParser();

  group('LoonPluginParser', () {
    test('parses metadata, arguments, rules, and compatibility report', () {
      const sample = '''
#!name = 示例去广告与分流
#!desc = 用于验证 Loon 插件解析器
#!author = LumaX
#!homepage = https://example.com
#!icon = https://example.com/icon.png
#!tag = 去广告, 分流
#!system = iOS, macOS

[Argument]
enable_ad = switch, true, tag = 开启广告拦截, desc = 控制是否拦截广告
policy = select, "PROXY", "DIRECT", "日本, 节点", tag = 目标策略, desc = 选择分流策略
custom_domain = input, "ads.example.com", tag = 自定义域名

[Rule]
DOMAIN, {{{custom_domain}}}, REJECT
DOMAIN-SUFFIX, doubleclick.net, REJECT-TINYGIF
IP-CIDR, 198.18.0.0/16, {{{policy}}}, no-resolve

[Rewrite]
^https?:\\/\\/ad\\.example\\.com\\/ reject-dict

[Script]
http-response ^https?:\\/\\/api\\.example\\.com\\/ script-path=https://example.com/a.js

[MITM]
hostname = api.example.com
''';

      final plugin = parser.parse(sample, id: 'sample-plugin');

      expect(plugin.metadata.name, '示例去广告与分流');
      expect(plugin.metadata.author, 'LumaX');
      expect(plugin.metadata.tags, ['去广告', '分流']);
      expect(plugin.metadata.systems, ['iOS', 'macOS']);

      expect(plugin.arguments, hasLength(3));
      expect(plugin.arguments[0].key, 'enable_ad');
      expect(plugin.arguments[0].type, LoonArgumentType.switchType);
      expect(plugin.arguments[0].defaultValue, 'true');
      expect(plugin.arguments[0].tag, '开启广告拦截');

      expect(plugin.arguments[1].key, 'policy');
      expect(plugin.arguments[1].type, LoonArgumentType.select);
      expect(plugin.arguments[1].defaultValue, 'PROXY');
      expect(plugin.arguments[1].options, ['PROXY', 'DIRECT', '日本, 节点']);

      expect(plugin.arguments[2].key, 'custom_domain');
      expect(plugin.arguments[2].type, LoonArgumentType.input);
      expect(plugin.arguments[2].defaultValue, 'ads.example.com');

      expect(plugin.rawRules, hasLength(3));
      expect(plugin.compatibility.rawRuleCount, 3);
      expect(plugin.compatibility.skippedRewriteCount, 1);
      expect(plugin.compatibility.skippedScriptCount, 1);
      expect(plugin.compatibility.skippedMitmCount, 1);
      expect(plugin.compatibility.hasSkippedFeatures, isTrue);
    });
  });
}
