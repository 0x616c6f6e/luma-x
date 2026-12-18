import 'package:equatable/equatable.dart';
import 'package:yaml/yaml.dart';

/// Proxy routing mode matching mihomo's `mode` field.
enum ProxyMode {
  rule('rule', '规则'),
  global('global', '全局'),
  direct('direct', '直连');

  const ProxyMode(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

/// Core runtime connection state.
enum CoreRunState {
  stopped('未连接'),
  starting('正在启动...'),
  running('已连接'),
  error('启动失败');

  const CoreRunState(this.label);
  final String label;
}

/// Which backend engine is currently active.
enum CoreBackendKind {
  windowsMihomo('Windows Mihomo'),
  iosPacketTunnel('iOS PacketTunnel'),
  mock('Mock 预览模式');

  const CoreBackendKind(this.label);
  final String label;
}

/// Real-time upload/download throughput in bytes per second.
class TrafficSnapshot extends Equatable {
  const TrafficSnapshot({this.upBytesPerSec = 0, this.downBytesPerSec = 0});

  final int upBytesPerSec;
  final int downBytesPerSec;

  @override
  List<Object?> get props => [upBytesPerSec, downBytesPerSec];
}

/// A proxy node or selector group returned by mihomo `/proxies`.
class ProxyGroupModel extends Equatable {
  const ProxyGroupModel({
    required this.name,
    required this.type,
    required this.now,
    required this.all,
    this.delays = const {},
  });

  final String name;
  final String type;
  final String now;
  final List<String> all;

  /// Latency in milliseconds per node name (`-1` means timeout/error).
  final Map<String, int> delays;

  ProxyGroupModel copyWith({
    String? now,
    Map<String, int>? delays,
  }) {
    return ProxyGroupModel(
      name: name,
      type: type,
      now: now ?? this.now,
      all: all,
      delays: delays ?? this.delays,
    );
  }

  @override
  List<Object?> get props => [name, type, now, all, delays];
}

/// A Clash/mihomo YAML profile (remote subscription or local import).
class ClashProfile extends Equatable {
  const ClashProfile({
    required this.id,
    required this.name,
    required this.yamlContent,
    this.url,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String yamlContent;
  final String? url;
  final DateTime? updatedAt;

  /// Extracts `proxy-groups` names from the profile YAML for Loon policy mapping.
  List<String> extractProxyGroupNames() {
    final result = <String>['DIRECT', 'REJECT'];
    try {
      final doc = loadYaml(yamlContent);
      if (doc is YamlMap && doc['proxy-groups'] is YamlList) {
        for (final item in doc['proxy-groups'] as YamlList) {
          if (item is YamlMap && item['name'] != null) {
            final groupName = item['name'].toString().trim();
            if (groupName.isNotEmpty && !result.contains(groupName)) {
              result.add(groupName);
            }
          }
        }
      }
    } catch (_) {
      // Return built-in policies if YAML is temporarily invalid.
    }
    return result;
  }

  ClashProfile copyWith({
    String? name,
    String? yamlContent,
    String? url,
    DateTime? updatedAt,
  }) {
    return ClashProfile(
      id: id,
      name: name ?? this.name,
      yamlContent: yamlContent ?? this.yamlContent,
      url: url ?? this.url,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [id, name, yamlContent, url, updatedAt];
}
