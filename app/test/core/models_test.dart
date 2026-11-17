import 'package:flutter_test/flutter_test.dart';
import 'package:check_app/core/core.dart';

void main() {
  group('ListManifest & ListEntry Models', () {
    const sampleJson = '''
{
  "schema": 1,
  "version": 128,
  "generated_at": "2026-11-11T10:00:00Z",
  "source_updated_at": "2026-11-10",
  "entries": [
    {
      "entry_id": "e-000123",
      "origin": "official",
      "tg_id": 1234567890,
      "type": "channel",
      "usernames": ["example_channel", "@Second_Handle"],
      "invite_hashes": ["+AbCd123", "joinchat/XyZ"],
      "title": "Example Channel Title",
      "source_url": "https://mininform.gov.by/item1",
      "added_at": "2026-10-01"
    },
    {
      "entry_id": "e-000124",
      "origin": "manual",
      "tg_id": null,
      "type": "chat",
      "usernames": [],
      "invite_hashes": [],
      "title": "Manual Item Without ID",
      "source_url": "",
      "added_at": "2026-11-01"
    }
  ]
}
''';

    test('parses valid manifest according to SPEC Section 5', () {
      final manifest = ListManifest.fromString(sampleJson);

      expect(manifest.schema, equals(1));
      expect(manifest.version, equals(128));
      expect(manifest.sourceUpdatedAt, equals('2026-11-10'));
      expect(manifest.generatedAt.toIso8601String(), equals('2026-11-11T10:00:00.000Z'));
      expect(manifest.entries.length, equals(2));

      final first = manifest.entries[0];
      expect(first.entryId, equals('e-000123'));
      expect(first.origin, equals('official'));
      expect(first.tgId, equals(1234567890));
      expect(first.type, equals('channel'));
      expect(first.usernames, equals(['example_channel', '@second_handle']));
      expect(first.inviteHashes, equals(['+AbCd123', 'joinchat/XyZ']));
      expect(first.title, equals('Example Channel Title'));
      expect(first.sourceUrl, equals('https://mininform.gov.by/item1'));
      expect(first.addedAt, equals('2026-10-01'));

      final second = manifest.entries[1];
      expect(second.entryId, equals('e-000124'));
      expect(second.origin, equals('manual'));
      expect(second.tgId, isNull);
    });

    test('serializes to JSON and back faithfully', () {
      final manifest = ListManifest.fromString(sampleJson);
      final jsonMap = manifest.toJson();
      final reconstructed = ListManifest.fromJson(jsonMap);

      expect(reconstructed.schema, equals(manifest.schema));
      expect(reconstructed.version, equals(manifest.version));
      expect(reconstructed.entries.length, equals(manifest.entries.length));
      expect(reconstructed.entries.first.entryId, equals(manifest.entries.first.entryId));
    });

    test('throws ListValidationException when schema != 1', () {
      const invalidSchemaJson = '{"schema": 2, "version": 1, "entries": []}';
      expect(
        () => ListManifest.fromString(invalidSchemaJson),
        throwsA(isA<ListValidationException>()),
      );
    });

    test('throws ListValidationException when version <= 0 or missing', () {
      const invalidVersionJson = '{"schema": 1, "version": 0, "entries": []}';
      expect(
        () => ListManifest.fromString(invalidVersionJson),
        throwsA(isA<ListValidationException>()),
      );
    });

    test('anti-rollback validation works correctly', () {
      final manifest = ListManifest.fromString(sampleJson); // version 128

      // Same or newer version should not throw
      expect(() => manifest.ensureNotRollback(120), returnsNormally);
      expect(() => manifest.ensureNotRollback(128), returnsNormally);

      // Older version must throw rollback exception
      expect(
        () => manifest.ensureNotRollback(129),
        throwsA(isA<ListValidationException>()),
      );
    });

    test('ListEntry parses string tg_id gracefully', () {
      final entry = ListEntry.fromJson({
        'entry_id': 'e-999',
        'tg_id': ' 987654321 ',
        'type': 'channel',
      });
      expect(entry.tgId, equals(987654321));
    });
  });

  group('UserChat and MatchResult', () {
    test('UserChat properties and equality', () {
      const chat1 = UserChat(
        id: -1001234567890,
        title: 'Test Channel',
        username: 'test_ch',
      );
      const chat2 = UserChat(
        id: -1001234567890,
        title: 'Test Channel',
        username: 'test_ch',
      );
      expect(chat1, equals(chat2));
      expect(chat1.hashCode, equals(chat2.hashCode));
    });

    test('MatchResult classification helpers', () {
      const chat = UserChat(id: 123, title: 'Chat');
      const entry = ListEntry(
        entryId: 'e-1',
        origin: 'official',
        type: 'channel',
      );

      const exact = MatchResult(
        chat: chat,
        entry: entry,
        kind: MatchKind.exactById,
        reason: 'ID match',
      );
      expect(exact.isExact, isTrue);
      expect(exact.isPossible, isFalse);

      const possible = MatchResult(
        chat: chat,
        entry: entry,
        kind: MatchKind.possibleByTitle,
        reason: 'Title similarity',
      );
      expect(possible.isExact, isFalse);
      expect(possible.isPossible, isTrue);
    });
  });
}
