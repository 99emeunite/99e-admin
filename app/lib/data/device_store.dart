import 'device_store_io.dart'
    if (dart.library.js_interop) 'device_store_web.dart'
    as device;

/// What the app keeps on the device beside the session, a text by key: the server's answers, shown
/// again without a connection, and what waits to be sent.
abstract interface class DeviceStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
  Future<List<String>> keys();
}

/// Kept until the app closes: where the device gives no place to keep anything (a browser's
/// private window), and for tests.
class MemoryStore implements DeviceStore {
  final _kept = <String, String>{};

  @override
  Future<String?> read(String key) async => _kept[key];

  @override
  Future<void> write(String key, String value) async => _kept[key] = value;

  @override
  Future<void> remove(String key) async => _kept.remove(key);

  @override
  Future<List<String>> keys() async => [..._kept.keys];
}

/// The app's own folder on a phone, IndexedDB in a browser.
Future<DeviceStore> openDeviceStore() async {
  try {
    return await device.open();
  } catch (_) {
    return MemoryStore();
  }
}
