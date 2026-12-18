import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../core/models/proxy_models.dart';
import '../core/service/proxy_core_service.dart';
import '../core/storage/local_storage_service.dart';
import '../core/utils/formatters.dart';
import '../loon/loon.dart';

/// Overridden in `main.dart` with an initialized [SharedPreferences] instance.
final localStorageProvider = Provider<LocalStorageService>(
  (ref) => LocalStorageService(null),
);

const String _defaultDemoClashYaml = '''
mixed-port: 7890
allow-lan: false
mode: rule
log-level: info
external-controller: 127.0.0.1:9090

proxies: []

proxy-groups:
  - name: 🚀 节点选择
    type: select
    proxies:
      - DIRECT
  - name: 🛑 广告拦截
    type: select
    proxies:
      - REJECT
      - DIRECT

rules:
  - DOMAIN-SUFFIX, apple.com, DIRECT
  - GEOIP, CN, DIRECT, no-resolve
  - MATCH, 🚀 节点选择
''';

const String _defaultSampleLoonPlugin = '''
#!name = 去广告与 AI 分流示例
#!desc = 内置示例插件：演示 Loon 参数表单、策略组映射、规则转译与兼容报告
#!author = Luma-X
#!tag = 示例, 去广告, 分流
#!system = iOS, macOS

[Argument]
ai_policy = select, "PROXY", "DIRECT", tag = AI 分流策略, desc = 选择 OpenAI / Claude 等域名走哪个策略
custom_ad_domain = input, "ads.example.com", tag = 自定义拦截域名, desc = 额外需要拦截的广告域名
strict_mode = switch, true, tag = 严格模式, desc = 示例开关参数

[Rule]
DOMAIN, {{{custom_ad_domain}}}, 广告拦截
DOMAIN-SUFFIX, doubleclick.net, REJECT-TINYGIF
DOMAIN-SUFFIX, openai.com, {{{ai_policy}}}
DOMAIN-SUFFIX, anthropic.com, {{{ai_policy}}}
AND, ((DOMAIN-SUFFIX, googlesyndication.com), (DEST-PORT, 443)), 广告拦截

[Rewrite]
^https?:\\/\\/ad\\.example\\.com\\/ reject-dict

[MITM]
hostname = ad.example.com
''';

/// Global user settings for Luma-X.
class AppSettings {
  const AppSettings({
    this.externalController = AppConstants.defaultExternalController,
    this.mihomoExecutablePath = '',
    this.preferMockMode = false,
    this.githubMirrorPrefix = '',
    this.enableTun = false,
    this.memoryConservativeGeoData = true,
  });

  final String externalController;
  final String mihomoExecutablePath;
  final bool preferMockMode;
  final String githubMirrorPrefix;

  /// Defaults to `false` on Windows desktop so local mixed-port testing works
  /// without requiring Administrator privileges; set `true` for iOS Tunnel.
  final bool enableTun;
  final bool memoryConservativeGeoData;

  AppSettings copyWith({
    String? externalController,
    String? mihomoExecutablePath,
    bool? preferMockMode,
    String? githubMirrorPrefix,
    bool? enableTun,
    bool? memoryConservativeGeoData,
  }) {
    return AppSettings(
      externalController: externalController ?? this.externalController,
      mihomoExecutablePath: mihomoExecutablePath ?? this.mihomoExecutablePath,
      preferMockMode: preferMockMode ?? this.preferMockMode,
      githubMirrorPrefix: githubMirrorPrefix ?? this.githubMirrorPrefix,
      enableTun: enableTun ?? this.enableTun,
      memoryConservativeGeoData:
          memoryConservativeGeoData ?? this.memoryConservativeGeoData,
    );
  }
}

class AppSettingsNotifier extends StateNotifier<AppSettings> {
  AppSettingsNotifier(this._storage)
      : super(_storage.loadSettings() ?? const AppSettings());

  final LocalStorageService _storage;

  void update(AppSettings Function(AppSettings current) transform) {
    state = transform(state);
    unawaited(_storage.saveSettings(state));
  }
}

final appSettingsProvider =
    StateNotifierProvider<AppSettingsNotifier, AppSettings>(
  (ref) => AppSettingsNotifier(ref.read(localStorageProvider)),
);

/// Manages Clash YAML profiles (remote subscriptions & local imports).
class ProfilesState {
  const ProfilesState({
    required this.profiles,
    required this.activeProfileId,
  });

