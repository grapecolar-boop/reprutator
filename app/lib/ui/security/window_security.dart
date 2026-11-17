import 'package:flutter/services.dart';

/// Manages Android window security flags, primarily FLAG_SECURE (SPEC.md Section 6.2).
/// When enabled, prevents screenshots, screen recordings, and hides app preview in Recent Apps.
class WindowSecurity {
  WindowSecurity._();

  static const MethodChannel _channel = MethodChannel('by.check.app/security');

  /// Enables FLAG_SECURE on the native Android window.
  static Future<bool> enableSecure() async {
    try {
      final res = await _channel.invokeMethod<bool>('enableSecure');
      return res ?? false;
    } catch (_) {
      // Gracefully ignore on unsupported platforms or test environments
      return false;
    }
  }

  /// Disables FLAG_SECURE on the native Android window.
  static Future<bool> disableSecure() async {
    try {
      final res = await _channel.invokeMethod<bool>('disableSecure');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }
}
