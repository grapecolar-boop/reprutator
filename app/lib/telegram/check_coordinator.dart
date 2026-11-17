import 'dart:async';
import 'package:flutter/foundation.dart';
import '../core/core.dart';
import '../ui/mock/mock_data.dart';
import 'telegram_session_manager.dart';

/// Current stage of the full verification workflow.
enum CheckStage {
  idle,
  downloadingList,
  signatureError,
  networkError,
  waitingTelegramAuth,
  loadingChats,
  matching,
  completed,
  error,
}

/// Coordinates the end-to-end check lifecycle:
/// List Download & Signature Verification -> QR Telegram Auth -> Chat Metadata Loading -> Matching -> Result -> Wipe.
///
/// Handles network and signature errors safely without leaking any private chat data.
class CheckCoordinator extends ChangeNotifier {
  static CheckCoordinator? activeCoordinator;

  /// Global cleanup method called on application lifecycle termination (SPEC Section 6.1, 6.2).
  static Future<void> wipeActiveSession() async {
    final active = activeCoordinator;
    if (active != null) {
      await active.terminateAndWipe();
    }
  }

  final ListDownloader? listDownloader;
  final TelegramSessionManager? sessionManager;
  final bool useMockData;
  final bool mockMatchesEnabled;

  CheckStage _stage = CheckStage.idle;
  String? _qrCodeLink;
  String? _errorMessage;
  MatchReport? _report;
  ListManifest? _manifest;

  StreamSubscription<String>? _qrSub;
  StreamSubscription<TelegramAuthState>? _authSub;
  Completer<void>? _completer;

  CheckCoordinator({
    this.listDownloader,
    this.sessionManager,
    this.useMockData = false,
    this.mockMatchesEnabled = true,
  });

  CheckStage get stage => _stage;
  String? get qrCodeLink => _qrCodeLink;
  String? get errorMessage => _errorMessage;
  MatchReport? get report => _report;
  ListManifest? get manifest => _manifest;

  void _finishCompletion() {
    if (_completer != null && !_completer!.isCompleted) {
      _completer!.complete();
    }
  }

  /// Starts the end-to-end check flow.
  /// Returns a Future that resolves when the flow reaches a terminal state
  /// (completed, signatureError, networkError, or wiped).
  Future<void> startCheck() {
    _finishCompletion();
    _completer = Completer<void>();
    _runCheckFlow();
    return _completer!.future;
  }

  Future<void> _runCheckFlow() async {
    activeCoordinator = this;
    _errorMessage = null;
    _qrCodeLink = null;
    _report = null;

    // --- STEP 1: Download & Verify list.json ---
    _stage = CheckStage.downloadingList;
    notifyListeners();

    try {
      if (useMockData || listDownloader == null) {
        // Fast-path mock data mode (for offline tests/demos)
        await Future.delayed(const Duration(milliseconds: 300));
        _manifest = MockData.sampleManifest;
      } else {
        _manifest = await listDownloader!.fetchList();
      }
    } on SignatureVerificationException catch (e) {
      _stage = CheckStage.signatureError;
      _errorMessage = e.message;
      _finishCompletion();
      notifyListeners();
      return;
    } on ListFetchException catch (e) {
      _stage = CheckStage.networkError;
      _errorMessage = e.message;
      _finishCompletion();
      notifyListeners();
      return;
    } catch (e) {
      _stage = CheckStage.networkError;
      _errorMessage = e.toString();
      _finishCompletion();
      notifyListeners();
      return;
    }

    // --- STEP 2: Telegram Authorization (QR Code) ---
    _stage = CheckStage.waitingTelegramAuth;
    notifyListeners();

    if (useMockData || sessionManager == null) {
      // Simulate QR auth transition
      await Future.delayed(const Duration(milliseconds: 400));
      await _proceedToChatLoading();
    } else {
      await _initRealTelegramAuth();
    }
  }

  Future<void> _initRealTelegramAuth() async {
    try {
      final manager = sessionManager!;
      await manager.initialize();

      _qrSub?.cancel();
      _qrSub = manager.qrCodeStream.listen((link) {
        _qrCodeLink = link;
        notifyListeners();
      });

      _authSub?.cancel();
      _authSub = manager.authStateStream.listen((authState) {
        if (authState == TelegramAuthState.ready) {
          _qrSub?.cancel();
          _proceedToChatLoading();
        } else if (authState == TelegramAuthState.error) {
          _stage = CheckStage.networkError;
          _errorMessage = 'Telegram authorization failed';
          _finishCompletion();
          notifyListeners();
        }
      });

      // Check if already ready
      if (manager.currentState == TelegramAuthState.ready) {
        await _proceedToChatLoading();
      }
    } catch (e) {
      _stage = CheckStage.networkError;
      _errorMessage = e.toString();
      _finishCompletion();
      notifyListeners();
    }
  }

  // --- STEP 3 & 4: Fetch Chat Metadata and Run Matching ---
  Future<void> _proceedToChatLoading() async {
    _stage = CheckStage.loadingChats;
    notifyListeners();

    List<UserChat> chats = [];
    try {
      if (useMockData || sessionManager == null) {
        await Future.delayed(const Duration(milliseconds: 400));
        chats = mockMatchesEnabled ? MockData.chatsWithMatches : MockData.cleanChats;
      } else {
        chats = await sessionManager!.loadChatsMetadata(limit: 500);
      }
    } catch (e) {
      _stage = CheckStage.networkError;
      _errorMessage = e.toString();
      _finishCompletion();
      notifyListeners();
      return;
    }

    // Step 4: Local O(N) Matching
    _stage = CheckStage.matching;
    notifyListeners();

    final activeManifest = _manifest ?? MockData.sampleManifest;
    final matcher = RegistryMatcher.fromManifest(activeManifest);
    _report = matcher.matchChats(chats);

    _stage = CheckStage.completed;
    _finishCompletion();
    notifyListeners();
  }

  /// Leaves a chat flagged as extremist (SPEC.md Section 6.1).
  Future<bool> leaveChat(int chatId) async {
    if (useMockData || sessionManager == null) {
      return true;
    }
    return sessionManager!.leaveChat(chatId);
  }

  /// Terminates the Telegram session, clears the cache, and wipes ephemeral TDLib files (SPEC 6.1, 6.2).
  Future<void> terminateAndWipe() async {
    if (activeCoordinator == this) {
      activeCoordinator = null;
    }

    _qrSub?.cancel();
    _authSub?.cancel();

    if (sessionManager != null) {
      await sessionManager!.logOutAndWipe();
    }

    _stage = CheckStage.idle;
    _qrCodeLink = null;
    _report = null;
    _errorMessage = null;
    _finishCompletion();
    notifyListeners();
  }

  @override
  void dispose() {
    if (activeCoordinator == this) {
      activeCoordinator = null;
    }
    _qrSub?.cancel();
    _authSub?.cancel();
    _finishCompletion();
    super.dispose();
  }
}