  final List<ClashProfile> profiles;
  final String activeProfileId;

  ClashProfile? get activeProfile {
    for (final p in profiles) {
      if (p.id == activeProfileId) return p;
    }
    return profiles.isNotEmpty ? profiles.first : null;
  }

  ProfilesState copyWith({
    List<ClashProfile>? profiles,
    String? activeProfileId,
  }) {
    return ProfilesState(
      profiles: profiles ?? this.profiles,
      activeProfileId: activeProfileId ?? this.activeProfileId,
    );
  }
}

class ProfilesNotifier extends StateNotifier<ProfilesState> {
  ProfilesNotifier(this._ref, this._storage)
      : super(
          _storage.loadProfiles() ??
              ProfilesState(
                profiles: [
                  ClashProfile(
                    id: 'demo-default',
                    name: '默认示例配置 (Clash YAML)',
                    yamlContent: _defaultDemoClashYaml,
                    updatedAt: DateTime.now(),
                  ),
                ],
                activeProfileId: 'demo-default',
              ),
        );

  final Ref _ref;
  final LocalStorageService _storage;

  void _commit(ProfilesState next) {
    state = next;
    unawaited(_storage.saveProfiles(next));
  }

  void selectProfile(String id) {
    _commit(state.copyWith(activeProfileId: id));
  }

  void importRawYaml({required String name, required String yamlContent}) {
    final id = 'profile-${DateTime.now().millisecondsSinceEpoch}';
    final profile = ClashProfile(
      id: id,
      name: name.trim().isEmpty ? '本地配置' : name.trim(),
      yamlContent: yamlContent,
      updatedAt: DateTime.now(),
    );
    _commit(
      state.copyWith(
        profiles: [...state.profiles, profile],
        activeProfileId: id,
      ),
    );
  }

  Future<void> importFromUrl({
    required String url,
    String? name,
  }) async {
    final mirror = _ref.read(appSettingsProvider).githubMirrorPrefix;
    final targetUrl = LumaFormatters.applyMirror(url, mirror);
    final res = await http
        .get(Uri.parse(targetUrl))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('下载订阅失败 (HTTP ${res.statusCode})');
    }

    final id = 'sub-${DateTime.now().millisecondsSinceEpoch}';
    final uri = Uri.tryParse(url);
    final fallbackName = uri?.pathSegments.isNotEmpty == true
        ? uri!.pathSegments.last
        : '远程订阅';

    final profile = ClashProfile(
      id: id,
      name: (name != null && name.trim().isNotEmpty) ? name.trim() : fallbackName,
      yamlContent: res.body,
      url: url.trim(),
      updatedAt: DateTime.now(),
    );

    _commit(
      state.copyWith(
        profiles: [...state.profiles, profile],
        activeProfileId: id,
      ),
    );
  }

  void removeProfile(String id) {
    if (state.profiles.length <= 1) return;
    final remaining = state.profiles.where((p) => p.id != id).toList();
    final nextActive = state.activeProfileId == id
        ? remaining.first.id
        : state.activeProfileId;
    _commit(state.copyWith(profiles: remaining, activeProfileId: nextActive));
  }
}

final profilesProvider =
    StateNotifierProvider<ProfilesNotifier, ProfilesState>(
  (ref) => ProfilesNotifier(ref, ref.read(localStorageProvider)),
);

/// Manages installed Loon `.plugin` / `.lpx` plugins.
class LoonPluginsNotifier extends StateNotifier<List<LoonPlugin>> {
  LoonPluginsNotifier(this._ref, this._storage)
      : super(
          _storage.loadPlugins() ??
              [
                const LoonPluginParser().parse(
                  _defaultSampleLoonPlugin,
                  id: 'sample-loon-plugin',
                  priority: 0,
                  policyMapping: const {
                    'PROXY': '🚀 节点选择',
                    '广告拦截': '🛑 广告拦截',
                  },
                ),
              ],
        );

  final Ref _ref;
  final LocalStorageService _storage;
  static const _parser = LoonPluginParser();

  void _commit(List<LoonPlugin> next) {
    state = next;
    unawaited(_storage.savePlugins(next));
  }

  void importRawContent(String content, {String? sourceUrl}) {
    final id = 'loon-${DateTime.now().millisecondsSinceEpoch}';
    final plugin = _parser.parse(
      content,
      id: id,
      sourceUrl: sourceUrl,
      priority: state.length,
    );
    _commit([...state, plugin]);
  }

