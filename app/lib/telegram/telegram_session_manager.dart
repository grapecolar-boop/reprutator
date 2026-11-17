import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:tdlib/td_api.dart';
import '../core/models/user_chat.dart';
import 'tdlib_bridge.dart';
import 'telegram_config.dart';

/// State of the Telegram TDLib authorization lifecycle.
enum TelegramAuthState {
  initial,
  waitingParameters,
  waitingQrScan,
  ready,
  loggingOut,
  closed,
  error,
}

/// Manages ephemeral Telegram TDLib sessions with database encryption,
/// QR login flow, metadata-only chat loading, and complete directory wiping.
///
/// CRITICAL PRIVACY RULES:
/// - Zero logging of chat titles, usernames, IDs, tokens, or phone numbers.
/// - useMessageDatabase: false (strictly no message caching on disk).
/// - Ephemeral random database encryption key generated on the fly.
/// - Complete disk deletion of database directory on exit.
class TelegramSessionManager {
  final TelegramConfig config;
  final Directory databaseDirectory;
  final TelegramBridge _bridge;

  int _clientId = 0;
  bool _isRunning = false;
  bool _isClosed = false;
  int _requestCounter = 0;

  final Map<String, Completer<TdObject>> _pendingRequests = {};
  final StreamController<String> _qrCodeController =
      StreamController<String>.broadcast();
  final StreamController<TelegramAuthState> _authStateController =
      StreamController<TelegramAuthState>.broadcast();

  TelegramAuthState _currentState = TelegramAuthState.initial;

  /// Ephemeral 32-byte encryption key for TDLib SQLite database.
  late final String _encryptionKey;

  TelegramSessionManager({
    required this.config,
    required this.databaseDirectory,
    TelegramBridge? bridge,
  })  : _bridge = bridge ?? const NativeTdlibBridge(),
        _encryptionKey = _generateSecureKey();

  /// Current authorization state.
  TelegramAuthState get currentState => _currentState;

  /// Stream of current authorization state changes.
  Stream<TelegramAuthState> get authStateStream => _authStateController.stream;

  /// Stream of raw `tg://login?token=...` QR code links to render on screen.
  Stream<String> get qrCodeStream => _qrCodeController.stream;

