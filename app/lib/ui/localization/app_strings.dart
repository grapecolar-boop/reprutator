import 'app_locale.dart';

/// Localized string provider for Russian, Belarusian, and English.
class AppStrings {
  final AppLocale locale;

  const AppStrings(this.locale);

  // App names
  String get appTitle => 'Check';
  String get maskedAppTitle => switch (locale) {
        AppLocale.ru => 'Заметки',
        AppLocale.be => 'Нататкі',
        AppLocale.en => 'Notes',
      };

  // Welcome Screen
  String get welcomeTitle => switch (locale) {
        AppLocale.ru => 'Самопроверка подписок',
        AppLocale.be => 'Самаправерка падпісак',
        AppLocale.en => 'Subscription Self-Check',
      };

  String get welcomeSubtitle => switch (locale) {
        AppLocale.ru => 'Локальная проверка каналов и групп Telegram',
        AppLocale.be => 'Лакальная праверка каналаў і груп Telegram',
        AppLocale.en => 'Local check of Telegram channels and groups',
      };

  String get whatItDoesTitle => switch (locale) {
        AppLocale.ru => 'Что делает приложение',
        AppLocale.be => 'Што робіць дадатак',
        AppLocale.en => 'What this app does',
      };

  String get whatItDoesText => switch (locale) {
        AppLocale.ru =>
          'Скачивает актуальный список экстремистских материалов и локально на вашем телефоне сверяет его с вашими подписками.',
        AppLocale.be =>
          'Сцягвае актуальны спіс экстрэмісцкіх матэрыялаў і лакальна на вашым тэлефоне звярае яго з вашымі падпіскамі.',
        AppLocale.en =>
          'Downloads the official extremist registry and checks your Telegram subscriptions locally on your phone.',
      };

  String get whatItDoesNotDoTitle => switch (locale) {
        AppLocale.ru => 'Что приложение НЕ делает',
        AppLocale.be => 'Чаго дадатак НЕ робіць',
        AppLocale.en => 'What this app does NOT do',
      };

  String get whatItDoesNotDoText => switch (locale) {
        AppLocale.ru =>
          'Данные пользователя никогда не покидают устройство. Нет удалённых серверов, нет баз данных, нет аналитики и рекламы. Сессия временная и стирается сразу после проверки.',
        AppLocale.be =>
          'Даныя карыстальніка ніколі не пакідаюць прыладу. Няма аддаленых сервераў, няма баз даных, няма аналітыкі і рэкламы. Сесія часовая і сціраецца адразу пасля праверкі.',
        AppLocale.en =>
          'User data never leaves your device. No backend servers, databases, analytics, or tracking. The Telegram session is strictly temporary and erased immediately after check.',
      };

  String get mvdDisclaimerTitle => switch (locale) {
        AppLocale.ru => 'О согласовании идеи',
        AppLocale.be => 'Аб узгадненні ідэі',
        AppLocale.en => 'Coordination Note',
      };

  String get mvdDisclaimerText => switch (locale) {
        AppLocale.ru =>
          'Проект согласован с сотрудником МВД РБ на уровне идеи. Это не означает передачи каких-либо данных пользователей и не является официальной юридической консультацией.',
        AppLocale.be =>
          'Праект узгоднены з супрацоўнікам МУС РБ на ўзроўні ідэі. Гэта не азначае перадачы якіх-небудзь даных карыстальнікаў і не з\'яўляецца афіцыйнай юрыдычнай кансультацыяй.',
        AppLocale.en =>
          'The project was coordinated with an MoI RB officer at the idea level. This does not involve transmitting any user data and is not formal legal advice.',
      };

  String get consentCheckbox => switch (locale) {
        AppLocale.ru =>
          'Я понимаю принципы работы и даю явное согласие на временную локальную проверку',
        AppLocale.be =>
          'Я разумею прынцыпы працы і даю відавочную згоду на часовую лакальную праверку',
        AppLocale.en =>
          'I understand these principles and explicitly consent to a temporary local scan',
      };

  String get startCheckBtn => switch (locale) {
        AppLocale.ru => 'Начать проверку',
        AppLocale.be => 'Пачаць праверку',
        AppLocale.en => 'Start Check',
      };

  String get settingsBtn => switch (locale) {
        AppLocale.ru => 'Настройки',
        AppLocale.be => 'Налады',
        AppLocale.en => 'Settings',
      };

  // Loading Screen
  String get loadingTitle => switch (locale) {
        AppLocale.ru => 'Проверка подписок',
        AppLocale.be => 'Праверка падпісак',
        AppLocale.en => 'Scanning Subscriptions',
      };

  String get stepDownloadList => switch (locale) {
        AppLocale.ru => 'Загрузка официального реестра...',
        AppLocale.be => 'Сцягванне афіцыйнага рэестра...',
        AppLocale.en => 'Downloading official registry...',
      };

