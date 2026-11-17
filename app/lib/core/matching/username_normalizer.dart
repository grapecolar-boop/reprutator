/// Normalization utilities for Telegram handles and invite links.
/// Matches behavior of `normalize_username` in scripts/resolve.py and scripts/parser.py.
class UsernameNormalizer {
  UsernameNormalizer._();

  static final RegExp _urlPrefixRegex = RegExp(
    r'^(?:https?://)?(?:www\.)?(?:t\.me|telegram\.me)/',
    caseSensitive: false,
  );

  /// Normalizes a username or Telegram link to a lowercase handle without @ or URL.
  ///
  /// Examples:
  /// - "@My_Channel" -> "my_channel"
  /// - "https://t.me/my_channel?start=1" -> "my_channel"
  /// - "telegram.me/My_Channel/" -> "my_channel"
  /// - "https://t.me/+inviteHash" -> "" (invite link, not a public username)
  static String normalize(String? raw) {
    if (raw == null) return '';
    var s = raw.trim();
    if (s.isEmpty) return '';

    // Remove leading @
    if (s.startsWith('@')) {
      s = s.substring(1);
    }

    // Remove URL schema and host
    s = s.replaceFirst(_urlPrefixRegex, '');

    // Remove query params and fragment
    final questionIdx = s.indexOf('?');
    if (questionIdx != -1) s = s.substring(0, questionIdx);
    final hashIdx = s.indexOf('#');
    if (hashIdx != -1) s = s.substring(0, hashIdx);

    // Trim slashes and whitespace
    s = s.replaceAll(RegExp(r'^/+|/+$'), '').trim();

    // Invite links are not public usernames
    if (s.startsWith('+') || s.toLowerCase().startsWith('joinchat/')) {
      return '';
    }

    // Single segment username
    if (s.contains('/')) {
      s = s.split('/').first;
    }

    return s.toLowerCase();
  }

  /// Extracts invite hash from an invite link, or normalizes an existing invite hash.
  ///
  /// Examples:
  /// - "https://t.me/+AbCdEf123" -> "AbCdEf123"
  /// - "https://t.me/joinchat/AbCdEf123" -> "AbCdEf123"
  /// - "+AbCdEf123" -> "AbCdEf123"
  /// - "AbCdEf123" -> "AbCdEf123"
  static String extractInviteHash(String? raw) {
    if (raw == null) return '';
    var s = raw.trim();
    if (s.isEmpty) return '';

    s = s.replaceFirst(_urlPrefixRegex, '');

    final questionIdx = s.indexOf('?');
    if (questionIdx != -1) s = s.substring(0, questionIdx);
    final hashIdx = s.indexOf('#');
    if (hashIdx != -1) s = s.substring(0, hashIdx);

    s = s.replaceAll(RegExp(r'^/+|/+$'), '').trim();

    if (s.startsWith('+')) {
      return s.substring(1).trim();
    }
    if (s.toLowerCase().startsWith('joinchat/')) {
      return s.substring('joinchat/'.length).trim();
    }

    return s;
  }
}
