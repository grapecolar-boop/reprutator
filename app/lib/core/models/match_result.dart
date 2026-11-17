import 'package:meta/meta.dart';
import 'list_entry.dart';
import 'user_chat.dart';

/// The category/confidence of the match (SPEC.md Section 6.1 and 7).
enum MatchKind {
  /// Exact match by Telegram ID (bare ID comparison).
  exactById,

  /// Exact match by canonical username.
  exactByUsername,

  /// Exact match by invite link hash.
  exactByInviteHash,

  /// Possible match by title/name similarity.
  possibleByTitle,
}

/// The result of comparing a user chat against extremist entries.
@immutable
class MatchResult {
  /// The user's Telegram chat.
  final UserChat chat;

  /// The matching entry from the extremist registry.
  final ListEntry entry;

  /// Kind of match (exact vs possible).
  final MatchKind kind;

  /// Human-readable explanation of why this match was flagged.
  final String reason;

  const MatchResult({
    required this.chat,
    required this.entry,
    required this.kind,
    required this.reason,
  });

  /// True if match is guaranteed/exact (ID, username, or invite hash).
  bool get isExact => kind != MatchKind.possibleByTitle;

  /// True if match is only a title/name similarity.
  bool get isPossible => kind == MatchKind.possibleByTitle;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MatchResult &&
          runtimeType == other.runtimeType &&
          chat == other.chat &&
          entry == other.entry &&
          kind == other.kind;

  @override
  int get hashCode => Object.hash(chat, entry, kind);

  @override
  String toString() =>
      'MatchResult(chat: ${chat.id}, entry: ${entry.entryId}, kind: $kind, reason: "$reason")';
}