  String get stepVerifySignature => switch (locale) {
        AppLocale.ru => 'Проверка цифровой подписи Ed25519...',
        AppLocale.be => 'Праверка лічбавага подпісу Ed25519...',
        AppLocale.en => 'Verifying Ed25519 digital signature...',
      };

  String get stepReadChats => switch (locale) {
        AppLocale.ru => 'Чтение метаданных локальных чатов...',
        AppLocale.be => 'Чытанне метаданых лакальных чатаў...',
        AppLocale.en => 'Reading local Telegram chat metadata...',
      };

  String get stepMatching => switch (locale) {
        AppLocale.ru => 'Локальное сопоставление (ID, usernames, названия)...',
        AppLocale.be => 'Лакальнае супастаўленне (ID, usernames, назвы)...',
        AppLocale.en => 'Local matching (ID, usernames, titles)...',
      };

  String get cancelBtn => switch (locale) {
        AppLocale.ru => 'Отмена',
        AppLocale.be => 'Адмена',
        AppLocale.en => 'Cancel',
      };

  // Results Screen
  String get resultsTitle => switch (locale) {
        AppLocale.ru => 'Результаты проверки',
        AppLocale.be => 'Вынікі праверкі',
        AppLocale.en => 'Check Results',
      };

  String get flagSecureBadge => switch (locale) {
        AppLocale.ru => 'Скриншоты заблокированы (FLAG_SECURE)',
        AppLocale.be => 'Скрыншоты заблакаваныя (FLAG_SECURE)',
        AppLocale.en => 'Screenshots blocked (FLAG_SECURE)',
      };

  String get exactTab => switch (locale) {
        AppLocale.ru => 'Найдено',
        AppLocale.be => 'Знойдзена',
        AppLocale.en => 'Found',
      };

  String get possibleTab => switch (locale) {
        AppLocale.ru => 'Возможные совпадения',
        AppLocale.be => 'Магчымыя супадзенні',
        AppLocale.en => 'Possible Matches',
      };

  String get exactBannerText => switch (locale) {
        AppLocale.ru =>
          'Точные совпадения по идентификаторам реестра (ID, логин, инвайт-ссылка). Рекомендуется выйти из этих ресурсов.',
        AppLocale.be =>
          'Дакладныя супадзенні па ідэнтыфікатарах рэестра (ID, лагін, інвайт-спасылка). Рэкамендуецца пакінуць гэтыя рэсурсы.',
        AppLocale.en =>
          'Exact matches found by registry identifiers (ID, username, invite link). It is recommended to leave these resources.',
      };

  String get possibleBannerText => switch (locale) {
        AppLocale.ru =>
          'Совпадение только по сходству названия. Идентификаторы не совпали. Проверьте ресурс вручную перед принятием решений.',
        AppLocale.be =>
          'Супадзенне толькі па падобнасці назвы. Ідэнтыфікатары не супалі. Праверце рэсурс уручную перад прыняццем рашэнняў.',
        AppLocale.en =>
          'Match by title similarity only. Identifiers do not match. Please verify manually before taking any actions.',
      };

  String get noMatchesTitle => switch (locale) {
        AppLocale.ru => 'Совпадений не найдено',
        AppLocale.be => 'Супадзенняў не знойдзена',
        AppLocale.en => 'No matches found',
      };

  String get noMatchesDesc => switch (locale) {
        AppLocale.ru =>
          'По результатам локальной сверки ни одного прямого или возможного совпадения с текущей версией списка не обнаружено. Результат является исключительно справочным и не даёт официальных юридических гарантий.',
        AppLocale.be =>
          'Па выніках лакальнай зверкі ніводнага прамога ці магчымага супадзення з бягучай версіяй спіса не выяўлена. Вынік з\'яўляецца выключна даведачным і не дае афіцыйных юрыдычных гарантый.',
        AppLocale.en =>
          'According to local verification, no exact or possible matches were found in the current registry version. This result is strictly informational and does not constitute official legal protection.',
      };

  String get leaveChatBtn => switch (locale) {
        AppLocale.ru => 'Покинуть ресурс',
        AppLocale.be => 'Пакінуць рэсурс',
        AppLocale.en => 'Leave Resource',
      };

  String get leaveDialogTitle => switch (locale) {
        AppLocale.ru => 'Выход из ресурса',
        AppLocale.be => 'Выхад з рэсурсу',
        AppLocale.en => 'Leave Resource',
      };

  String leaveDialogMessage(String title) => switch (locale) {
        AppLocale.ru =>
          'Вы действительно хотите выйти из «$title»? Это действие отправит команду leaveChat в Telegram.',
        AppLocale.be =>
          'Вы сапраўды жадаеце пакінуць «$title»? Гэтае дзеянне адправіць каманду leaveChat у Telegram.',
        AppLocale.en =>
          'Are you sure you want to leave «$title»? This will send a leaveChat request to Telegram.',
      };

