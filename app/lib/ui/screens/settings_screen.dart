import 'package:material_ui/material_ui.dart';
import '../localization/app_locale.dart';
import '../localization/locale_controller.dart';

/// Settings screen for language switching, appearance disguise, mock scenario toggle,
/// and About section with privacy principles (SPEC Section 6.1 and 6.3).
class SettingsScreen extends StatelessWidget {
  final LocaleController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final s = controller.strings;
        final theme = Theme.of(context);

        return Scaffold(
          appBar: AppBar(
            title: Text(s.settingsTitle),
          ),
          body: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              // 1. Language Section
              _buildSectionHeader(s.languageSection, theme),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: SegmentedButton<AppLocale>(
                  segments: AppLocale.values.map((loc) {
                    return ButtonSegment<AppLocale>(
                      value: loc,
                      label: Text(loc.displayName),
                    );
                  }).toList(),
                  selected: {controller.locale},
                  onSelectionChanged: (newSelection) {
                    if (newSelection.isNotEmpty) {
                      controller.setLocale(newSelection.first);
                    }
                  },
                ),
              ),
              const SizedBox(height: 20),

              // 2. Appearance & Neutrality (SPEC 6.3)
              _buildSectionHeader(s.appearanceSection, theme),
              Card(
                elevation: 0,
                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                child: SwitchListTile(
                  title: Text(s.maskTitleLabel),
                  subtitle: Text(s.maskTitleSubtitle),
                  value: controller.isTitleMasked,
                  onChanged: (val) => controller.setTitleMasked(val),
                ),
              ),
              const SizedBox(height: 20),

              // 3. Mock Data Scenario Toggle (for reviewer and testing)
              _buildSectionHeader(s.mockDataSection, theme),
              Card(
                elevation: 0,
                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SegmentedButton<bool>(
                        segments: [
                          ButtonSegment<bool>(
                            value: true,
                            label: Text(s.exactTab),
                            icon: const Icon(Icons.warning_amber_rounded),
                          ),
                          ButtonSegment<bool>(
                            value: false,
                            label: Text(s.noMatchesTitle),
                            icon: const Icon(Icons.check_circle_outline),
                          ),
                        ],
                        selected: {controller.mockMatchesEnabled},
                        onSelectionChanged: (selection) {
                          if (selection.isNotEmpty) {
                            controller.setMockMatchesEnabled(selection.first);
                          }
                        },
                      ),
                      const SizedBox(height: 8),
                      Text(
                        controller.mockMatchesEnabled
                            ? s.mockScenarioHasMatches
                            : s.mockScenarioClean,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 4. About App (SPEC 6.1)
              _buildSectionHeader(s.aboutSection, theme),
              Card(
                elevation: 0,
                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildInfoRow(s.versionLabel, '1.0.0+1', theme),
                      const SizedBox(height: 12),
                      _buildInfoRow(
                        s.sha256Label,
                        'ab2912035e...bf601093ad255',
                        theme,
                      ),
                      const SizedBox(height: 12),
                      _buildInfoRow(
                        s.sourceCodeLabel,
                        'https://github.com/check-app/check',
                        theme,
                      ),
                      const Divider(height: 24),
                      Text(
                        s.privacyPrinciplesTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s.privacyPrinciplesBody,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSectionHeader(String title, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
        const SizedBox(height: 2),
        SelectableText(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontFamily: value.contains('...') ? 'monospace' : null,
          ),
        ),
      ],
    );
  }
}
