import 'package:meta/meta.dart';

/// Configuration for Telegram TDLib client (SPEC.md Section 6.4).
@immutable
class TelegramConfig {
  /// Telegram API ID obtained from https://my.telegram.org.
  final int apiId;

  /// Telegram API hash obtained from https://my.telegram.org.
  final String apiHash;

  /// Neutral device model to avoid fingerprinting (SPEC.md Section 6.3).
  final String deviceModel;

  /// Operating system version descriptor.
  final String systemVersion;

  /// Application version descriptor.
  final String applicationVersion;

  /// System language code (e.g. 'ru', 'be', 'en').
  final String systemLanguageCode;

  /// Whether to connect to Telegram test DC.
  final bool useTestDc;

  const TelegramConfig({
    required this.apiId,
    required this.apiHash,
    this.deviceModel = 'Android Device',
    this.systemVersion = 'Android',
    this.applicationVersion = '1.0.0',
    this.systemLanguageCode = 'ru',
    this.useTestDc = false,
  });

  /// Default configuration placeholder for development/testing.
  factory TelegramConfig.defaultConfig({
    int apiId = 94575,
    String apiHash = 'a3406de8d171bb422bb6ddf3bbd800e2',
    String languageCode = 'ru',
  }) {
    return TelegramConfig(
      apiId: apiId,
      apiHash: apiHash,
      systemLanguageCode: languageCode,
    );
  }
}
