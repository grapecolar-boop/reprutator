import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:check_app/core/core.dart';
import 'package:check_app/telegram/check_coordinator.dart';
import 'package:check_app/ui/localization/app_locale.dart';
import 'package:check_app/ui/localization/locale_controller.dart';
import 'package:check_app/ui/mock/mock_data.dart';
import 'package:check_app/ui/screens/loading_screen.dart';
import 'package:check_app/ui/screens/result_screen.dart';
import 'package:check_app/ui/screens/settings_screen.dart';
import 'package:check_app/ui/screens/welcome_screen.dart';

class FakeCoordinator extends CheckCoordinator {
  CheckStage _customStage = CheckStage.idle;
  String? _customQr;
  MatchReport? _customReport;

  FakeCoordinator() : super(useMockData: false);

  void setStage(CheckStage stage, {String? qrLink, MatchReport? report}) {
    _customStage = stage;
    _customQr = qrLink;
    _customReport = report;
    notifyListeners();
  }

  @override
  CheckStage get stage => _customStage;

  @override
  String? get qrCodeLink => _customQr;

  @override
  MatchReport? get report => _customReport;

  @override
  Future<void> startCheck() async {}

  @override
  Future<void> terminateAndWipe() async {
    _customStage = CheckStage.idle;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('by.check.app/security'),
      (call) async => true,
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('by.check.app/security'),
      null,
    );
  });

  Widget buildTestableWidget(Widget child) {
    return MaterialApp(
      home: child,
    );
  }

  group('WelcomeScreen', () {
    testWidgets('renders disclaimers and disables check button until consented', (tester) async {
      final controller = LocaleController(initialLocale: AppLocale.ru);

      await tester.pumpWidget(buildTestableWidget(WelcomeScreen(controller: controller)));

      expect(find.text(controller.strings.welcomeTitle), findsOneWidget);
      expect(find.text(controller.strings.whatItDoesTitle), findsOneWidget);
      expect(find.text(controller.strings.whatItDoesNotDoTitle), findsOneWidget);
      expect(find.text(controller.strings.mvdDisclaimerTitle), findsOneWidget);

      final buttonFinder = find.widgetWithText(FilledButton, controller.strings.startCheckBtn);
      expect(buttonFinder, findsOneWidget);

      // Initially disabled
      final FilledButton buttonBefore = tester.widget(buttonFinder);
      expect(buttonBefore.enabled, isFalse);

      // Scroll until checkbox is visible, then tap consent checkbox
      await tester.scrollUntilVisible(find.byType(Checkbox), 100);
      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      // Now enabled
      final FilledButton buttonAfter = tester.widget(buttonFinder);
      expect(buttonAfter.enabled, isTrue);
    });
  });

  group('SettingsScreen', () {
    testWidgets('switches languages dynamically', (tester) async {
      final controller = LocaleController(initialLocale: AppLocale.ru);

      await tester.pumpWidget(buildTestableWidget(SettingsScreen(controller: controller)));

      expect(find.text('Настройки'), findsOneWidget);

      // Tap Belarusian
      await tester.tap(find.text('Беларуская'));
      await tester.pump();

      expect(controller.locale, equals(AppLocale.be));
      expect(find.text('Налады'), findsOneWidget);

      // Tap English
      await tester.tap(find.text('English'));
      await tester.pump();

      expect(controller.locale, equals(AppLocale.en));
      expect(find.text('Settings'), findsOneWidget);
    });
  });

  group('ResultScreen', () {
    testWidgets('displays exact and possible matches and leave chat action', (tester) async {
      final controller = LocaleController(initialLocale: AppLocale.ru);
      final report = MockData.runMockScan(hasMatches: true);

      await tester.pumpWidget(
        buildTestableWidget(ResultScreen(controller: controller, report: report)),
      );

      // Verification of FLAG_SECURE banner
      expect(find.text(controller.strings.flagSecureBadge), findsOneWidget);

      // Tabs
      expect(find.textContaining(controller.strings.exactTab), findsOneWidget);
      expect(find.textContaining(controller.strings.possibleTab), findsOneWidget);

      // Leave chat button exists
      expect(find.text(controller.strings.leaveChatBtn), findsWidgets);

      // Tap leave chat on first item
      await tester.tap(find.text(controller.strings.leaveChatBtn).first);
      await tester.pumpAndSettle();

      // Confirmation dialog shown
      expect(find.text(controller.strings.leaveDialogTitle), findsOneWidget);

      // Confirm leaving
      await tester.tap(find.text(controller.strings.leaveConfirmAction));
      await tester.pumpAndSettle();

      // Badge showing "already left"
      expect(find.text(controller.strings.alreadyLeftNotice), findsWidgets);
    });

    testWidgets('displays neutral "no matches found" when report is clean', (tester) async {
      final controller = LocaleController(initialLocale: AppLocale.ru);
      final cleanReport = MockData.runMockScan(hasMatches: false);

      await tester.pumpWidget(
        buildTestableWidget(ResultScreen(controller: controller, report: cleanReport)),
      );

      expect(find.text(controller.strings.noMatchesTitle), findsOneWidget);
      expect(find.text(controller.strings.noMatchesDesc), findsOneWidget);
      expect(find.text(controller.strings.flagSecureBadge), findsOneWidget);

      // Verify "Exit and wipe data" button is present
      expect(find.text(controller.strings.exitAndWipeBtn), findsOneWidget);

      // Tap exit and wipe
      await tester.tap(find.text(controller.strings.exitAndWipeBtn));
      await tester.pumpAndSettle();

      // Wipe confirmation dialog appears
      expect(find.text(controller.strings.wipeDialogTitle), findsOneWidget);
    });
  });

  group('LoadingScreen', () {
    testWidgets('displays signature error with back button', (tester) async {
      final controller = LocaleController(initialLocale: AppLocale.ru);
      final fake = FakeCoordinator();

      await tester.pumpWidget(
        buildTestableWidget(LoadingScreen(controller: controller, coordinator: fake)),
      );

      fake.setStage(CheckStage.signatureError);
      await tester.pump();

      expect(find.text(controller.strings.signatureErrorTitle), findsOneWidget);
      expect(find.text(controller.strings.signatureErrorMessage), findsOneWidget);
      expect(find.text(controller.strings.backBtn), findsOneWidget);
    });

    testWidgets('displays network error with retry and back buttons', (tester) async {
      final controller = LocaleController(initialLocale: AppLocale.ru);
      final fake = FakeCoordinator();

      await tester.pumpWidget(
        buildTestableWidget(LoadingScreen(controller: controller, coordinator: fake)),
      );

      fake.setStage(CheckStage.networkError);
      await tester.pump();

      expect(find.text(controller.strings.networkErrorTitle), findsOneWidget);
      expect(find.text(controller.strings.networkErrorMessage), findsOneWidget);
      expect(find.text(controller.strings.retryBtn), findsOneWidget);
      expect(find.text(controller.strings.backBtn), findsOneWidget);
    });

    testWidgets('displays QR code view with instructions and QrImageView', (tester) async {
      final controller = LocaleController(initialLocale: AppLocale.ru);
      final fake = FakeCoordinator();

      await tester.pumpWidget(
        buildTestableWidget(LoadingScreen(controller: controller, coordinator: fake)),
      );

      fake.setStage(
        CheckStage.waitingTelegramAuth,
        qrLink: 'tg://login?token=test_qr_token_777',
      );
      await tester.pump();

      expect(find.text(controller.strings.qrScanTitle), findsOneWidget);
      expect(find.text(controller.strings.qrScanInstruction), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.text(controller.strings.cancelBtn), findsOneWidget);
    });

    testWidgets('transitions to ResultScreen upon completion', (tester) async {
      final controller = LocaleController(initialLocale: AppLocale.ru);
      final fake = FakeCoordinator();
      final report = MockData.runMockScan(hasMatches: true);

      await tester.pumpWidget(
        buildTestableWidget(LoadingScreen(controller: controller, coordinator: fake)),
      );

      fake.setStage(CheckStage.completed, report: report);
      await tester.pumpAndSettle();

      // Should have transitioned to ResultScreen
      expect(find.byType(ResultScreen), findsOneWidget);
      expect(find.text(controller.strings.flagSecureBadge), findsOneWidget);
    });
  });
}
