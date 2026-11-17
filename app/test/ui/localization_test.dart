import 'package:flutter_test/flutter_test.dart';
import 'package:check_app/ui/localization/app_locale.dart';
import 'package:check_app/ui/localization/app_strings.dart';
import 'package:check_app/ui/localization/locale_controller.dart';

void main() {
  group('Localization & LocaleController', () {
    test('provides complete string sets for all supported languages', () {
      for (final locale in AppLocale.values) {
        final strings = AppStrings(locale);

        expect(strings.appTitle, isNotEmpty);
        expect(strings.maskedAppTitle, isNotEmpty);
        expect(strings.welcomeTitle, isNotEmpty);
        expect(strings.whatItDoesText, isNotEmpty);
        expect(strings.whatItDoesNotDoText, isNotEmpty);
        expect(strings.mvdDisclaimerText, isNotEmpty);
        expect(strings.resultsTitle, isNotEmpty);
        expect(strings.noMatchesTitle, isNotEmpty);
        expect(strings.noMatchesDesc, isNotEmpty);
        expect(strings.exitAndWipeBtn, isNotEmpty);
      }
    });

    test('Belarusian translations are grammatically correct and distinct from Russian', () {
      final ru = const AppStrings(AppLocale.ru);
      final be = const AppStrings(AppLocale.be);

      expect(be.welcomeTitle, equals('Самаправерка падпісак'));
      expect(ru.welcomeTitle, equals('Самопроверка подписок'));

      expect(be.exactTab, equals('Знойдзена'));
      expect(ru.exactTab, equals('Найдено'));

      expect(be.maskedAppTitle, equals('Нататкі'));
      expect(ru.maskedAppTitle, equals('Заметки'));
    });

    test('LocaleController notifies listeners when language changes', () {
      final controller = LocaleController(initialLocale: AppLocale.ru);
      var notifications = 0;
      controller.addListener(() => notifications++);

      controller.setLocale(AppLocale.be);
      expect(controller.locale, equals(AppLocale.be));
      expect(notifications, equals(1));

      // Same locale should not trigger notification
      controller.setLocale(AppLocale.be);
      expect(notifications, equals(1));
    });

    test('LocaleController toggles title disguise mode', () {
      final controller = LocaleController(initialLocale: AppLocale.ru);
      expect(controller.effectiveAppTitle, equals('Check'));

      controller.setTitleMasked(true);
      expect(controller.effectiveAppTitle, equals('Заметки'));

      controller.setLocale(AppLocale.en);
      expect(controller.effectiveAppTitle, equals('Notes'));
    });
  });
}
