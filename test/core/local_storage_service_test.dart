import 'package:flutter_test/flutter_test.dart';
import 'package:luma_x/core/models/proxy_models.dart';
import 'package:luma_x/core/storage/local_storage_service.dart';
import 'package:luma_x/loon/loon.dart';
import 'package:luma_x/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('LocalStorageService', () {
    late LocalStorageService storage;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      storage = LocalStorageService(prefs);
    });

    test('persists and restores AppSettings', () async {
      const saved = AppSettings(
        externalController: '127.0.0.1:19090',
        mihomoExecutablePath: r'C:\tools\mihomo.exe',
        preferMockMode: true,
        githubMirrorPrefix: 'https://gh-proxy.com/',
        enableTun: true,
        memoryConservativeGeoData: false,
      );

      await storage.saveSettings(saved);
      final restored = storage.loadSettings();

      expect(restored, isNotNull);
      expect(restored!.externalController, '127.0.0.1:19090');
      expect(restored.mihomoExecutablePath, r'C:\tools\mihomo.exe');
      expect(restored.preferMockMode, isTrue);
      expect(restored.githubMirrorPrefix, 'https://gh-proxy.com/');
      expect(restored.enableTun, isTrue);
      expect(restored.memoryConservativeGeoData, isFalse);
    });

    test('persists and restores Clash profiles and active selection', () async {
      final profilesState = ProfilesState(
        profiles: [
          ClashProfile(
            id: 'p1',
            name: 'Profile 1',
            yamlContent: 'mode: rule\nrules: []\n',
            updatedAt: DateTime.utc(2026, 12, 18),
          ),
          const ClashProfile(
            id: 'p2',
            name: 'Profile 2',
            yamlContent: 'mode: global\nrules: []\n',
            url: 'https://example.com/sub.yaml',
          ),
        ],
        activeProfileId: 'p2',
      );

      await storage.saveProfiles(profilesState);
      final restored = storage.loadProfiles();

      expect(restored, isNotNull);
      expect(restored!.profiles, hasLength(2));
      expect(restored.activeProfileId, 'p2');
      expect(restored.activeProfile?.url, 'https://example.com/sub.yaml');
    });

    test('persists and restores Loon plugins with arguments & policy mappings',
        () async {
      const parser = LoonPluginParser();
      final plugin = parser.parse(
        '''
#!name = Persistence Plugin
[Argument]
policy = select, "PROXY", "DIRECT"
[Rule]
DOMAIN-SUFFIX, example.com, {{{policy}}}
''',
        id: 'plug-1',
        enabled: false,
        priority: 3,
        argumentValues: const {'policy': 'DIRECT'},
        policyMapping: const {'PROXY': '🚀 节点选择'},
      );

      await storage.savePlugins([plugin]);
      final restored = storage.loadPlugins();

      expect(restored, isNotNull);
      expect(restored!, hasLength(1));
      expect(restored.first.id, 'plug-1');
      expect(restored.first.metadata.name, 'Persistence Plugin');
      expect(restored.first.enabled, isFalse);
      expect(restored.first.priority, 3);
      expect(restored.first.argumentValues, const {'policy': 'DIRECT'});
      expect(restored.first.policyMapping, const {'PROXY': '🚀 节点选择'});
    });
  });
}
