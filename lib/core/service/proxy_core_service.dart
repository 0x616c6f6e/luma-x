import 'dart:async';
import 'dart:math';

import '../models/proxy_models.dart';
import 'proxy_core_service_stub.dart'
    if (dart.library.io) 'proxy_core_service_io.dart' as platform;

/// Cross-platform abstraction over the underlying mihomo proxy runtime.
///
/// - On Windows: spawns local `mihomo.exe` and communicates via REST/WS API.
/// - On iOS (Phase 2): bridges to `NEPacketTunnelProvider` via MethodChannel.
/// - On Web / Fallback: [MockProxyCoreService] enables full UI & Loon plugin
///   testing inside Docker (`http://localhost:8080`) or without `mihomo.exe`.
abstract class ProxyCoreService {
  CoreBackendKind get backendKind;

  Stream<TrafficSnapshot> get trafficStream;
  Stream<int> get memoryBytesStream;
  Stream<String> get logStream;

  Future<void> start({
    required String runtimeYaml,
    required String controllerAddress,
    required ProxyMode mode,
  });

  Future<void> stop();

  Future<void> reloadConfig(String runtimeYaml);

  Future<void> setMode(ProxyMode mode);

  Future<List<ProxyGroupModel>> fetchProxyGroups();

  Future<void> selectProxy(String groupName, String nodeName);

  Future<int> testNodeDelay(String nodeName);

  void dispose();

  /// Creates the best available platform service (Windows `mihomo.exe` if found,
  /// otherwise falls back to [MockProxyCoreService]).
  static Future<ProxyCoreService> createDefault({
    required bool preferMockMode,
    String? customMihomoPath,
  }) async {
    if (preferMockMode) {
      return MockProxyCoreService();
    }
    final native = await platform.tryCreateNativeCoreService(
      customPath: customMihomoPath,
    );
    return native ?? MockProxyCoreService();
  }
}

/// Interactive mock runtime for instant UI & Loon plugin testing.
class MockProxyCoreService implements ProxyCoreService {
  final _random = Random();
  Timer? _ticker;
  bool _running = false;

  final _trafficController = StreamController<TrafficSnapshot>.broadcast();
  final _memoryController = StreamController<int>.broadcast();
  final _logController = StreamController<String>.broadcast();

  List<ProxyGroupModel> _groups = const [
    ProxyGroupModel(
      name: '🚀 节点选择',
      type: 'Selector',
      now: '🇭🇰 香港 01',
      all: ['🇭🇰 香港 01', '🇯🇵 日本 01', '🇸🇬 新加坡 01', '🇺🇸 美国 01', 'DIRECT'],
      delays: {
        '🇭🇰 香港 01': 42,
        '🇯🇵 日本 01': 68,
        '🇸🇬 新加坡 01': 84,
        '🇺🇸 美国 01': 165,
        'DIRECT': 12,
      },
    ),
    ProxyGroupModel(
      name: '🛑 广告拦截',
      type: 'Selector',
      now: 'REJECT',
      all: ['REJECT', 'DIRECT'],
    ),
  ];

  @override
  CoreBackendKind get backendKind => CoreBackendKind.mock;

  @override
  Stream<TrafficSnapshot> get trafficStream => _trafficController.stream;

  @override
  Stream<int> get memoryBytesStream => _memoryController.stream;

  @override
  Stream<String> get logStream => _logController.stream;

  @override
  Future<void> start({
    required String runtimeYaml,
    required String controllerAddress,
    required ProxyMode mode,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    _running = true;
    _logController.add(
      '[Mock] Started in preview mode (mode=${mode.apiValue}, controller=$controllerAddress)',
    );
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_running) return;
      _trafficController.add(
        TrafficSnapshot(
          upBytesPerSec: 8 * 1024 + _random.nextInt(96 * 1024),
          downBytesPerSec: 64 * 1024 + _random.nextInt(850 * 1024),
        ),
      );
      _memoryController.add((18 + _random.nextInt(6)) * 1024 * 1024);
    });
  }

  @override
  Future<void> stop() async {
    _running = false;
    _ticker?.cancel();
    _ticker = null;
    _trafficController.add(const TrafficSnapshot());
    _memoryController.add(0);
    _logController.add('[Mock] Stopped.');
  }

  @override
  Future<void> reloadConfig(String runtimeYaml) async {
    _logController.add(
      '[Mock] Reloaded merged runtime.yaml (${runtimeYaml.length} bytes)',
    );
  }

  @override
  Future<void> setMode(ProxyMode mode) async {
    _logController.add('[Mock] Switched mode to ${mode.apiValue}');
  }

  @override
  Future<List<ProxyGroupModel>> fetchProxyGroups() async => _groups;

  @override
  Future<void> selectProxy(String groupName, String nodeName) async {
    _groups = _groups
        .map((g) => g.name == groupName ? g.copyWith(now: nodeName) : g)
        .toList();
    _logController.add('[Mock] Selected "$nodeName" in "$groupName"');
  }

  @override
  Future<int> testNodeDelay(String nodeName) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final delay = nodeName == 'DIRECT' ? 10 : 35 + _random.nextInt(140);
    _groups = _groups.map((g) {
      if (!g.all.contains(nodeName)) return g;
      return g.copyWith(delays: {...g.delays, nodeName: delay});
    }).toList();
    return delay;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _trafficController.close();
    _memoryController.close();
    _logController.close();
  }
}
