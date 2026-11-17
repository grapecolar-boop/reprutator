/// Title normalization utilities for detecting possible title matches (SPEC Section 7.4).
class TitleNormalizer {
  TitleNormalizer._();

  static final RegExp _whitespaceRegex = RegExp(r'\s+');
  // Strip common punctuation and decorative symbols while keeping alphanumeric and international letters
  static final RegExp _punctuationRegex = RegExp(r'[\p{P}\p{S}]+', unicode: true);

  /// Cleans and normalizes title strings:
  /// - Lowercases characters
  /// - Strips punctuation and symbols
  /// - Collapses multiple whitespace characters
  static String normalize(String? raw) {
    if (raw == null) return '';
    var s = raw.toLowerCase().trim();
    if (s.isEmpty) return '';

    // Replace punctuation with spaces to prevent word concatenation
    s = s.replaceAll(_punctuationRegex, ' ');
    s = s.replaceAll(_whitespaceRegex, ' ').trim();
    return s;
  }

  /// Evaluates whether [chatTitle] and [entryTitle] are close enough to be a "possible match".
  static bool isPossibleMatch(String chatTitle, String entryTitle) {
    final normChat = normalize(chatTitle);
    final normEntry = normalize(entryTitle);

    if (normChat.isEmpty || normEntry.isEmpty) return false;

    // Minimum meaningful length to avoid false positives on generic single words
    if (normChat.length < 3 || normEntry.length < 3) return false;

    // Exact normalized equality
    if (normChat == normEntry) return true;

    // Substring containment if length is substantial (e.g. at least 6 characters)
    if (normChat.length >= 6 && normEntry.length >= 6) {
      if (normChat.contains(normEntry) || normEntry.contains(normChat)) {
        return true;
      }
    }

    return false;
  }
}
