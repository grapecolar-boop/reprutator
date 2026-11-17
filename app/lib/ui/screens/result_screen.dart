import 'package:material_ui/material_ui.dart';
import '../../core/core.dart';
import '../../telegram/check_coordinator.dart';
import '../localization/locale_controller.dart';
import '../security/window_security.dart';
import 'welcome_screen.dart';

/// Screen displaying matching results with FLAG_SECURE protection (SPEC Section 6.1 and 6.2).
class ResultScreen extends StatefulWidget {
  final LocaleController controller;
  final MatchReport report;
  final CheckCoordinator? coordinator;

  const ResultScreen({
    super.key,
    required this.controller,
    required this.report,
    this.coordinator,
  });

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final Set<int> _leftChatIds = {};

  @override
  void initState() {
    super.initState();
    // Enable Android FLAG_SECURE to prevent screenshots and hide preview (SPEC 6.2)
    WindowSecurity.enableSecure();

    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    // Disable FLAG_SECURE when exiting the result screen
    WindowSecurity.disableSecure();
    _tabController.dispose();
    super.dispose();
  }

  void _confirmLeaveChat(UserChat chat) {
    final s = widget.controller.strings;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.leaveDialogTitle),
        content: Text(s.leaveDialogMessage(chat.title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancelBtn),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              setState(() {
                _leftChatIds.add(chat.id);
              });
              if (widget.coordinator != null) {
                await widget.coordinator!.leaveChat(chat.id);
              }
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('${s.alreadyLeftNotice}: «${chat.title}»'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: Text(s.leaveConfirmAction),
          ),
        ],
      ),
    );
  }

  void _confirmExitAndWipe() {
    final s = widget.controller.strings;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.wipeDialogTitle),
        content: Text(s.wipeDialogMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancelBtn),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              if (widget.coordinator != null) {
                await widget.coordinator!.terminateAndWipe();
              }
              if (mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(
                    builder: (_) => WelcomeScreen(controller: widget.controller),
                  ),
                  (route) => false,
                );
              }
            },
            child: Text(s.wipeConfirmAction),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.strings;
    final theme = Theme.of(context);
    final hasMatches = widget.report.hasAnyMatches;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.controller.effectiveAppTitle),
        automaticallyImplyLeading: false,
        bottom: hasMatches
            ? TabBar(
                controller: _tabController,
                tabs: [
                  Tab(
                    text: '${s.exactTab} (${widget.report.exactMatches.length})',
                  ),
                  Tab(
                    text:
                        '${s.possibleTab} (${widget.report.possibleMatches.length})',
                  ),
                ],
              )
            : null,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // FLAG_SECURE visual indicator banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: theme.colorScheme.surfaceContainerHighest,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.screen_lock_portrait_outlined,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    s.flagSecureBadge,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),

            // Content
            Expanded(
              child: hasMatches
                  ? TabBarView(
                      controller: _tabController,
                      children: [
                        _buildExactMatchesList(theme),
                        _buildPossibleMatchesList(theme),
                      ],
                    )
                  : _buildNoMatchesView(theme),
            ),

            // Bottom action: Exit & wipe data (SPEC 6.1)
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.tonalIcon(
                icon: const Icon(Icons.delete_sweep_outlined),
                label: Text(s.exitAndWipeBtn),
                onPressed: _confirmExitAndWipe,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoMatchesView(ThemeData theme) {
    final s = widget.controller.strings;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.check_circle_outline,
                size: 48,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              s.noMatchesTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              s.noMatchesDesc,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              '${s.loadingTitle}: ${widget.report.totalChatsScanned}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExactMatchesList(ThemeData theme) {
    final s = widget.controller.strings;
    final exact = widget.report.exactMatches;

    if (exact.isEmpty) {
      return Center(
        child: Text(
          s.noMatchesTitle,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        Card(
          elevation: 0,
          color: theme.colorScheme.errorContainer.withValues(alpha: 0.4),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    s.exactBannerText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        ...exact.map((match) => _buildMatchCard(match, isExact: true, theme: theme)),
      ],
    );
  }

  Widget _buildPossibleMatchesList(ThemeData theme) {
    final s = widget.controller.strings;
    final possible = widget.report.possibleMatches;

    if (possible.isEmpty) {
      return Center(
        child: Text(
          s.noMatchesTitle,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        Card(
          elevation: 0,
          color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.4),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(Icons.help_outline, color: theme.colorScheme.tertiary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    s.possibleBannerText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        ...possible.map((match) => _buildMatchCard(match, isExact: false, theme: theme)),
      ],
    );
  }

  Widget _buildMatchCard(MatchResult match, {required bool isExact, required ThemeData theme}) {
    final s = widget.controller.strings;
    final isLeft = _leftChatIds.contains(match.chat.id);

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isExact
              ? theme.colorScheme.error.withValues(alpha: 0.3)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  match.chat.type == 'channel'
                      ? Icons.campaign_outlined
                      : Icons.group_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    match.chat.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      decoration: isLeft ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
                if (isLeft)
                  Chip(
                    label: Text(s.alreadyLeftNotice),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (match.chat.username != null)
              Text(
                '@${match.chat.username}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            const SizedBox(height: 4),
            Text(
              match.reason,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            if (!isLeft)
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.exit_to_app, size: 18),
                  label: Text(s.leaveChatBtn),
                  onPressed: () => _confirmLeaveChat(match.chat),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                    side: BorderSide(color: theme.colorScheme.error),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
