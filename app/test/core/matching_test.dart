import 'package:flutter_test/flutter_test.dart';
import 'package:check_app/core/core.dart';

void main() {
  group('Normalizers', () {
    test('IdNormalizer converts TDLib IDs to bare positive IDs', () {
      expect(IdNormalizer.toBareId(-1001234567890), equals(1234567890));
      expect(IdNormalizer.toBareId(-987654321), equals(987654321));
      expect(IdNormalizer.toBareId(555666777), equals(555666777));

      expect(IdNormalizer.tryParseToBareId('-1001234567890'), equals(1234567890));
      expect(IdNormalizer.tryParseToBareId(null), isNull);
      expect(IdNormalizer.tryParseToBareId(''), isNull);
    });

    test('UsernameNormalizer normalizes handles and links', () {
      expect(UsernameNormalizer.normalize('@My_Channel'), equals('my_channel'));
      expect(
        UsernameNormalizer.normalize('https://t.me/My_Channel?start=123'),
        equals('my_channel'),
      );
      expect(
        UsernameNormalizer.normalize('http://telegram.me/My_Channel/#tag'),
        equals('my_channel'),
      );
      expect(
        UsernameNormalizer.normalize('https://t.me/+PrivateInviteHash'),
        isEmpty,
      );
      expect(
        UsernameNormalizer.normalize('https://t.me/joinchat/OldInviteHash'),
        isEmpty,
      );
      expect(UsernameNormalizer.normalize(null), isEmpty);
    });

    test('UsernameNormalizer extracts invite hashes', () {
      expect(
        UsernameNormalizer.extractInviteHash('https://t.me/+AbCdEf123'),
        equals('AbCdEf123'),
      );
      expect(
        UsernameNormalizer.extractInviteHash('https://t.me/joinchat/XyZ789'),
        equals('XyZ789'),
      );
      expect(
        UsernameNormalizer.extractInviteHash('+QuickSlug'),
        equals('QuickSlug'),
      );
      expect(
        UsernameNormalizer.extractInviteHash('PlainSlug'),
        equals('PlainSlug'),
      );
    });

    test('TitleNormalizer cleans and detects similarities', () {
      expect(
        TitleNormalizer.normalize('  «Экстремистский — Вестник!» 📢 '),
        equals('экстремистский вестник'),
      );

      expect(
        TitleNormalizer.isPossibleMatch(
          '«Независимый канал»',
          'независимый канал',
        ),
        isTrue,
      );

      expect(
        TitleNormalizer.isPossibleMatch(
          'Новости Беларуси и Мира',
          'Новости Беларуси',
        ),
        isTrue,
      );

      // Short dissimilar strings
      expect(TitleNormalizer.isPossibleMatch('Чат', 'Бот'), isFalse);
    });
  });

  group('RegistryMatcher (SPEC Section 7)', () {
    final registry = [
      const ListEntry(
        entryId: 'e-101',
        origin: 'official',
        tgId: 1000001,
        type: 'channel',
        usernames: ['official_news'],
        title: 'Официальные Новости',
      ),
      const ListEntry(
        entryId: 'e-102',
        origin: 'official',
        tgId: null, // unresolved ID
        type: 'channel',
        usernames: ['secret_digest'],
        inviteHashes: ['SpecialHash42'],
        title: 'Секретный Дайджест',
      ),
      const ListEntry(
        entryId: 'e-103',
        origin: 'manual',
        tgId: 1000003,
        type: 'chat',
        usernames: [],
        inviteHashes: [],
        title: 'Запрещенное Сообщество Чат',
      ),
    ];

    late RegistryMatcher matcher;

    setUp(() {
      matcher = RegistryMatcher(registry);
    });

    test('Step 1: Matches by ID (TDLib supergroup ID -100...)', () {
      final userChats = [
        const UserChat(
          id: -1001000001, // matches e-101 bare ID 1000001
          title: 'Different Title',
          username: 'different_username',
        ),
      ];

      final report = matcher.matchChats(userChats);

      expect(report.totalChatsScanned, equals(1));
      expect(report.exactMatches.length, equals(1));
      expect(report.possibleMatches, isEmpty);

      final match = report.exactMatches.first;
      expect(match.entry.entryId, equals('e-101'));
      expect(match.kind, equals(MatchKind.exactById));
      expect(match.isExact, isTrue);
    });

    test('Step 2: Matches by Username', () {
      final userChats = [
        const UserChat(
          id: -1009999999, // Unknown ID
          title: 'Random Chat',
          username: '@SECRET_DIGEST', // matches e-102 case-insensitively
        ),
      ];

      final report = matcher.matchChats(userChats);

      expect(report.exactMatches.length, equals(1));
      expect(report.possibleMatches, isEmpty);

      final match = report.exactMatches.first;
      expect(match.entry.entryId, equals('e-102'));
      expect(match.kind, equals(MatchKind.exactByUsername));
    });

    test('Step 3: Matches by Invite Hash', () {
      final userChats = [
        const UserChat(
          id: -1008888888,
          title: 'Private Group',
          inviteHashes: ['https://t.me/+SpecialHash42'], // matches e-102
        ),
      ];

      final report = matcher.matchChats(userChats);

      expect(report.exactMatches.length, equals(1));
      final match = report.exactMatches.first;
      expect(match.entry.entryId, equals('e-102'));
      expect(match.kind, equals(MatchKind.exactByInviteHash));
    });

    test('Step 4: Matches by Title (Possible match)', () {
      final userChats = [
        const UserChat(
          id: -1007777777, // Unrelated ID
          title: '«Запрещенное Сообщество Чат»', // matches e-103 by title
          username: 'innocent_slug',
        ),
      ];

      final report = matcher.matchChats(userChats);

      expect(report.exactMatches, isEmpty);
      expect(report.possibleMatches.length, equals(1));

      final match = report.possibleMatches.first;
      expect(match.entry.entryId, equals('e-103'));
      expect(match.kind, equals(MatchKind.possibleByTitle));
      expect(match.isPossible, isTrue);
      expect(match.isExact, isFalse);
    });

    test('Deduplicates multiple matching criteria for the same chat and entry', () {
      final userChats = [
        const UserChat(
          id: -1001000001, // matches e-101 by ID
          title: 'Официальные Новости', // also matches e-101 by title
          username: 'official_news', // also matches e-101 by username
        ),
      ];

      final report = matcher.matchChats(userChats);

      // Must produce exactly 1 match result (the highest priority exact match), not 3 duplicates
      expect(report.exactMatches.length, equals(1));
      expect(report.possibleMatches, isEmpty);
      expect(report.exactMatches.first.entry.entryId, equals('e-101'));
      expect(report.exactMatches.first.kind, equals(MatchKind.exactById));
    });

    test('Reports zero matches when user chats are completely benign', () {
      final userChats = [
        const UserChat(
          id: -1005555555,
          title: 'Моя Семья Чат',
          username: 'my_family_chat',
        ),
        const UserChat(
          id: 12345,
          title: 'Друг Иван',
        ),
      ];

      final report = matcher.matchChats(userChats);

      expect(report.totalChatsScanned, equals(2));
      expect(report.hasAnyMatches, isFalse);
      expect(report.hasExactMatches, isFalse);
      expect(report.exactMatches, isEmpty);
      expect(report.possibleMatches, isEmpty);
    });
  });
}
