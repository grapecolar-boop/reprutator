import 'package:flutter/widgets.dart';
import 'app_locale.dart';
import 'app_strings.dart';

/// Application state controller for language, disguise mode, and mock scenarios.
class LocaleController extends ChangeNotifier {
  AppLocale _locale;
  bool _isTitleMasked;
  bool _mockMatchesEnabled;

  LocaleController({
    AppLocale initialLocale = AppLocale.ru,
    bool initialMasked = false,
    bool initialMockMatches = true,
  })  : _locale = initialLocale,
        _isTitleMasked = initialMasked,
        _mockMatchesEnabled = initialMockMatches;

  AppLocale get locale => _locale;
  bool get isTitleMasked => _isTitleMasked;
  bool get mockMatchesEnabled => _mockMatchesEnabled;

  AppStrings get strings => AppStrings(_locale);

  String get effectiveAppTitle =>
      _isTitleMasked ? strings.maskedAppTitle : strings.appTitle;

  void setLocale(AppLocale newLocale) {
    if (_locale != newLocale) {
      _locale = newLocale;
      notifyListeners();
    }
  }

  void setTitleMasked(bool value) {
    if (_isTitleMasked != value) {
      _isTitleMasked = value;
      notifyListeners();
    }
  }

  void setMockMatchesEnabled(bool value) {
    if (_mockMatchesEnabled != value) {
      _mockMatchesEnabled = value;
      notifyListeners();
    }
  }
}
