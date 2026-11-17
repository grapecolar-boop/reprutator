import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../telegram/check_coordinator.dart';
import '../localization/locale_controller.dart';
import 'result_screen.dart';
import 'welcome_screen.dart';

/// Loading, QR login, and progress screen executing the end-to-end check:
/// Download -> Signature Verify -> QR Auth -> Chat Metadata -> Matching -> Results (SPEC Section 6.1).
class LoadingScreen extends StatefulWidget {
  final LocaleController controller;
  final CheckCoordinator? coordinator;

  const LoadingScreen({
    super.key,
    required this.controller,
    this.coordinator,
  });

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen> {
  late final CheckCoordinator _coordinator;
  bool _isLocalCoordinator = false;

  @override
  void initState() {
    super.initState();
    if (widget.coordinator != null) {
      _coordinator = widget.coordinator!;
    } else {
      _isLocalCoordinator = true;
      _coordinator = CheckCoordinator(
        useMockData: true,
        mockMatchesEnabled: widget.controller.mockMatchesEnabled,
      );
    }

    _coordinator.addListener(_onCoordinatorStateChanged);
    _coordinator.startCheck();
  }

  @override
  void dispose() {
    _coordinator.removeListener(_onCoordinatorStateChanged);
    if (_isLocalCoordinator) {
      _coordinator.dispose();
    }
    super.dispose();
  }

  void _onCoordinatorStateChanged() {
    if (!mounted) return;

    if (_coordinator.stage == CheckStage.completed && _coordinator.report != null) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ResultScreen(
            controller: widget.controller,
            report: _coordinator.report!,
            coordinator: _coordinator,
          ),
        ),
      );
    } else {
      setState(() {});
    }
  }

  void _cancelAndReturn() async {
    await _coordinator.terminateAndWipe();
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => WelcomeScreen(controller: widget.controller),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.strings;
    final theme = Theme.of(context);

    // 1. Signature Verification Error
    if (_coordinator.stage == CheckStage.signatureError) {
      return _buildErrorScaffold(
        theme: theme,
        icon: Icons.gpp_bad_outlined,
        iconColor: theme.colorScheme.error,
        title: s.signatureErrorTitle,
        message: s.signatureErrorMessage,
        actions: [
          FilledButton.icon(
            icon: const Icon(Icons.arrow_back),
            label: Text(s.backBtn),
            onPressed: _cancelAndReturn,
          ),
        ],
      );
    }

    // 2. Network Error
    if (_coordinator.stage == CheckStage.networkError) {
      return _buildErrorScaffold(
        theme: theme,
        icon: Icons.wifi_off_outlined,
        iconColor: theme.colorScheme.error,
        title: s.networkErrorTitle,
        message: s.networkErrorMessage,
        actions: [
          OutlinedButton(
            onPressed: _cancelAndReturn,
            child: Text(s.backBtn),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            icon: const Icon(Icons.refresh),
            label: Text(s.retryBtn),
            onPressed: () => _coordinator.startCheck(),
          ),
        ],
      );
    }

    // 3. Waiting for Telegram QR Scan
    if (_coordinator.stage == CheckStage.waitingTelegramAuth) {
      return _buildQrView(theme);
    }

    // 4. Default Progress State (Downloading, Reading Chats, Matching)
    return _buildProgressView(theme);
  }

  Widget _buildProgressView(ThemeData theme) {
    final s = widget.controller.strings;

    String currentLabel;
    double progressValue;

    switch (_coordinator.stage) {
      case CheckStage.downloadingList:
        currentLabel = s.stepDownloadList;
        progressValue = 0.25;
        break;
      case CheckStage.loadingChats:
        currentLabel = s.fetchingChatsStep;
        progressValue = 0.65;
        break;
      case CheckStage.matching:
        currentLabel = s.matchingStep;
        progressValue = 0.90;
        break;
      default:
        currentLabel = s.loadingTitle;
        progressValue = 0.15;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.controller.effectiveAppTitle),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Center(
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: CircularProgressIndicator(
                    value: progressValue,
                    strokeWidth: 5,
                  ),
                ),
              ),
              const SizedBox(height: 32),
              Text(
                s.loadingTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: Text(
                  currentLabel,
                  key: ValueKey<String>(currentLabel),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progressValue,
                  minHeight: 8,
                ),
              ),
              const Spacer(),
              OutlinedButton(
                onPressed: _cancelAndReturn,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(s.cancelBtn),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQrView(ThemeData theme) {
    final s = widget.controller.strings;
    final qrLink = _coordinator.qrCodeLink;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.controller.effectiveAppTitle),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                s.qrScanTitle,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                s.qrScanInstruction,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: qrLink != null && qrLink.isNotEmpty
                    ? QrImageView(
                        data: qrLink,
                        version: QrVersions.auto,
                        size: 220.0,
                        backgroundColor: Colors.white,
                      )
                    : const SizedBox(
                        width: 220,
                        height: 220,
                        child: Center(
                          child: CircularProgressIndicator(),
                        ),
                      ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    s.qrWaiting,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _cancelAndReturn,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(s.cancelBtn),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorScaffold({
    required ThemeData theme,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String message,
    required List<Widget> actions,
  }) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.controller.effectiveAppTitle),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Spacer(),
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 40, color: iconColor),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: actions,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
