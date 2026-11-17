import 'package:meta/meta.dart';

/// A single entry in list.json representing an extremist resource.
@immutable
class ListEntry {
  /// Unique entry identifier (e.g. "e-000123").
  final String entryId;

  /// Origin of the record: "official" or "manual".
  final String origin;

  /// Telegram bare numerical ID (without -100 or - prefix).
  final int? tgId;

  /// Peer type: "channel", "chat", "user", or "unknown".
  final String type;

  /// List of canonical lowercase usernames (without @ or URL).
  final List<String> usernames;

  /// List of invite hashes/slugs (without + or joinchat/ prefix).
  final List<String> inviteHashes;

  /// Public title/name of the chat/channel.
  final String title;

  /// Official source URL where material was declared extremist.
  final String sourceUrl;

  /// Date when the entry was added (YYYY-MM-DD).
  final String addedAt;

  const ListEntry({
    required this.entryId,
    required this.origin,
    this.tgId,
    required this.type,
    this.usernames = const [],
    this.inviteHashes = const [],
    this.title = '',
    this.sourceUrl = '',
    this.addedAt = '',
  });

  factory ListEntry.fromJson(Map<String, dynamic> json) {
    final entryId = json['entry_id'] as String? ?? '';
    final origin = json['origin'] as String? ?? 'official';

    final rawTgId = json['tg_id'];
    int? tgId;
    if (rawTgId is int) {
      tgId = rawTgId;
    } else if (rawTgId is String && rawTgId.trim().isNotEmpty) {
      tgId = int.tryParse(rawTgId.trim());
    }

    final type = json['type'] as String? ?? 'unknown';

    final usernamesRaw = json['usernames'];
    final usernames = <String>[];
    if (usernamesRaw is List) {
      for (final item in usernamesRaw) {
        if (item != null) {
          final s = item.toString().trim().toLowerCase();
          if (s.isNotEmpty) usernames.add(s);
        }
      }
    }

    final inviteRaw = json['invite_hashes'];
    final inviteHashes = <String>[];
    if (inviteRaw is List) {
      for (final item in inviteRaw) {
        if (item != null) {
          final s = item.toString().trim();
          if (s.isNotEmpty) inviteHashes.add(s);
        }
      }
    }

    return ListEntry(
      entryId: entryId,
      origin: origin,
      tgId: tgId,
      type: type,
      usernames: List.unmodifiable(usernames),
      inviteHashes: List.unmodifiable(inviteHashes),
      title: (json['title'] as String?)?.trim() ?? '',
      sourceUrl: (json['source_url'] as String?)?.trim() ?? '',
      addedAt: (json['added_at'] as String?)?.trim() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'entry_id': entryId,
      'origin': origin,
      'tg_id': tgId,
      'type': type,
      'usernames': usernames,
      'invite_hashes': inviteHashes,
      'title': title,
      'source_url': sourceUrl,
      'added_at': addedAt,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ListEntry &&
          runtimeType == other.runtimeType &&
          entryId == other.entryId &&
          origin == other.origin &&
          tgId == other.tgId &&
          type == other.type &&
          title == other.title;

  @override
  int get hashCode => Object.hash(entryId, origin, tgId, type, title);

  @override
  String toString() =>
      'ListEntry(id: $entryId, tgId: $tgId, usernames: $usernames, title: "$title")';
}
