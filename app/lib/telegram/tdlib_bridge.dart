import 'package:tdlib/td_api.dart';
import 'package:tdlib/td_client.dart';

/// Abstract bridge for communicating with TDLib.
/// Allows swapping native FFI implementation with a mock bridge for testing.
abstract class TelegramBridge {
  /// Create a new TDLib client instance. Returns client ID (> 0).
  int createClient();

  /// Send asynchronous request to TDLib client.
  void send(int clientId, TdFunction function, [dynamic extra]);

  /// Receive incoming updates or responses with a timeout in seconds.
  TdObject? receive([double timeout = 1.0]);

  /// Synchronously execute a lightweight TDLib function.
  TdObject? execute(TdFunction function);

  /// Destroy or close a client instance.
  void destroyClient(int clientId);
}

/// Native TDLib bridge calling into libtdjson via package:tdlib FFI.
class NativeTdlibBridge implements TelegramBridge {
  const NativeTdlibBridge();

  @override
  int createClient() => tdCreate();

  @override
  void send(int clientId, TdFunction function, [dynamic extra]) {
    tdSend(clientId, function, extra);
  }

  @override
  TdObject? receive([double timeout = 1.0]) => tdReceive(timeout);

  @override
  TdObject? execute(TdFunction function) => tdExecute(function);

  @override
  void destroyClient(int clientId) {
    // In TDLib, sending Close() causes TDLib to transition to AuthorizationStateClosed,
    // after which the client instance can be safely destroyed.
    try {
      tdSend(clientId, const Close());
    } catch (_) {}
  }
}