  String get leaveConfirmAction => switch (locale) {
        AppLocale.ru => 'Выйти',
        AppLocale.be => 'Пакінуць',
        AppLocale.en => 'Leave',
      };

  String get alreadyLeftNotice => switch (locale) {
        AppLocale.ru => 'Вы покинули этот ресурс',
        AppLocale.be => 'Вы пакінулі гэты рэсурс',
        AppLocale.en => 'You left this resource',
      };

  String get exitAndWipeBtn => switch (locale) {
        AppLocale.ru => 'Выйти и стереть данные',
        AppLocale.be => 'Выйсці і сцерці даныя',
        AppLocale.en => 'Exit & Wipe Data',
      };

  String get wipeDialogTitle => switch (locale) {
        AppLocale.ru => 'Завершить сессию?',
        AppLocale.be => 'Завяршыць сесію?',
        AppLocale.en => 'End Session?',
      };

  String get wipeDialogMessage => switch (locale) {
        AppLocale.ru =>
          'Сессия Telegram будет немедленно завершена (logOut), локальные файлы TDLib удалены, а результаты проверки стёрты из оперативной памяти.',
        AppLocale.be =>
          'Сесія Telegram будзе неадкладна завершана (logOut), лакальныя файлы TDLib выдалены, а вынікі праверкі сцёртыя з аператыўнай памяці.',
        AppLocale.en =>
          'Telegram session will be terminated immediately (logOut), local TDLib storage deleted, and scan results cleared from memory.',
      };

  String get wipeConfirmAction => switch (locale) {
        AppLocale.ru => 'Стереть и выйти',
        AppLocale.be => 'Сцерці і выйсці',
        AppLocale.en => 'Wipe & Exit',
      };

  // Settings Screen
  String get settingsTitle => switch (locale) {
        AppLocale.ru => 'Настройки',
        AppLocale.be => 'Налады',
        AppLocale.en => 'Settings',
      };

  String get languageSection => switch (locale) {
        AppLocale.ru => 'Язык интерфейса',
        AppLocale.be => 'Мова інтэрфейсу',
        AppLocale.en => 'Interface Language',
      };

  String get appearanceSection => switch (locale) {
        AppLocale.ru => 'Нейтральность и маскировка',
        AppLocale.be => 'Нейтральнасць і маскіроўка',
        AppLocale.en => 'Neutrality & Disguise',
      };

  String get maskTitleLabel => switch (locale) {
        AppLocale.ru => 'Нейтральное название приложения',
        AppLocale.be => 'Нейтральная назва дадатку',
        AppLocale.en => 'Disguised neutral title',
      };

  String get maskTitleSubtitle => switch (locale) {
        AppLocale.ru => 'Отображать заголовок как «Заметки»',
        AppLocale.be => 'Адлюстроўваць загаловак як «Нататкі»',
        AppLocale.en => 'Display header as «Notes»',
      };

  String get mockDataSection => switch (locale) {
        AppLocale.ru => 'Тестовые моковые данные',
        AppLocale.be => 'Тэставыя мокавыя даныя',
        AppLocale.en => 'Mock Test Data Scenario',
      };

  String get mockScenarioHasMatches => switch (locale) {
        AppLocale.ru => 'Сценарий: Найдены совпадения (точные и возможные)',
        AppLocale.be => 'Сцэнар: Знойдзены супадзенні (дакладныя і магчымыя)',
        AppLocale.en => 'Scenario: Matches Detected (exact & possible)',
      };

  String get mockScenarioClean => switch (locale) {
        AppLocale.ru => 'Сценарий: Совпадений не найдено (чистый список)',
        AppLocale.be => 'Сцэнар: Супадзенняў не знойдзена (чысты спіс)',
        AppLocale.en => 'Scenario: No Matches (clean subscription list)',
      };

  String get aboutSection => switch (locale) {
        AppLocale.ru => 'О приложении',
        AppLocale.be => 'Аб дадатку',
        AppLocale.en => 'About Application',
      };

  String get versionLabel => switch (locale) {
        AppLocale.ru => 'Версия',
        AppLocale.be => 'Версія',
        AppLocale.en => 'Version',
      };

  String get sha256Label => switch (locale) {
        AppLocale.ru => 'Контрольная сумма релиза (SHA-256)',
        AppLocale.be => 'Кантрольная сума рэлізу (SHA-256)',
        AppLocale.en => 'Release SHA-256 Checksum',
      };

  String get sourceCodeLabel => switch (locale) {
        AppLocale.ru => 'Открытый исходный код',
        AppLocale.be => 'Адкрыты зыходны код',
        AppLocale.en => 'Open Source Repository',
      };

