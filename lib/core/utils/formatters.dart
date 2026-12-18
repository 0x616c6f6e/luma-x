/// Formatting and URL helper utilities.
abstract final class LumaFormatters {
  static String formatSpeed(int bytesPerSec) {
    if (bytesPerSec < 1024) return '$bytesPerSec B/s';
    final kb = bytesPerSec / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB/s';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB/s';
  }

  static String formatMemory(int bytes) {
    if (bytes <= 0) return '0.0 MB';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  /// Prepends a GitHub mirror prefix if configured and target is a GitHub URL.
  static String applyMirror(String rawUrl, String mirrorPrefix) {
    final trimmedPrefix = mirrorPrefix.trim();
    if (trimmedPrefix.isEmpty) return rawUrl.trim();

    final target = rawUrl.trim();
    final isGitHub = target.startsWith('https://raw.githubusercontent.com/') ||
        target.startsWith('https://github.com/');
    if (!isGitHub) return target;

    final normalizedPrefix =
        trimmedPrefix.endsWith('/') ? trimmedPrefix : '$trimmedPrefix/';
    return '$normalizedPrefix$target';
  }
}
