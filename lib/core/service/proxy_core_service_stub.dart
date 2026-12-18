import 'proxy_core_service.dart';

/// Web/non-IO stub: returns null so [ProxyCoreService.createDefault] falls back
/// to [MockProxyCoreService].
Future<ProxyCoreService?> tryCreateNativeCoreService({
  String? customPath,
}) async {
  return null;
}
