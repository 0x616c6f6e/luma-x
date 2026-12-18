import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../loon/loon.dart';
import '../../providers/app_providers.dart';
import '../models/proxy_models.dart';

/// Persists settings, Clash profiles, and Loon plugins using [SharedPreferences].
class LocalStorageService {
  LocalStorageService(this._prefs);

  final SharedPreferences? _prefs;

  static const _settingsKey = 'lumax.settings.v1';
  static const _profilesKey = 'lumax.profiles.v1';
  static const _activeProfileKey = 'lumax.active_profile.v1';
  static const _pluginsKey = 'lumax.loon_plugins.v1';

  // --- Settings ---

  AppSettings? loadSettings() {
    final raw = _prefs?.getString(_settingsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return AppSettings(
        externalController:
            map['externalController'] as String? ?? const AppSettings().externalController,
        mihomoExecutablePath: map['mihomoExecutablePath'] as String? ?? '',
        preferMockMode: map['preferMockMode'] as bool? ?? false,
        githubMirrorPrefix: map['githubMirrorPrefix'] as String? ?? '',
        enableTun: map['enableTun'] as bool? ?? false,
        memoryConservativeGeoData:
            map['memoryConservativeGeoData'] as bool? ?? true,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    await _prefs?.setString(
      _settingsKey,
      jsonEncode({
        'externalController': settings.externalController,
        'mihomoExecutablePath': settings.mihomoExecutablePath,
        'preferMockMode': settings.preferMockMode,
        'githubMirrorPrefix': settings.githubMirrorPrefix,
        'enableTun': settings.enableTun,
        'memoryConservativeGeoData': settings.memoryConservativeGeoData,
      }),
    );
  }

  // --- Clash Profiles ---

  ProfilesState? loadProfiles() {
    final raw = _prefs?.getString(_profilesKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final profiles = <ClashProfile>[];
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        profiles.add(
          ClashProfile(
            id: item['id'] as String,
            name: item['name'] as String,
            yamlContent: item['yamlContent'] as String,
            url: item['url'] as String?,
            updatedAt: item['updatedAt'] != null
                ? DateTime.tryParse(item['updatedAt'] as String)
                : null,
          ),
        );
      }
      if (profiles.isEmpty) return null;
      final savedActive = _prefs?.getString(_activeProfileKey);
      final activeId = profiles.any((p) => p.id == savedActive)
          ? savedActive!
          : profiles.first.id;
      return ProfilesState(profiles: profiles, activeProfileId: activeId);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveProfiles(ProfilesState state) async {
    final encoded = state.profiles
        .map(
          (p) => {
            'id': p.id,
            'name': p.name,
            'yamlContent': p.yamlContent,
            'url': p.url,
            'updatedAt': p.updatedAt?.toIso8601String(),
          },
        )
        .toList();
    await _prefs?.setString(_profilesKey, jsonEncode(encoded));
    await _prefs?.setString(_activeProfileKey, state.activeProfileId);
  }

  // --- Loon Plugins ---

  List<LoonPlugin>? loadPlugins() {
    final raw = _prefs?.getString(_pluginsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      const parser = LoonPluginParser();
      final list = jsonDecode(raw) as List<dynamic>;
      final plugins = <LoonPlugin>[];
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        final rawContent = item['rawContent'] as String? ?? '';
        final argValues = (item['argumentValues'] as Map<String, dynamic>? ?? {})
            .map((k, v) => MapEntry(k, v.toString()));
        final policyMap = (item['policyMapping'] as Map<String, dynamic>? ?? {})
            .map((k, v) => MapEntry(k, v.toString()));

        plugins.add(
          parser.parse(
            rawContent,
            id: item['id'] as String,
            sourceUrl: item['sourceUrl'] as String?,
            enabled: item['enabled'] as bool? ?? true,
            priority: (item['priority'] as num?)?.toInt() ?? plugins.length,
            argumentValues: argValues,
            policyMapping: policyMap,
          ),
        );
      }
      return plugins;
    } catch (_) {
      return null;
    }
  }

  Future<void> savePlugins(List<LoonPlugin> plugins) async {
    final encoded = plugins
        .map(
          (p) => {
            'id': p.id,
            'sourceUrl': p.sourceUrl,
            'enabled': p.enabled,
            'priority': p.priority,
            'argumentValues': p.argumentValues,
            'policyMapping': p.policyMapping,
            'rawContent': p.rawContent,
          },
        )
        .toList();
    await _prefs?.setString(_pluginsKey, jsonEncode(encoded));
  }
}
