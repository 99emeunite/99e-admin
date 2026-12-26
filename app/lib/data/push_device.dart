import 'push_device_io.dart'
    if (dart.library.js_interop) 'push_device_web.dart'
    as device;

/// What the server reaches a device by, as the server is told it: a browser's subscription to its
/// push service (« endpoint », and « p256dh » and « auth », the keys a notification is sealed
/// with for that browser alone), or the Android app's « token » at Firebase.
typedef PushSubscription = Map<String, String>;

/// A notification the app deals with itself: one the member touched ([opened]), for the app to
/// open its page [url]; or one received with the app in front, where Android shows none.
typedef PushMessage = ({String title, String body, String url, bool opened});

/// The notifications the server sends this device, shown with the app closed.
abstract class PushDevice {
  /// False where the device shows none, such as Safari on an iPhone before the app is on the home
  /// screen.
  bool get supported;

  /// Whether the server reaches it through Firebase, which a server has to be set up for.
  bool get throughFirebase;

  /// Null while the device has not asked for the notifications.
  Future<PushSubscription?> subscription();

  /// Asks the member, then subscribes, a browser under the server's [key]; null when they refuse.
  Future<PushSubscription?> subscribe(String key);

  Future<void> unsubscribe();

  /// None in a browser, whose service worker shows the notifications and opens their page.
  Stream<PushMessage> get messages;
}

/// Null where nothing reaches the app: an Android build made without its Firebase project, iOS.
final PushDevice? devicePush = device.pushDevice;