  /// Generates a cryptographically strong 32-byte random key for database encryption.
  static String _generateSecureKey() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(32, (_) => rnd.nextInt(256));
    return base64Url.encode(bytes);
  }

  /// Initializes the TDLib client and begins processing updates.
  Future<void> initialize() async {
    if (_isRunning || _isClosed) return;

    // Ensure database directory exists
    if (!await databaseDirectory.exists()) {
      await databaseDirectory.create(recursive: true);
    }

    // Set TDLib log verbosity to 0 to disable internal TDLib logging (Zero Logging policy)
    try {
      _bridge.execute(const SetLogVerbosityLevel(newVerbosityLevel: 0));
    } catch (_) {}

    _clientId = _bridge.createClient();
    _isRunning = true;
    _currentState = TelegramAuthState.waitingParameters;
    _authStateController.add(_currentState);

    // Start background event loop
    _runReceiveLoop();
  }

  /// Sends a request and returns the parsed TdObject response matched by @extra.
  Future<TdObject> sendRequest(TdFunction function) {
    if (!_isRunning || _isClosed) {
      throw StateError('Cannot send request: session is closed');
    }

    final requestId = 'req_${++_requestCounter}_${DateTime.now().microsecondsSinceEpoch}';
    final completer = Completer<TdObject>();
    _pendingRequests[requestId] = completer;

    _bridge.send(_clientId, function, requestId);

    return completer.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () {
        _pendingRequests.remove(requestId);
        throw TimeoutException('TDLib request timed out');
      },
    );
  }

  void _runReceiveLoop() async {
    while (_isRunning && !_isClosed) {
      try {
        final obj = _bridge.receive(0.5);
        if (obj != null) {
          _handleIncomingObject(obj);
        } else {
          await Future.delayed(const Duration(milliseconds: 20));
        }
      } catch (_) {
        await Future.delayed(const Duration(milliseconds: 50));
      }
    }
  }

  void _handleIncomingObject(TdObject obj) {
    // 1. Check if this is a response to a pending request
    final extra = obj.extra;
    if (extra != null) {
      final key = extra.toString();
      final completer = _pendingRequests.remove(key);
      if (completer != null && !completer.isCompleted) {
        completer.complete(obj);
      }
    }

    // 2. Handle updates
    if (obj is UpdateAuthorizationState) {
      _handleAuthStateUpdate(obj.authorizationState);
    }
  }

  void _handleAuthStateUpdate(AuthorizationState state) {
    if (state is AuthorizationStateWaitTdlibParameters) {
      _currentState = TelegramAuthState.waitingParameters;
      _authStateController.add(_currentState);
      _sendTdlibParameters();
    } else if (state is AuthorizationStateWaitPhoneNumber) {
      // Transition to QR authentication (SPEC Section 6.1)
      _currentState = TelegramAuthState.waitingQrScan;
      _authStateController.add(_currentState);
      try {
        _bridge.send(_clientId, const RequestQrCodeAuthentication(otherUserIds: []));
      } catch (_) {}
    } else if (state is AuthorizationStateWaitOtherDeviceConfirmation) {
      // Emit the QR code URL (tg://login?token=...)
      _currentState = TelegramAuthState.waitingQrScan;
      _authStateController.add(_currentState);
      if (!_qrCodeController.isClosed) {
        _qrCodeController.add(state.link);
      }
    } else if (state is AuthorizationStateReady) {
      _currentState = TelegramAuthState.ready;
      _authStateController.add(_currentState);
    } else if (state is AuthorizationStateLoggingOut) {
      _currentState = TelegramAuthState.loggingOut;
      _authStateController.add(_currentState);
    } else if (state is AuthorizationStateClosed) {
      _currentState = TelegramAuthState.closed;
      _authStateController.add(_currentState);
    }
  }

  void _sendTdlibParameters() {
    final filesDir = '${databaseDirectory.path}/files';

    // Parameters conforming strictly to SPEC Section 6.2 and 6.4:
    // - useMessageDatabase: false (strictly no messages cached on disk!)
    // - useFileDatabase: false (no media files cached)
    // - useChatInfoDatabase: true (chat metadata only)
    // - databaseEncryptionKey: ephemeral 32-byte key
    final params = SetTdlibParameters(
      useTestDc: config.useTestDc,
      databaseDirectory: databaseDirectory.path,
      filesDirectory: filesDir,
      databaseEncryptionKey: _encryptionKey,
      useFileDatabase: false,
      useChatInfoDatabase: true,
      useMessageDatabase: false,
      useSecretChats: false,
      apiId: config.apiId,
      apiHash: config.apiHash,
      systemLanguageCode: config.systemLanguageCode,
      deviceModel: config.deviceModel,
      systemVersion: config.systemVersion,
      applicationVersion: config.applicationVersion,
      enableStorageOptimizer: true,
      ignoreFileNames: true,
    );

    _bridge.send(_clientId, params);
  }

  /// Loads chat metadata only (SPEC.md Section 6.4).
  ///
  /// STRICT PRIVACY GUARANTEES:
  /// - Only fetches chat metadata (id, title, username, invite link, type).
  /// - Never calls GetChatHistory or GetMessage.
  /// - Never logs chat titles or IDs.
  Future<List<UserChat>> loadChatsMetadata({int limit = 500}) async {
    if (_currentState != TelegramAuthState.ready) {
      throw StateError('Cannot load chats: authorization state is not ready');
    }

    final chatsResponse = await sendRequest(GetChats(limit: limit));
    if (chatsResponse is! Chats) {
      if (chatsResponse is TdError) {
        throw Exception('Failed to load chats from TDLib: code ${chatsResponse.code}');
      }
      return [];
    }

    final result = <UserChat>[];

    for (final chatId in chatsResponse.chatIds) {
      try {
        final chatObj = await sendRequest(GetChat(chatId: chatId));
        if (chatObj is! Chat) continue;

        String? username;
        String chatType = 'chat';
        final inviteHashes = <String>[];

        final type = chatObj.type;
        if (type is ChatTypeSupergroup) {
          chatType = type.isChannel ? 'channel' : 'supergroup';
          try {
            final sg = await sendRequest(
              GetSupergroup(supergroupId: type.supergroupId),
            );
            if (sg is Supergroup && sg.usernames != null) {
              final active = sg.usernames!.activeUsernames;
              if (active.isNotEmpty) {
                username = active.first;
              }
            }
          } catch (_) {}
        } else if (type is ChatTypePrivate) {
          chatType = 'private_chat';
          try {
            final user = await sendRequest(GetUser(userId: type.userId));
            if (user is User && user.usernames != null) {
              final active = user.usernames!.activeUsernames;
              if (active.isNotEmpty) {
                username = active.first;
              }
            }
          } catch (_) {}
        } else if (type is ChatTypeBasicGroup) {
          chatType = 'basic_group';
        }

        result.add(
          UserChat(
            id: chatObj.id,
            title: chatObj.title,
            username: username,
            inviteHashes: inviteHashes,
            type: chatType,
          ),
        );
      } catch (_) {
        // Continue processing remaining chats on error without logging
      }
    }

    return result;
  }

  /// Leaves a specific chat/channel (SPEC.md Section 6.1).
  Future<bool> leaveChat(int chatId) async {
    try {
      final res = await sendRequest(LeaveChat(chatId: chatId));
      return res is Ok;
    } catch (_) {
      return false;
    }
  }

  /// Terminates the Telegram session, logs out, destroys the TDLib instance,
  /// and completely deletes the TDLib directory and its encrypted database from disk (SPEC Section 6.1 and 6.2).
  Future<void> logOutAndWipe() async {
    try {
      if (_currentState == TelegramAuthState.ready ||
          _currentState == TelegramAuthState.waitingQrScan) {
        final closedFuture = _authStateController.stream
            .firstWhere((s) => s == TelegramAuthState.closed)
            .timeout(const Duration(seconds: 2), onTimeout: () => TelegramAuthState.closed);

        try {
          _bridge.send(_clientId, const LogOut());
        } catch (_) {}

        await closedFuture;
      }
    } catch (_) {
      // Ignore errors during logout
    } finally {
      _currentState = TelegramAuthState.closed;
      _isRunning = false;
      _isClosed = true;

      // Fail any remaining pending requests
      for (final completer in _pendingRequests.values) {
        if (!completer.isCompleted) {
          completer.completeError(StateError('Session closed'));
        }
      }
      _pendingRequests.clear();

      _bridge.destroyClient(_clientId);

      if (!_qrCodeController.isClosed) {
        await _qrCodeController.close();
      }
      if (!_authStateController.isClosed) {
        _authStateController.add(TelegramAuthState.closed);
        await _authStateController.close();
      }

      // Complete physical wipe of TDLib directory from disk
      try {
        if (await databaseDirectory.exists()) {
          await databaseDirectory.delete(recursive: true);
        }
      } catch (_) {}
    }
  }
}
