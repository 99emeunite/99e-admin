import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'device_store.dart';

Future<DeviceStore> open() async {
  final support = await getApplicationSupportDirectory();
  final folder = Directory('${support.path}/kept');
  await folder.create(recursive: true);
  return _Files(folder);
}

class _Files implements DeviceStore {
  _Files(this.folder);

  final Directory folder;

  static const _partial = '.part';

  /// A key holds a server's path, with its slashes: base64 makes a file's name of it.
  File _file(String key) =>
      File('${folder.path}/${base64Url.encode(utf8.encode(key))}');

  @override
  Future<String?> read(String key) async {
    final file = _file(key);
    return await file.exists() ? file.readAsString() : null;
  }

  /// Renamed once written whole: an app stopped while it writes leaves the text of before.
  @override
  Future<void> write(String key, String value) async {
    final file = _file(key);
    final partial = File('${file.path}$_partial');
    await partial.writeAsString(value, flush: true);
    await partial.rename(file.path);
  }

  @override
  Future<void> remove(String key) async {
    final file = _file(key);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<List<String>> keys() async => [
    await for (final entry in folder.list())
      if (!entry.path.endsWith(_partial))
        utf8.decode(base64Url.decode(entry.uri.pathSegments.last)),
  ];
}
