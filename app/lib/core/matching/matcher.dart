import 'package:meta/meta.dart';
import '../models/list_entry.dart';
import '../models/list_manifest.dart';
import '../models/match_result.dart';
import '../models/user_chat.dart';
import 'id_normalizer.dart';
import 'title_normalizer.dart';
import 'username_normalizer.dart';

/// Comprehensive report of the matching process.
@immutable
class MatchReport {
  /// Guaranteed/exact matches (by ID, username, or invite hash).
  final List<MatchResult> exactMatches;

  /// Possible matches (by title similarity).
  final List<MatchResult> possibleMatches;

  /// Total number of user chats scanned.
  final int totalChatsScanned;

  /// Timestamp when matching was executed.
  final DateTime scannedAt;

  const MatchReport({
    required this.exactMatches,
    required this.possibleMatches,
    required this.totalChatsScanned,
    required this.scannedAt,
  });

  /// True if any matches (exact or possible) were detected.
  bool get hasAnyMatches => exactMatches.isNotEmpty || possibleMatches.isNotEmpty;

  /// True if exact matches were found.
  bool get hasExactMatches => exactMatches.isNotEmpty;

  @override
  String toString() =>
      'MatchReport(scanned: $totalChatsScanned, exact: ${exactMatches.length}, possible: ${possibleMatches.length})';
}

/// Pure Dart O(N) matching engine (SPEC.md Section 7).
/// Operates strictly locally without any network requests.
class RegistryMatcher {
  final Map<int, List<ListEntry>> _byTgId = {};
  final Map<String, List<ListEntry>> _byUsername = {};
  final Map<String, List<ListEntry>> _byInviteHash = {};
  final List<ListEntry> _titleEntries = [];

  /// Create matcher from an indexed list of extremist entries.
  RegistryMatcher(Iterable<ListEntry> entries) {
    _indexEntries(entries);
  }

  /// Create matcher directly from a [ListManifest].
  factory RegistryMatcher.fromManifest(ListManifest manifest) {
    return RegistryMatcher(manifest.entries);
  }

  void _indexEntries(Iterable<ListEntry> entries) {
    for (final entry in entries) {
      // 1. Index by bare Telegram ID
      if (entry.tgId != null) {
        final bare = IdNormalizer.toBareId(entry.tgId!);
        if (bare > 0) {
          _byTgId.putIfAbsent(bare, () => []).add(entry);
        }
      }

      // 2. Index by normalized usernames
      for (final u in entry.usernames) {
        final norm = UsernameNormalizer.normalize(u);
        if (norm.isNotEmpty) {
          _byUsername.putIfAbsent(norm, () => []).add(entry);
        }
      }

      // 3. Index by invite hashes
      for (final h in entry.inviteHashes) {
        final norm = UsernameNormalizer.extractInviteHash(h);
        if (norm.isNotEmpty) {
          _byInviteHash.putIfAbsent(norm, () => []).add(entry);
        }
      }

      // 4. Index for title matching
      if (entry.title.trim().isNotEmpty) {
        _titleEntries.add(entry);
      }
    }
  }

  /// Matches a collection of user chats against the extremist registry.
  MatchReport matchChats(Iterable<UserChat> chats) {
    final chatList = chats.toList(growable: false);
    final exactResults = <MatchResult>[];
    final possibleResults = <MatchResult>[];

    // Tracks matched pair keys: "${chat.id}:${entry.entryId}" to avoid duplicates
    final matchedPairKeys = <String>{};

    for (final chat in chatList) {
      final chatBareId = IdNormalizer.toBareId(chat.id);
      final chatNormUsername = UsernameNormalizer.normalize(chat.username);
      final chatInviteHashes = chat.inviteHashes
          .map(UsernameNormalizer.extractInviteHash)
          .where((h) => h.isNotEmpty)
          .toSet();

      final currentChatMatchedEntries = <String>{};

      // --- Step 1: Match by ID (exact) ---
      final idEntries = _byTgId[chatBareId];
      if (idEntries != null) {
        for (final entry in idEntries) {
          final pairKey = '${chat.id}:${entry.entryId}';
          if (matchedPairKeys.add(pairKey)) {
            currentChatMatchedEntries.add(entry.entryId);
            exactResults.add(
              MatchResult(
                chat: chat,
                entry: entry,
                kind: MatchKind.exactById,
                reason: 'Exact Telegram ID match ($chatBareId)',
              ),
            );
          }
        }
      }

      // --- Step 2: Match by Username (exact) ---
      if (chatNormUsername.isNotEmpty) {
        final usernameEntries = _byUsername[chatNormUsername];
        if (usernameEntries != null) {
          for (final entry in usernameEntries) {
            final pairKey = '${chat.id}:${entry.entryId}';
            if (matchedPairKeys.add(pairKey)) {
              currentChatMatchedEntries.add(entry.entryId);
              exactResults.add(
                MatchResult(
                  chat: chat,
                  entry: entry,
                  kind: MatchKind.exactByUsername,
                  reason: 'Exact username match (@$chatNormUsername)',
                ),
              );
            }
          }
        }
      }

      // --- Step 3: Match by Invite-hash (exact) ---
      for (final hash in chatInviteHashes) {
        final hashEntries = _byInviteHash[hash];
        if (hashEntries != null) {
          for (final entry in hashEntries) {
            final pairKey = '${chat.id}:${entry.entryId}';
            if (matchedPairKeys.add(pairKey)) {
              currentChatMatchedEntries.add(entry.entryId);
              exactResults.add(
                MatchResult(
                  chat: chat,
                  entry: entry,
                  kind: MatchKind.exactByInviteHash,
                  reason: 'Exact invite link hash match ($hash)',
                ),
              );
            }
          }
        }
      }

      // --- Step 4: Match by Title (possible) ---
      if (chat.title.trim().isNotEmpty) {
        for (final entry in _titleEntries) {
          // Skip if already matched as exact
          if (currentChatMatchedEntries.contains(entry.entryId)) continue;

          final pairKey = '${chat.id}:${entry.entryId}';
          if (matchedPairKeys.contains(pairKey)) continue;

          if (TitleNormalizer.isPossibleMatch(chat.title, entry.title)) {
            if (matchedPairKeys.add(pairKey)) {
              possibleResults.add(
                MatchResult(
                  chat: chat,
                  entry: entry,
                  kind: MatchKind.possibleByTitle,
                  reason:
                      'Possible match by title similarity: "${chat.title}" ~ "${entry.title}"',
                ),
              );
            }
          }
        }
      }
    }

    return MatchReport(
      exactMatches: List.unmodifiable(exactResults),
      possibleMatches: List.unmodifiable(possibleResults),
      totalChatsScanned: chatList.length,
      scannedAt: DateTime.now().toUtc(),
    );
  }
}

/// Convenience aliases for RegistryMatcher
typedef ChatMatcher = RegistryMatcher;
typedef SubscriptionMatcher = RegistryMatcher;
