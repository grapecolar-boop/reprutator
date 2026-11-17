import 'dart:io' as io;

import 'package:flutter_test/flutter_test.dart';
import 'package:tdlib/td_api.dart';
import 'package:check_app/telegram/telegram.dart';

/// In-memory mock implementation of TelegramBridge for testing without native binaries.
class TestMockTelegramBridge implements TelegramBridge {
  final List<TdFunction> sentFunctions = [];
  final List<dynamic> sentExtras = [];
  final List<TdObject> queue = [];
  TdObject? Function(TdFunction function, dynamic extra)? onRequest;

  bool isDestroyed = false;
  int verbosityLevel = -1;

  @override
  int createClient() => 1;

  @override
  void send(int clientId, TdFunction function, [dynamic extra]) {
    sentFunctions.add(function);
    sentExtras.add(extra);
    if (onRequest != null) {
      final response = onRequest!(function, extra);
      if (response != null) {
        queue.add(response);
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
      verbosityLevel = function.newVerbosityLevel;
      return const Ok();
    }
    return null;
  }

  @override
  void destroyClient(int clientId) {
    isDestroyed = true;
  }

  void pushUpdate(TdObject update) {
    queue.add(update);
  }
}

const mockPermissions = ChatPermissions(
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

const mockNotificationSettings = ChatNotificationSettings(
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

const mockVideoChat = VideoChat(
  groupCallId: 0,
  hasParticipants: false,
);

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
    permissions: mockPermissions,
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
    notificationSettings: mockNotificationSettings,
    availableReactions: const ChatAvailableReactionsAll(),
    messageAutoDeleteTime: 0,
    themeName: '',
    videoChat: mockVideoChat,
    replyMarkupMessageId: 0,
    clientData: '',
    extra: extra,
  );
}

void main() {
  group('TelegramSessionManager', () {
    late io.Directory tempDir;
    late TelegramConfig config;
    late TestMockTelegramBridge mockBridge;
    late TelegramSessionManager manager;

    setUp(() async {
      tempDir = await io.Directory.systemTemp.createTemp('tdlib_test_');
      config = const TelegramConfig(
        apiId: 12345,
        apiHash: 'test_hash',
        deviceModel: 'Test Device',
      );
      mockBridge = TestMockTelegramBridge();
      manager = TelegramSessionManager(
        config: config,
        databaseDirectory: tempDir,
        bridge: mockBridge,
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('initializes TDLib with log verbosity 0 and correct parameters', () async {
      await manager.initialize();

      // Check TDLib log verbosity was set to 0 (Zero Logging policy)
      expect(mockBridge.verbosityLevel, equals(0));

      // Push AuthorizationStateWaitTdlibParameters
      mockBridge.pushUpdate(
        const UpdateAuthorizationState(
          authorizationState: AuthorizationStateWaitTdlibParameters(),
        ),
      );

      // Allow event loop to process
      await Future.delayed(const Duration(milliseconds: 60));

      final paramFunc = mockBridge.sentFunctions
          .whereType<SetTdlibParameters>()
          .firstOrNull;

      expect(paramFunc, isNotNull);
      expect(paramFunc!.useMessageDatabase, isFalse); // STRICTLY NO message caching
      expect(paramFunc.useFileDatabase, isFalse);
      expect(paramFunc.useChatInfoDatabase, isTrue);
      expect(paramFunc.useSecretChats, isFalse);
      expect(paramFunc.databaseEncryptionKey, isNotEmpty);
      expect(paramFunc.databaseDirectory, equals(tempDir.path));

      await manager.logOutAndWipe();
    });

    test('handles QR code authorization flow', () async {
      await manager.initialize();

      final qrLinks = <String>[];
      final sub = manager.qrCodeStream.listen(qrLinks.add);

      // 1. TDLib asks for phone -> session manager automatically requests QR code
      mockBridge.pushUpdate(
        const UpdateAuthorizationState(
          authorizationState: AuthorizationStateWaitPhoneNumber(),
        ),
      );
      await Future.delayed(const Duration(milliseconds: 60));

      final qrRequest = mockBridge.sentFunctions
          .whereType<RequestQrCodeAuthentication>()
          .firstOrNull;
      expect(qrRequest, isNotNull);

      // 2. TDLib returns QR confirmation link
      const testQrLink = 'tg://login?token=test_token_abc_123';
      mockBridge.pushUpdate(
        const UpdateAuthorizationState(
          authorizationState: AuthorizationStateWaitOtherDeviceConfirmation(
            link: testQrLink,
          ),
        ),
      );
      await Future.delayed(const Duration(milliseconds: 60));

      expect(qrLinks, contains(testQrLink));
      expect(manager.currentState, equals(TelegramAuthState.waitingQrScan));

      // 3. User scans QR code -> TDLib transitions to ready
      mockBridge.pushUpdate(
        const UpdateAuthorizationState(
          authorizationState: AuthorizationStateReady(),
        ),
      );
      await Future.delayed(const Duration(milliseconds: 60));

      expect(manager.currentState, equals(TelegramAuthState.ready));

      await sub.cancel();
      await manager.logOutAndWipe();
    });

    test('loads chat metadata only and never requests messages', () async {
      await manager.initialize();

      // Configure mockBridge response handler
      mockBridge.onRequest = (func, extra) {
        if (func is GetChats) {
          return Chats(totalCount: 2, chatIds: [1001, 1002], extra: extra);
        }
        if (func is GetChat) {
          if (func.chatId == 1001) {
            return createTestChat(
              id: 1001,
              title: 'Test Channel News',
              type: const ChatTypeSupergroup(supergroupId: 501, isChannel: true),
              extra: extra,
            );
          } else if (func.chatId == 1002) {
            return createTestChat(
              id: 1002,
              title: 'Friend Chat',
              type: const ChatTypePrivate(userId: 601),
              extra: extra,
            );
          }
        }
        if (func is GetSupergroup) {
          return Supergroup(
            id: 501,
            usernames: const Usernames(
              activeUsernames: ['news_channel_official'],
              disabledUsernames: [],
              editableUsername: '',
            ),
            date: 0,
            status: const ChatMemberStatusMember(),
            memberCount: 100,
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
        if (func is GetUser) {
          return User(
            id: 601,
            firstName: 'Friend',
            lastName: '',
            usernames: null,
            phoneNumber: '',
            status: const UserStatusEmpty(),
            profilePhoto: null,
            emojiStatus: null,
            isContact: true,
            isMutualContact: true,
            isCloseFriend: false,
            isVerified: false,
            isPremium: false,
            isSupport: false,
            restrictionReason: '',
            isScam: false,
            isFake: false,
            hasActiveStories: false,
            hasUnreadActiveStories: false,
            haveAccess: true,
            type: const UserTypeRegular(),
            languageCode: 'ru',
            addedToAttachmentMenu: false,
            extra: extra,
          );
        }
        return null;
      };

      // Transition to ready
      mockBridge.pushUpdate(
        const UpdateAuthorizationState(
          authorizationState: AuthorizationStateReady(),
        ),
      );
      await Future.delayed(const Duration(milliseconds: 60));

      final chats = await manager.loadChatsMetadata(limit: 10);

      expect(chats.length, equals(2));
      expect(chats[0].id, equals(1001));
      expect(chats[0].title, equals('Test Channel News'));
      expect(chats[0].username, equals('news_channel_official'));
      expect(chats[0].type, equals('channel'));

      expect(chats[1].id, equals(1002));
      expect(chats[1].title, equals('Friend Chat'));
      expect(chats[1].type, equals('private_chat'));

      // Check that NO message reading functions were sent
      final messageFunctions = mockBridge.sentFunctions.where(
        (f) =>
            f.getConstructor().toLowerCase().contains('message') &&
            !f.getConstructor().toLowerCase().contains('parameters'),
      );
      expect(messageFunctions, isEmpty);

      await manager.logOutAndWipe();
    });

    test('leaveChat sends LeaveChat request and returns status', () async {
      await manager.initialize();
      mockBridge.onRequest = (func, extra) {
        if (func is LeaveChat) {
          return Ok(extra: extra);
        }
        return null;
      };

      mockBridge.pushUpdate(
        const UpdateAuthorizationState(
          authorizationState: AuthorizationStateReady(),
        ),
      );
      await Future.delayed(const Duration(milliseconds: 60));

      final success = await manager.leaveChat(1001);
      expect(success, isTrue);

      final leaveReq = mockBridge.sentFunctions.whereType<LeaveChat>().firstOrNull;
      expect(leaveReq, isNotNull);
      expect(leaveReq!.chatId, equals(1001));

      await manager.logOutAndWipe();
    });

    test('logOutAndWipe closes session and physically deletes database directory', () async {
      await manager.initialize();

      // Ensure some file exists inside tempDir
      final dummyDbFile = io.File('${tempDir.path}/tdlib.db');
      await dummyDbFile.writeAsString('encrypted_data');
      expect(await dummyDbFile.exists(), isTrue);

      // Trigger logOutAndWipe
      await manager.logOutAndWipe();

      // Verify directory was completely removed from disk
      expect(await tempDir.exists(), isFalse);
      expect(mockBridge.isDestroyed, isTrue);
      expect(manager.currentState, equals(TelegramAuthState.closed));
    });
  });
}
