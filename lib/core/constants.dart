/// Centralized application constants and iOS identifier placeholders.
abstract final class AppConstants {
  static const String appName = 'Luma-X';
  static const String bundleId = 'com.lumax.app';
  static const String tunnelBundleId = 'com.lumax.app.PacketTunnel';
  static const String appGroupId = 'group.com.lumax.app';
  static const String runtimeConfigFileName = 'runtime.yaml';

  /// Default mihomo External Controller address on local loopback.
  static const String defaultExternalController = '127.0.0.1:9090';
}
