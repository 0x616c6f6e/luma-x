import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/proxy_models.dart';

/// REST & WebSocket client for mihomo's External Controller API.
class MihomoApiClient {
  MihomoApiClient({
    required this.controllerAddress,
    this.secret,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  final String controllerAddress;
  final String? secret;
  final http.Client _http;

  String get _httpBase => controllerAddress.startsWith('http')
      ? controllerAddress
      : 'http://$controllerAddress';

  String get _wsBase => _httpBase
      .replaceFirst('https://', 'wss://')
      .replaceFirst('http://', 'ws://');

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (secret != null && secret!.isNotEmpty)
          'Authorization': 'Bearer $secret',
      };

  Future<String> fetchVersion() async {
    final res = await _http
        .get(Uri.parse('$_httpBase/version'), headers: _headers)
        .timeout(const Duration(seconds: 3));
    if (res.statusCode != 200) {
      throw HttpException('Failed to fetch mihomo version: ${res.statusCode}');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return data['version']?.toString() ?? 'unknown';
  }

  Future<List<ProxyGroupModel>> fetchProxyGroups() async {
    final res = await _http
        .get(Uri.parse('$_httpBase/proxies'), headers: _headers)
        .timeout(const Duration(seconds: 5));
    if (res.statusCode != 200) {
      throw HttpException('Failed to fetch proxies: ${res.statusCode}');
    }

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final proxies = body['proxies'] as Map<String, dynamic>? ?? {};

    const groupTypes = {
      'Selector',
      'URLTest',
      'Fallback',
      'LoadBalance',
      'Relay',
    };

    final groups = <ProxyGroupModel>[];
    for (final entry in proxies.entries) {
      final value = entry.value;
      if (value is! Map<String, dynamic>) continue;
      final type = value['type']?.toString() ?? '';
      if (!groupTypes.contains(type)) continue;

      final all = (value['all'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList();
      final now = value['now']?.toString() ?? (all.isNotEmpty ? all.first : '');

      final delays = <String, int>{};
      for (final nodeName in all) {
        final nodeData = proxies[nodeName];
        if (nodeData is Map<String, dynamic>) {
          final history = nodeData['history'] as List<dynamic>?;
          if (history != null && history.isNotEmpty) {
            final last = history.last;
            if (last is Map<String, dynamic> && last['delay'] is int) {
              delays[nodeName] = last['delay'] as int;
            }
          }
        }
      }

      groups.add(
        ProxyGroupModel(
          name: entry.key,
          type: type,
          now: now,
          all: all,
          delays: delays,
        ),
      );
    }

    return groups;
  }

  Future<void> selectProxy(String groupName, String nodeName) async {
    final encodedGroup = Uri.encodeComponent(groupName);
    final res = await _http
        .put(
          Uri.parse('$_httpBase/proxies/$encodedGroup'),
          headers: _headers,
          body: jsonEncode({'name': nodeName}),
        )
        .timeout(const Duration(seconds: 5));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('Failed to select proxy: ${res.statusCode}');
    }
  }

  Future<int> testNodeDelay(
    String nodeName, {
    String testUrl = 'https://www.gstatic.com/generate_204',
    int timeoutMs = 5000,
  }) async {
    final encodedNode = Uri.encodeComponent(nodeName);
    final uri = Uri.parse(
      '$_httpBase/proxies/$encodedNode/delay?timeout=$timeoutMs&url=${Uri.encodeQueryComponent(testUrl)}',
    );
    try {
      final res = await _http
          .get(uri, headers: _headers)
          .timeout(Duration(milliseconds: timeoutMs + 1000));
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final delay = body['delay'];
        if (delay is int) return delay;
      }
    } catch (_) {
      // Treat network/timeout errors as -1.
    }
    return -1;
  }

  Future<void> patchMode(ProxyMode mode) async {
    final res = await _http
        .patch(
          Uri.parse('$_httpBase/configs'),
          headers: _headers,
          body: jsonEncode({'mode': mode.apiValue}),
        )
        .timeout(const Duration(seconds: 5));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('Failed to update mode: ${res.statusCode}');
    }
  }

  Future<void> reloadConfig(String configPath) async {
    final res = await _http
        .put(
          Uri.parse('$_httpBase/configs?force=true'),
          headers: _headers,
          body: jsonEncode({'path': configPath}),
        )
        .timeout(const Duration(seconds: 8));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('Failed to reload config: ${res.body}');
    }
  }

  Stream<TrafficSnapshot> trafficStream() async* {
    final uri = '$_wsBase/traffic';
    final socket = await WebSocket.connect(uri, headers: _headers);
    try {
      await for (final event in socket) {
        if (event is String) {
          final data = jsonDecode(event) as Map<String, dynamic>;
          yield TrafficSnapshot(
            upBytesPerSec: (data['up'] as num?)?.toInt() ?? 0,
            downBytesPerSec: (data['down'] as num?)?.toInt() ?? 0,
          );
        }
      }
    } finally {
      await socket.close();
    }
  }

  Stream<int> memoryBytesStream() async* {
    final uri = '$_wsBase/memory';
    final socket = await WebSocket.connect(uri, headers: _headers);
    try {
      await for (final event in socket) {
        if (event is String) {
          final data = jsonDecode(event) as Map<String, dynamic>;
          yield (data['inuse'] as num?)?.toInt() ?? 0;
        }
      }
    } finally {
      await socket.close();
    }
  }

  void dispose() {
    _http.close();
  }
}