  String get privacyPrinciplesTitle => switch (locale) {
        AppLocale.ru => 'Принципы безопасности',
        AppLocale.be => 'Прынцыпы бяспекі',
        AppLocale.en => 'Security Principles',
      };

  String get privacyPrinciplesBody => switch (locale) {
        AppLocale.ru =>
          '• Данные не покидают устройство\n• Полное отсутствие бэкенда и аналитики\n• Единственные сетевые вызовы: Telegram и GitHub Pages\n• Минимальные права Android: только INTERNET\n• Защита от скриншотов (FLAG_SECURE)',
        AppLocale.be =>
          '• Даныя не пакідаюць прыладу\n• Поўная адсутнасць бэкэнда і аналітыкі\n• Адзіныя сеткавыя выклікі: Telegram і GitHub Pages\n• Мінімальныя правы Android: толькі INTERNET\n• Абарона ад скрыншотаў (FLAG_SECURE)',
        AppLocale.en =>
          '• User data never leaves device\n• Zero backend and zero tracking/analytics\n• Only allowed network calls: Telegram & GitHub Pages\n• Minimum Android permissions: only INTERNET\n• Screenshot protection (FLAG_SECURE)',
      };

  // Flow & Error Handling Strings
  String get qrScanTitle => switch (locale) {
        AppLocale.ru => 'Вход в Telegram',
        AppLocale.be => 'Уваход у Telegram',
        AppLocale.en => 'Telegram Sign In',
      };

  String get qrScanInstruction => switch (locale) {
        AppLocale.ru =>
          'Откройте Telegram на телефоне:\nНастройки → Устройства → Подключить устройство\nи отсканируйте этот QR-код',
        AppLocale.be =>
          'Адкрыйце Telegram на тэлефоне:\nНалады → Прылады → Падключыць прыладу\nі адскануйце гэты QR-код',
        AppLocale.en =>
          'Open Telegram on your phone:\nSettings → Devices → Link Desktop Device\nand scan this QR code',
      };

  String get qrWaiting => switch (locale) {
        AppLocale.ru => 'Ожидание генерации QR-кода...',
        AppLocale.be => 'Чаканне генерацыі QR-кода...',
        AppLocale.en => 'Waiting for QR code generation...',
      };

  String get signatureErrorTitle => switch (locale) {
        AppLocale.ru => 'Ошибка проверки подписи',
        AppLocale.be => 'Памылка праверкі подпісу',
        AppLocale.en => 'Signature Verification Error',
      };

  String get signatureErrorMessage => switch (locale) {
        AppLocale.ru =>
          'Цифровая подпись реестра не совпадает со вшитыми доверенными ключами Ed25519. Возможно, файл был повреждён или подменён. В целях безопасности проверка остановлена.',
        AppLocale.be =>
          'Лічбавы подпіс рэестра не супадае з ушытымі даверанымі ключамі Ed25519. Магчыма, файл быў пашкоджаны ці падменены. У мэтах бяспекі праверка спынена.',
        AppLocale.en =>
          'The registry digital signature does not match embedded Ed25519 trusted keys. The file may be damaged or tampered with. Verification aborted for security.',
      };

  String get networkErrorTitle => switch (locale) {
        AppLocale.ru => 'Ошибка сети',
        AppLocale.be => 'Памылка сеткі',
        AppLocale.en => 'Network Error',
      };

  String get networkErrorMessage => switch (locale) {
        AppLocale.ru =>
          'Не удалось скачать актуальный список по HTTPS, и в локальном кэше нет проверенной копии. Проверьте интернет-соединение.',
        AppLocale.be =>
          'Не атрымалася сцягнуць актуальны спіс па HTTPS, і ў лакальным кэшы няма праверанай копіі. Праверце інтэрнэт-злучэнне.',
        AppLocale.en =>
          'Failed to download the registry over HTTPS, and no verified local cache is available. Please check your internet connection.',
      };

  String get retryBtn => switch (locale) {
        AppLocale.ru => 'Повторить',
        AppLocale.be => 'Паўтарыць',
        AppLocale.en => 'Retry',
      };

  String get backBtn => switch (locale) {
        AppLocale.ru => 'Назад',
        AppLocale.be => 'Назад',
        AppLocale.en => 'Back',
      };

  String get fetchingChatsStep => switch (locale) {
        AppLocale.ru => 'Чтение метаданных подписок (без сообщений)...',
        AppLocale.be => 'Чытанне метаданых падпісак (без паведамленняў)...',
        AppLocale.en => 'Reading subscription metadata (no messages)...',
      };

  String get matchingStep => switch (locale) {
        AppLocale.ru => 'Локальное сопоставление с реестром...',
        AppLocale.be => 'Лакальнае супастаўленне з рэестрам...',
        AppLocale.en => 'Local matching against extremist registry...',
      };
}
