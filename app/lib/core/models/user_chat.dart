import 'package:meta/meta.dart';

/// Represents a local Telegram chat or channel of the user retrieved via TDLib.
@immutable
class UserChat {
  /// Telegram ID as returned by TDLib (may have -100 prefix for supergroups/channels).
  final int id;

  /// Chat or channel title.
  final String title;

  /// Public username (if available), e.g. "my_channel" or "@my_channel".
  final String? username;

  /// Known invite hashes for private chats/channels joined via invite links.
  final List<String> inviteHashes;

  /// Optional chat type description (e.g. "channel", "supergroup", "basic_group").
  final String? type;

  const UserChat({
    required this.id,
    required this.title,
    this.username,
    this.inviteHashes = const [],
    this.type,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserChat &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title &&
          username == other.username;

  @override
  int get hashCode => Object.hash(id, title, username);

  @override
  String toString() =>
      'UserChat(id: $id, title: "$title", username: ${username != null ? "@$username" : "null"})';
}
