import 'package:material_ui/material_ui.dart';
import 'telegram/check_coordinator.dart';
import 'ui/localization/locale_controller.dart';
import 'ui/screens/welcome_screen.dart';

void main() {
  runApp(const CheckApplication());
}

class CheckApplication extends StatefulWidget {
  const CheckApplication({super.key});

  @override
  State<CheckApplication> createState() => _CheckApplicationState();
}

class _CheckApplicationState extends State<CheckApplication>
    with WidgetsBindingObserver {
  final LocaleController _controller = LocaleController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      // Emergency session termination and complete TDLib wipe on app close/kill (SPEC Section 6.1, 6.2).
      CheckCoordinator.wipeActiveSession();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return MaterialApp(
          title: _controller.effectiveAppTitle,
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.blueGrey,
              brightness: Brightness.light,
            ),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.blueGrey,
              brightness: Brightness.dark,
            ),
          ),
          themeMode: ThemeMode.system,
          home: WelcomeScreen(controller: _controller),
        );
      },
    );
  }
}
