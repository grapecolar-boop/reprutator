import 'dart:io' as io;

import 'package:flutter_test/flutter_test.dart';
import 'package:tdlib/td_api.dart';
import 'package:check_app/core/core.dart';
import 'package:check_app/telegram/telegram.dart';

class MockListDownloader extends ListDownloader {
  final Future<ListManifest> Function() onFetch;

  MockListDownloader(this.onFetch)
      : super(listUri: Uri.parse('https://example.com/list.json'));

  @override
  Future<ListManifest> fetchList({bool forceRefresh = false}) => onFetch();
}

class TestBridge implements TelegramBridge {
  final List<TdFunction> sentFunctions = [];
  final List<TdObject> queue = [];
  TdObject? Function(TdFunction function, dynamic extra)? onRequest;

  @override
  int createClient() => 1;

  @override
  void send(int clientId, TdFunction function, [dynamic extra]) {
    sentFunctions.add(function);
    if (onRequest != null) {
      final res = onRequest!(function, extra);
      if (res != null) {
        queue.add(res);
      }
    }
  }

  @override
  TdObject? receive([double timeout = 1.0]) {
    if (queue.isNotEmpty) {
      return queue.removeAt(0);
    }
    return null;
  }

  @override
  TdObject? execute(TdFunction function) {
    if (function is SetLogVerbosityLevel) {
      return const Ok();
    }
    return null;
  }

  @override
  void destroyClient(int clientId) {}

  void pushUpdate(TdObject update) {
    queue.add(update);
  }
}

const testPermissions = ChatPermissions(
  canSendBasicMessages: true,
  canSendAudios: false,
  canSendDocuments: false,
  canSendPhotos: false,
  canSendVideos: false,
  canSendVideoNotes: false,
  canSendVoiceNotes: false,
  canSendPolls: false,
  canSendOtherMessages: false,
  canAddWebPagePreviews: false,
  canChangeInfo: false,
  canInviteUsers: false,
  canPinMessages: false,
  canManageTopics: false,
);

const testNotificationSettings = ChatNotificationSettings(
  useDefaultMuteFor: false,
  muteFor: 0,
  useDefaultSound: false,
  soundId: 0,
  useDefaultShowPreview: false,
  showPreview: false,
  useDefaultMuteStories: false,
  muteStories: false,
  useDefaultStorySound: false,
  storySoundId: 0,
  useDefaultShowStorySender: false,
  showStorySender: false,
  useDefaultDisablePinnedMessageNotifications: false,
  disablePinnedMessageNotifications: false,
  useDefaultDisableMentionNotifications: false,
  disableMentionNotifications: false,
);

const testVideoChat = VideoChat(groupCallId: 0, hasParticipants: false);

Chat createTestChat({
  required int id,
  required String title,
  required ChatType type,
  dynamic extra,
}) {
  return Chat(
    id: id,
    type: type,
    title: title,
    permissions: testPermissions,
    positions: const [],
    hasProtectedContent: false,
    isTranslatable: false,
    isMarkedAsUnread: false,
    isBlocked: false,
    hasScheduledMessages: false,
    canBeDeletedOnlyForSelf: false,
    canBeDeletedForAllUsers: false,
    canBeReported: false,
    defaultDisableNotification: false,
    unreadCount: 0,
    lastReadInboxMessageId: 0,
    lastReadOutboxMessageId: 0,
    unreadMentionCount: 0,
    unreadReactionCount: 0,
    notificationSettings: testNotificationSettings,
    availableReactions: const ChatAvailableReactionsAll(),
    messageAutoDeleteTime: 0,
    themeName: '',
    videoChat: testVideoChat,
    replyMarkupMessageId: 0,
    clientData: '',
    extra: extra,
  );
}