  Future<void> importFromUrl(String url) async {
    final mirror = _ref.read(appSettingsProvider).githubMirrorPrefix;
    final targetUrl = LumaFormatters.applyMirror(url, mirror);
    final res = await http
        .get(Uri.parse(targetUrl))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('下载 Loon 插件失败 (HTTP ${res.statusCode})');
    }
    importRawContent(res.body, sourceUrl: url.trim());
  }

  void toggleEnabled(String pluginId, bool enabled) {
    _commit([
      for (final p in state)
        if (p.id == pluginId) p.copyWith(enabled: enabled) else p,
    ]);
  }

  void updateArgumentValue(String pluginId, String key, String value) {
    _commit([
      for (final p in state)
        if (p.id == pluginId)
          p.copyWith(argumentValues: {...p.argumentValues, key: value})
        else
          p,
    ]);
  }

  void updatePolicyMapping(String pluginId, String loonPolicy, String targetGroup) {
    _commit([
      for (final p in state)
        if (p.id == pluginId)
          p.copyWith(
            policyMapping: {...p.policyMapping, loonPolicy: targetGroup},
          )
        else
          p,
    ]);
  }

  void removePlugin(String pluginId) {
    _commit(state.where((p) => p.id != pluginId).toList());
  }
}

final loonPluginsProvider =
    StateNotifierProvider<LoonPluginsNotifier, List<LoonPlugin>>(
  (ref) => LoonPluginsNotifier(ref, ref.read(localStorageProvider)),
);

/// Reactive merged mihomo configuration combining active Clash profile +
/// enabled Loon plugins + runtime overrides.
final mergedConfigProvider = Provider<ConfigMergeResult?>((ref) {
  final profile = ref.watch(profilesProvider).activeProfile;
  if (profile == null) return null;

  final plugins = ref.watch(loonPluginsProvider);
  final settings = ref.watch(appSettingsProvider);

  const merger = ConfigMerger();
  try {
    return merger.merge(
      baseYaml: profile.yamlContent,
      plugins: plugins,
      options: RuntimeOverrideOptions(
        enableTun: settings.enableTun,
        externalController: settings.externalController,
        memoryConservativeGeoData: settings.memoryConservativeGeoData,
      ),
    );
  } catch (_) {
    return null;
  }
});

/// Runtime state of the active proxy core.
class CoreControllerState {
  const CoreControllerState({
    this.runState = CoreRunState.stopped,
    this.backendKind = CoreBackendKind.mock,
    this.mode = ProxyMode.rule,
    this.traffic = const TrafficSnapshot(),
    this.memoryBytes = 0,
    this.proxyGroups = const [],
    this.logs = const [],
    this.errorMessage,
    this.startedAt,
  });

  final CoreRunState runState;
  final CoreBackendKind backendKind;
  final ProxyMode mode;
  final TrafficSnapshot traffic;
  final int memoryBytes;
  final List<ProxyGroupModel> proxyGroups;
  final List<String> logs;
  final String? errorMessage;
  final DateTime? startedAt;

  bool get isRunning => runState == CoreRunState.running;

  CoreControllerState copyWith({
    CoreRunState? runState,
    CoreBackendKind? backendKind,
    ProxyMode? mode,
    TrafficSnapshot? traffic,
    int? memoryBytes,
    List<ProxyGroupModel>? proxyGroups,
    List<String>? logs,
    String? errorMessage,
    bool clearError = false,
    DateTime? startedAt,
    bool clearStartedAt = false,
  }) {
    return CoreControllerState(
      runState: runState ?? this.runState,
      backendKind: backendKind ?? this.backendKind,
      mode: mode ?? this.mode,
      traffic: traffic ?? this.traffic,
      memoryBytes: memoryBytes ?? this.memoryBytes,
      proxyGroups: proxyGroups ?? this.proxyGroups,
      logs: logs ?? this.logs,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      startedAt: clearStartedAt ? null : (startedAt ?? this.startedAt),
    );
  }
}

class CoreControllerNotifier extends StateNotifier<CoreControllerState> {
  CoreControllerNotifier(this._ref) : super(const CoreControllerState());

