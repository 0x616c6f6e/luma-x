import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../api/mihomo_api_client.dart';
import '../constants.dart';
import '../models/proxy_models.dart';
import 'proxy_core_service.dart';

/// Selects the native engine driver for the current platform:
/// - iOS: [IosPacketTunnelCoreService] via MethodChannel + `NEPacketTunnelProvider`
/// - Windows: [WindowsMihomoCoreService] if a local `mihomo.exe` is found
Future<ProxyCoreService?> tryCreateNativeCoreService({
  String? customPath,
}) async {
  if (Platform.isIOS) {
    return IosPacketTunnelCoreService();
  }

  if (!Platform.isWindows) return null;

  final candidates = <String>[
    if (customPath != null && customPath.trim().isNotEmpty) customPath.trim(),
    p.join(p.dirname(Platform.resolvedExecutable), 'mihomo.exe'),
    p.join(Directory.current.path, 'mihomo.exe'),
    p.join(Directory.current.path, 'core', 'mihomo.exe'),
  ];

  for (final candidate in candidates) {
    if (await File(candidate).exists()) {
      return WindowsMihomoCoreService(executablePath: candidate);
    }
  }
  return null;
}

/// iOS native driver bridging to `VPNManager.swift` (`NEPacketTunnelProvider`)
/// and connecting to mihomo's External Controller on `127.0.0.1`.
class IosPacketTunnelCoreService implements ProxyCoreService {
  static const MethodChannel _channel = MethodChannel('com.lumax.app/vpn');

  MihomoApiClient? _api;
  final _trafficController = StreamController<TrafficSnapshot>.broadcast();
  final _memoryController = StreamController<int>.broadcast();
  final _logController = StreamController<String>.broadcast();

  StreamSubscription<TrafficSnapshot>? _trafficSub;
  StreamSubscription<int>? _memorySub;

  @override
  CoreBackendKind get backendKind => CoreBackendKind.iosPacketTunnel;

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
    _logController.add('[iOS] Requesting PacketTunnel start...');
    await _channel.invokeMethod<void>('start', {'runtimeYaml': runtimeYaml});

    _api?.dispose();
    _api = MihomoApiClient(controllerAddress: controllerAddress);

    for (var attempt = 0; attempt < 20; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      try {
        final version = await _api!.fetchVersion();
        _logController.add('[iOS] Connected to mihomo $version');
        break;
      } catch (_) {
        // Tunnel extension is still initializing.
      }
    }

    await setMode(mode);
    _attachTelemetryStreams();
  }

  void _attachTelemetryStreams() {
    _trafficSub?.cancel();
    _memorySub?.cancel();
    final api = _api;
    if (api == null) return;

    _trafficSub = api.trafficStream().listen(
      _trafficController.add,
      onError: (_) {},
    );
    _memorySub = api.memoryBytesStream().listen(
      _memoryController.add,
      onError: (_) {},
    );
  }

  @override
  Future<void> stop() async {
    await _trafficSub?.cancel();
    await _memorySub?.cancel();
    _trafficSub = null;
    _memorySub = null;

    _api?.dispose();
    _api = null;

    await _channel.invokeMethod<void>('stop');
    _trafficController.add(const TrafficSnapshot());
    _memoryController.add(0);
    _logController.add('[iOS] PacketTunnel stopped.');
  }

  @override
  Future<void> reloadConfig(String runtimeYaml) async {
    await _channel.invokeMethod<void>('reload', {'runtimeYaml': runtimeYaml});
    _logController.add('[iOS] Sent reload IPC to PacketTunnel.');
  }

  @override
  Future<void> setMode(ProxyMode mode) async {
    await _api?.patchMode(mode);
  }

  @override
  Future<List<ProxyGroupModel>> fetchProxyGroups() async {
    if (_api == null) return const [];
    return _api!.fetchProxyGroups();
  }

  @override
  Future<void> selectProxy(String groupName, String nodeName) async {
    await _api?.selectProxy(groupName, nodeName);
  }

  @override
  Future<int> testNodeDelay(String nodeName) async {
    if (_api == null) return -1;
    return _api!.testNodeDelay(nodeName);
  }

  @override
  void dispose() {
    _trafficSub?.cancel();
    _memorySub?.cancel();
    _api?.dispose();
    _trafficController.close();
    _memoryController.close();
    _logController.close();
  }
}