void main() {
  group('CheckCoordinator', () {
    late io.Directory tempDir;

    setUp(() {
      tempDir = io.Directory.systemTemp.createTempSync('check_coordinator_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    test('mock data mode completes successfully with MatchReport', () async {
      final coordinator = CheckCoordinator(
        useMockData: true,
        mockMatchesEnabled: true,
      );

      expect(coordinator.stage, equals(CheckStage.idle));
      expect(coordinator.report, isNull);

      final future = coordinator.startCheck();
      expect(coordinator.stage, equals(CheckStage.downloadingList));

      await future;

      expect(coordinator.stage, equals(CheckStage.completed));
      expect(coordinator.report, isNotNull);
      expect(coordinator.report!.exactMatches, isNotEmpty);
      expect(coordinator.manifest, isNotNull);

      // Verify leaveChat
      final left = await coordinator.leaveChat(12345);
      expect(left, isTrue);

      // Verify terminateAndWipe resets state
      await coordinator.terminateAndWipe();
      expect(coordinator.stage, equals(CheckStage.idle));
      expect(coordinator.report, isNull);
    });

    test('stops on SignatureVerificationException and notifies listeners', () async {
      final downloader = MockListDownloader(() async {
        throw const SignatureVerificationException('Ed25519 signature verification failed');
      });

      final coordinator = CheckCoordinator(
        listDownloader: downloader,
        useMockData: false,
      );

      final stages = <CheckStage>[];
      coordinator.addListener(() {
        stages.add(coordinator.stage);
      });

      await coordinator.startCheck();

      expect(coordinator.stage, equals(CheckStage.signatureError));
      expect(coordinator.errorMessage, contains('Ed25519 signature verification failed'));
      expect(coordinator.report, isNull);
      expect(stages, contains(CheckStage.signatureError));
      expect(stages, isNot(contains(CheckStage.waitingTelegramAuth)));
    });

    test('stops on ListFetchException and enables retry', () async {
      int attempts = 0;
      final downloader = MockListDownloader(() async {
        attempts++;
        if (attempts == 1) {
          throw const ListFetchException('Network unreachable');
        }
        return ListManifest(
          schema: 1,
          version: 1,
          generatedAt: DateTime.utc(2026, 11, 12),
          sourceUpdatedAt: '2026-11-12',
          entries: const [],
        );
      });

      final coordinator = CheckCoordinator(
        listDownloader: downloader,
        useMockData: false,
      );

      await coordinator.startCheck();

      expect(coordinator.stage, equals(CheckStage.networkError));
      expect(coordinator.errorMessage, contains('Network unreachable'));

      // Retry (second attempt succeeds list fetch, falls into empty session manager mock)
      final coordinator2 = CheckCoordinator(
        listDownloader: downloader,
        useMockData: true,
      );
      await coordinator2.startCheck();
      expect(coordinator2.stage, equals(CheckStage.completed));
    });

    test('full pipeline with simulated TelegramSessionManager and matching', () async {
      final downloader = MockListDownloader(() async {
        return ListManifest(
          schema: 1,
          version: 1,
          generatedAt: DateTime.utc(2026, 11, 12),
          sourceUpdatedAt: '2026-11-12',
          entries: const [
            ListEntry(
              entryId: 'e-1',
              origin: 'official',
              tgId: 1234567,
              type: 'channel',
              usernames: ['bad_channel'],
              inviteHashes: [],
              title: 'Extremist Channel',
              sourceUrl: 'https://mininform.gov.by',
              addedAt: '2026-10-01',
            ),
          ],
        );
      });

      final bridge = TestBridge();
      bridge.onRequest = (function, extra) {
        if (function is SetTdlibParameters) {
          return const Ok();
        }
        if (function is RequestQrCodeAuthentication) {
          return const Ok();
        }
        if (function is GetChats) {
          return Chats(totalCount: 1, chatIds: const [-1001234567], extra: extra);
        }
        if (function is GetChat && function.chatId == -1001234567) {
          return createTestChat(
            id: -1001234567,
            title: 'Extremist Channel',
            type: const ChatTypeSupergroup(supergroupId: 5001, isChannel: true),
            extra: extra,
          );
        }
        if (function is GetSupergroup && function.supergroupId == 5001) {
          return Supergroup(
            id: 5001,
            usernames: const Usernames(
              activeUsernames: ['bad_channel'],
              disabledUsernames: [],
              editableUsername: '',
            ),
            date: 0,
            status: const ChatMemberStatusMember(),
            memberCount: 200,
            hasLinkedChat: false,
            hasLocation: false,
            signMessages: false,
            joinToSendMessages: false,
            joinByRequest: false,
            isSlowModeEnabled: false,
            isChannel: true,
            isBroadcastGroup: false,
            isForum: false,
            isVerified: false,
            restrictionReason: '',
            isScam: false,
            isFake: false,
            extra: extra,
          );
        }
        if (function is LeaveChat) {
          return Ok(extra: extra);
        }
        if (function is LogOut) {
          return Ok(extra: extra);
        }
        return null;
      };

      final sessionManager = TelegramSessionManager(
        config: const TelegramConfig(apiId: 12345, apiHash: 'hash123'),
        databaseDirectory: tempDir,
        bridge: bridge,
      );

      final coordinator = CheckCoordinator(
        listDownloader: downloader,
        sessionManager: sessionManager,
        useMockData: false,
      );

      final stages = <CheckStage>[];
      coordinator.addListener(() {
        stages.add(coordinator.stage);
      });

      // Start check in background
      final checkFuture = coordinator.startCheck();

      // Pump initial TDLib state: wait parameters
      await Future.delayed(const Duration(milliseconds: 20));
      bridge.pushUpdate(const UpdateAuthorizationState(
        authorizationState: AuthorizationStateWaitTdlibParameters(),
      ));
      await Future.delayed(const Duration(milliseconds: 20));

      // TDLib asks for phone -> session manager automatically sends RequestQrCodeAuthentication
      bridge.pushUpdate(const UpdateAuthorizationState(
        authorizationState: AuthorizationStateWaitPhoneNumber(),
      ));
      await Future.delayed(const Duration(milliseconds: 20));

      // TDLib emits QR code link
      bridge.pushUpdate(const UpdateAuthorizationState(
        authorizationState: AuthorizationStateWaitOtherDeviceConfirmation(
          link: 'tg://login?token=simulated_qr_token_123',
        ),
      ));
      await Future.delayed(const Duration(milliseconds: 20));

      expect(coordinator.stage, equals(CheckStage.waitingTelegramAuth));
      expect(coordinator.qrCodeLink, equals('tg://login?token=simulated_qr_token_123'));

      // User scans QR code -> TDLib authorizes
      bridge.pushUpdate(const UpdateAuthorizationState(
        authorizationState: AuthorizationStateReady(),
      ));

      await checkFuture;

      expect(coordinator.stage, equals(CheckStage.completed));
      expect(coordinator.report, isNotNull);
      expect(coordinator.report!.exactMatches.length, equals(1));
      expect(coordinator.report!.exactMatches.first.chat.title, equals('Extremist Channel'));
      expect(coordinator.report!.exactMatches.first.kind, equals(MatchKind.exactById));

      // Leave chat
      final left = await coordinator.leaveChat(-1001234567);
      expect(left, isTrue);

      // Verify terminate and wipe
      await coordinator.terminateAndWipe();
      expect(coordinator.stage, equals(CheckStage.idle));
      expect(coordinator.report, isNull);
      expect(tempDir.existsSync(), isFalse);
    });

    test('activeCoordinator and wipeActiveSession static lifecycle hook', () async {
      final coordinator = CheckCoordinator(
        useMockData: true,
        mockMatchesEnabled: true,
      );

      await coordinator.startCheck();
      expect(CheckCoordinator.activeCoordinator, equals(coordinator));
      expect(coordinator.stage, equals(CheckStage.completed));

      await CheckCoordinator.wipeActiveSession();
      expect(CheckCoordinator.activeCoordinator, isNull);
      expect(coordinator.stage, equals(CheckStage.idle));
    });
  });
}
