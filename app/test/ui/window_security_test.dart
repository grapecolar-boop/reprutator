import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:check_app/ui/security/window_security.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WindowSecurity (FLAG_SECURE)', () {
    final log = <MethodCall>[];

    setUp(() {
      log.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('by.check.app/security'),
        (call) async {
          log.add(call);
          if (call.method == 'enableSecure' || call.method == 'disableSecure') {
            return true;
          }
          return null;
        },
      );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('by.check.app/security'),
        null,
      );
    });

    test('enableSecure calls native method channel', () async {
      final res = await WindowSecurity.enableSecure();
      expect(res, isTrue);
      expect(log.length, equals(1));
      expect(log.first.method, equals('enableSecure'));
    });

    test('disableSecure calls native method channel', () async {
      final res = await WindowSecurity.disableSecure();
      expect(res, isTrue);
      expect(log.length, equals(1));
      expect(log.first.method, equals('disableSecure'));
    });
  });
}
