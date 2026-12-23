import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'device_store.dart';

const _table = 'kept';

Future<T> _done<T extends JSAny?>(web.IDBRequest request) {
  final done = Completer<T>();
  request.onsuccess = ((web.Event _) => done.complete(
    request.result as T,
  )).toJS;
  request.onerror = ((web.Event _) => done.completeError(
    StateError('IndexedDB: ${request.error?.message}'),
  )).toJS;
  return done.future;
}

Future<DeviceStore> open() async {
  final request = web.window.indexedDB.open('admin-scouts', 1);
  request.onupgradeneeded = ((web.Event _) {
    (request.result as web.IDBDatabase).createObjectStore(_table);
  }).toJS;
  return _Indexed(await _done<web.IDBDatabase>(request));
}

class _Indexed implements DeviceStore {
  _Indexed(this.database);

  final web.IDBDatabase database;

  web.IDBObjectStore _open(web.IDBTransactionMode mode) =>
      database.transaction(_table.toJS, mode).objectStore(_table);

  @override
  Future<String?> read(String key) async =>
      (await _done<JSString?>(_open('readonly').get(key.toJS)))?.toDart;

  @override
  Future<void> write(String key, String value) =>
      _done<JSAny?>(_open('readwrite').put(value.toJS, key.toJS));

  @override
  Future<void> remove(String key) =>
      _done<JSAny?>(_open('readwrite').delete(key.toJS));

  @override
  Future<List<String>> keys() async => [
    for (final key in (await _done<JSArray<JSString>>(
      _open('readonly').getAllKeys(),
    )).toDart)
      key.toDart,
  ];
}
