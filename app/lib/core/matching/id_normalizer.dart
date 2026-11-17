/// Utility for normalizing Telegram identifiers.
/// Matches behavior of `to_bare_id` in scripts/resolve.py.
class IdNormalizer {
  IdNormalizer._();

  /// Converts a Telegram ID into a bare positive integer ID (without -100 or - prefix).
  ///
  /// Examples:
  /// - -1001234567890 -> 1234567890 (supergroup/channel)
  /// - -123456789     -> 123456789  (basic group)
  /// - 1234567890     -> 1234567890 (user / bare ID)
  static int toBareId(int rawId) {
    if (rawId >= 0) return rawId;

    final s = rawId.toString();
    if (s.startsWith('-100')) {
      final stripped = s.substring(4);
      return int.tryParse(stripped) ?? rawId.abs();
    }
    if (s.startsWith('-')) {
      final stripped = s.substring(1);
      return int.tryParse(stripped) ?? rawId.abs();
    }
    return rawId.abs();
  }

  /// Extracts bare ID from string or returns null.
  static int? tryParseToBareId(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) return toBareId(raw);
    final s = raw.toString().trim();
    if (s.isEmpty) return null;
    final parsed = int.tryParse(s);
    if (parsed != null) return toBareId(parsed);
    return null;
  }
}