/// Real Windows engine backed by a local `mihomo.exe` binary.
class WindowsMihomoCoreService implements ProxyCoreService {
  WindowsMihomoCoreService({required this.executablePath});

  final String executablePath;

  Process? _process;
  MihomoApiClient? _api;
  String? _runtimeConfigPath;

  final _trafficController = StreamController<TrafficSnapshot>.broadcast();
  final _memoryController = StreamController<int>.broadcast();
  final _logController = StreamController<String>.broadcast();

  StreamSubscription<TrafficSnapshot>? _trafficSub;
  StreamSubscription<int>? _memorySub;

  @override
  CoreBackendKind get backendKind => CoreBackendKind.windowsMihomo;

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
    await stop();

    final supportDir = await getApplicationSupportDirectory();
    final workDir = Directory(p.join(supportDir.path, 'mihomo'));
    if (!await workDir.exists()) {
      await workDir.create(recursive: true);
    }

    final configFile =
        File(p.join(workDir.path, AppConstants.runtimeConfigFileName));
    await configFile.writeAsString(runtimeYaml);
    _runtimeConfigPath = configFile.path;

    _logController.add('[Luma-X] Starting mihomo: $executablePath');
    _process = await Process.start(
      executablePath,
      ['-d', workDir.path, '-f', configFile.path],
      runInShell: false,
    );

    _process!.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_logController.add);
    _process!.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_logController.add);

    _api = MihomoApiClient(controllerAddress: controllerAddress);

    var ready = false;
    for (var attempt = 0; attempt < 15; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      try {
        final version = await _api!.fetchVersion();
        _logController.add('[Luma-X] Connected to mihomo $version');
        ready = true;
        break;
      } catch (_) {
        // Retry until ready.
      }
    }

    if (!ready) {
      await stop();
      throw StateError(
        'mihomo started but External Controller ($controllerAddress) did not respond.',
      );
    }

    await setMode(mode);
    _attachTelemetryStreams();
  }

  void _attachTelemetryStreams() {
    _trafficSub?.cancel();
    _memorySub?.cancel();

    final api = _api;
    if (api == null) return;

    _trafficSub = api.trafficStream().listen(
      _trafficController.add,
      onError: (_) {},
    );
    _memorySub = api.memoryBytesStream().listen(
      _memoryController.add,
      onError: (_) {},
    );
  }

  @override
  Future<void> stop() async {
    await _trafficSub?.cancel();
    await _memorySub?.cancel();
    _trafficSub = null;
    _memorySub = null;

    _api?.dispose();
    _api = null;

    if (_process != null) {
      _process!.kill();
      _process = null;
      _logController.add('[Luma-X] mihomo stopped.');
    }
    _trafficController.add(const TrafficSnapshot());
    _memoryController.add(0);
  }

  @override
  Future<void> reloadConfig(String runtimeYaml) async {
    final path = _runtimeConfigPath;
    if (path == null || _api == null) return;
    await File(path).writeAsString(runtimeYaml);
    await _api!.reloadConfig(path);
    _logController.add('[Luma-X] Reloaded runtime.yaml');
  }

  @override
  Future<void> setMode(ProxyMode mode) async {
    await _api?.patchMode(mode);
  }

  @override
  Future<List<ProxyGroupModel>> fetchProxyGroups() async {
    if (_api == null) return const [];
    return _api!.fetchProxyGroups();
  }

  @override
  Future<void> selectProxy(String groupName, String nodeName) async {
    await _api?.selectProxy(groupName, nodeName);
  }

  @override
  Future<int> testNodeDelay(String nodeName) async {
    if (_api == null) return -1;
    return _api!.testNodeDelay(nodeName);
  }

  @override
  void dispose() {
    stop();
    _trafficController.close();
    _memoryController.close();
    _logController.close();
  }
}
