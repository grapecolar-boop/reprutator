import '../../core/core.dart';

/// Provides mock data for demonstrating UI screens and matching flow.
class MockData {
  MockData._();

  /// Mock extremist registry manifest according to SPEC Section 5.
  static final ListManifest sampleManifest = ListManifest(
    schema: 1,
    version: 142,
    generatedAt: DateTime.parse('2026-11-11T12:00:00Z'),
    sourceUpdatedAt: '2026-11-10',
    entries: [
      const ListEntry(
        entryId: 'e-000101',
        origin: 'official',
        tgId: 1001234567, // Bare ID
        type: 'channel',
        usernames: ['extremist_channel', 'bad_feed'],
        title: 'Запрещённый Канал Новости',
        sourceUrl: 'https://mininform.gov.by/extremist/item1',
        addedAt: '2026-09-15',
      ),
      const ListEntry(
        entryId: 'e-000102',
        origin: 'official',
        tgId: 1002345678,
        type: 'chat',
        inviteHashes: ['SecretExtremist42'],
        title: 'Закрытый Чат Координации',
        sourceUrl: 'https://mininform.gov.by/extremist/item2',
        addedAt: '2026-10-01',
      ),
      const ListEntry(
        entryId: 'e-000103',
        origin: 'manual',
        tgId: null,
        type: 'channel',
        usernames: ['banned_digest'],
        title: 'Сводка Событий Минск',
        sourceUrl: 'manual.json#12',
        addedAt: '2026-10-20',
      ),
      const ListEntry(
        entryId: 'e-000104',
        origin: 'official',
        tgId: 999999999,
        type: 'channel',
        usernames: [],
        title: 'Белорусский Экстремистский Вестник',
        sourceUrl: 'https://mininform.gov.by/extremist/item4',
        addedAt: '2026-11-05',
      ),
    ],
  );

  /// Mock user subscriptions containing exact matches and possible matches.
  static final List<UserChat> chatsWithMatches = [
    // 1. Exact match by ID & username
    const UserChat(
      id: -1001001234567, // Supergroup TDLib ID matching e-000101
      title: 'Запрещённый Канал Новости',
      username: 'extremist_channel',
      type: 'channel',
    ),
    // 2. Exact match by invite link hash
    const UserChat(
      id: -100555666777,
      title: 'Координация Группа',
      inviteHashes: ['https://t.me/+SecretExtremist42'],
      type: 'supergroup',
    ),
    // 3. Possible match by title similarity
    const UserChat(
      id: -100888999111,
      title: '«Белорусский Экстремистский Вестник»',
      username: 'innocent_daily_bel',
      type: 'channel',
    ),
    // 4. Safe chat
    const UserChat(
      id: -100444333222,
      title: 'Кулинарный Клуб Минск',
      username: 'minsk_food',
      type: 'supergroup',
    ),
    // 5. Safe personal chat
    const UserChat(
      id: 123456789,
      title: 'Семья и Друзья',
      type: 'private_chat',
    ),
  ];

  /// Clean subscription list without any matches.
  static final List<UserChat> cleanChats = [
    const UserChat(
      id: -100333444555,
      title: 'Новости Спорта и Футбола',
      username: 'sport_by_official',
      type: 'channel',
    ),
    const UserChat(
      id: -100777888999,
      title: 'IT Работа и Вакансии Минск',
      username: 'it_jobs_minsk',
      type: 'supergroup',
    ),
    const UserChat(
      id: 987654321,
      title: 'Коллеги по проекту',
      type: 'basic_group',
    ),
  ];

  /// Runs mock matching using the core engine.
  static MatchReport runMockScan({required bool hasMatches}) {
    final matcher = RegistryMatcher.fromManifest(sampleManifest);
    final chats = hasMatches ? chatsWithMatches : cleanChats;
    return matcher.matchChats(chats);
  }
}