  final Ref _ref;
  ProxyCoreService? _service;
  StreamSubscription<TrafficSnapshot>? _trafficSub;
  StreamSubscription<int>? _memorySub;
  StreamSubscription<String>? _logSub;

  Future<void> toggleConnect() async {
    if (state.runState == CoreRunState.running ||
        state.runState == CoreRunState.starting) {
      await stop();
    } else {
      await start();
    }
  }

  Future<void> start() async {
    final merged = _ref.read(mergedConfigProvider);
    if (merged == null) {
      state = state.copyWith(
        runState: CoreRunState.error,
        errorMessage: '当前配置 YAML 解析失败，请检查配置内容。',
      );
      return;
    }

    final settings = _ref.read(appSettingsProvider);
    state = state.copyWith(
      runState: CoreRunState.starting,
      clearError: true,
    );

    try {
      await _disposeService();

      final service = await ProxyCoreService.createDefault(
        preferMockMode: settings.preferMockMode,
        customMihomoPath: settings.mihomoExecutablePath,
      );

      _service = service;
      _attachServiceStreams(service);

      await service.start(
        runtimeYaml: merged.yamlContent,
        controllerAddress: settings.externalController,
        mode: state.mode,
      );

      final groups = await service.fetchProxyGroups();
      state = state.copyWith(
        runState: CoreRunState.running,
        backendKind: service.backendKind,
        proxyGroups: groups,
        startedAt: DateTime.now(),
        clearError: true,
      );
    } catch (e) {
      await _disposeService();
      state = state.copyWith(
        runState: CoreRunState.error,
        errorMessage: e.toString(),
        clearStartedAt: true,
      );
    }
  }

  Future<void> stop() async {
    await _disposeService();
    state = state.copyWith(
      runState: CoreRunState.stopped,
      traffic: const TrafficSnapshot(),
      memoryBytes: 0,
      clearStartedAt: true,
      clearError: true,
    );
  }

  Future<void> reloadIfRunning() async {
    if (!state.isRunning || _service == null) return;
    final merged = _ref.read(mergedConfigProvider);
    if (merged == null) return;
    try {
      await _service!.reloadConfig(merged.yamlContent);
      final groups = await _service!.fetchProxyGroups();
      state = state.copyWith(proxyGroups: groups);
    } catch (e) {
      state = state.copyWith(errorMessage: '重载配置失败: $e');
    }
  }

  Future<void> setMode(ProxyMode mode) async {
    state = state.copyWith(mode: mode);
    if (state.isRunning && _service != null) {
      await _service!.setMode(mode);
    }
  }

  Future<void> selectProxy(String groupName, String nodeName) async {
    if (_service == null) return;
    await _service!.selectProxy(groupName, nodeName);
    final groups = await _service!.fetchProxyGroups();
    state = state.copyWith(proxyGroups: groups);
  }

  Future<void> testGroupDelays(ProxyGroupModel group) async {
    final service = _service;
    if (service == null) return;

    final updatedDelays = Map<String, int>.from(group.delays);
    for (final node in group.all) {
      final delay = await service.testNodeDelay(node);
      updatedDelays[node] = delay;
      state = state.copyWith(
        proxyGroups: [
          for (final g in state.proxyGroups)
            if (g.name == group.name) g.copyWith(delays: Map.of(updatedDelays)) else g,
        ],
      );
    }
  }

  void _attachServiceStreams(ProxyCoreService service) {
    _trafficSub = service.trafficStream.listen((snapshot) {
      state = state.copyWith(traffic: snapshot);
    });
    _memorySub = service.memoryBytesStream.listen((bytes) {
      state = state.copyWith(memoryBytes: bytes);
    });
    _logSub = service.logStream.listen((line) {
      final next = [...state.logs, line];
      if (next.length > 200) {
        next.removeRange(0, next.length - 200);
      }
      state = state.copyWith(logs: next);
    });
  }

  Future<void> _disposeService() async {
    await _trafficSub?.cancel();
    await _memorySub?.cancel();
    await _logSub?.cancel();
    _trafficSub = null;
    _memorySub = null;
    _logSub = null;
    if (_service != null) {
      await _service!.stop();
      _service!.dispose();
      _service = null;
    }
  }

  @override
  void dispose() {
    _disposeService();
    super.dispose();
  }
}

final coreControllerProvider =
    StateNotifierProvider<CoreControllerNotifier, CoreControllerState>(
  (ref) => CoreControllerNotifier(ref),
);
