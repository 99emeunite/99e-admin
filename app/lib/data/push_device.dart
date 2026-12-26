import 'push_device_io.dart'
    if (dart.library.js_interop) 'push_device_web.dart'
    as device;

/// What a push service reaches a device by: its address there, and the keys the server seals a
/// notification with, for that device alone to read.
typedef PushSubscription = ({String endpoint, String p256dh, String auth});

/// The notifications the server sends this device, shown with the app closed.
abstract class PushDevice {
  /// False where the device shows none, such as Safari on an iPhone before the app is on the home
  /// screen.
  bool get supported;

  /// Null while the device has not asked for the notifications.
  Future<PushSubscription?> subscription();

  /// Asks the member, then subscribes under the server's [key]; null when they refuse.
  Future<PushSubscription?> subscribe(String key);

  Future<void> unsubscribe();
}

/// Null where no push service reaches the app: outside a browser, for now.
final PushDevice? devicePush = device.pushDevice;
