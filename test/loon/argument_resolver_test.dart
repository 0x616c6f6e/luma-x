import 'package:flutter_test/flutter_test.dart';
import 'package:luma_x/loon/loon.dart';

void main() {
  const parser = LoonPluginParser();
  const resolver = ArgumentResolver();

  group('ArgumentResolver', () {
    test('replaces placeholders using user overrides and defaults', () {
      const sample = '''
#!name = Param Test
[Argument]
domain = input, "default.example.com"
policy = select, "PROXY", "DIRECT"
[Rule]
DOMAIN, {{{domain}}}, {{{policy}}}
''';
      final plugin = parser.parse(
        sample,
        id: 'param-test',
        argumentValues: const {'policy': 'DIRECT'},
      );

      final result = resolver.resolveString(
        'DOMAIN, {{{domain}}}, {{{policy}}}, {{{missing}}}',
        plugin,
      );

      expect(result.output, 'DOMAIN, default.example.com, DIRECT, {{{missing}}}');
      expect(result.unresolvedKeys, ['missing']);
    });
  });
}
