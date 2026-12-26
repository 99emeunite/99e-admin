import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'push_device.dart';

/// The browser's subscription, kept by web/push.js.
@JS('pushSupported')
external bool _supported();

@JS('pushSubscription')
external JSPromise<JSString?> _subscription();

@JS('pushSubscribe')
external JSPromise<JSString?> _subscribe(JSString key);

@JS('pushUnsubscribe')
external JSPromise<JSAny?> _unsubscribe();

final PushDevice pushDevice = _BrowserPush();

class _BrowserPush implements PushDevice {
  static PushSubscription? _read(JSString? told) => told == null
      ? null
      : Map<String, String>.from(jsonDecode(told.toDart) as Map);

  @override
  bool get throughFirebase => false;

  @override
  Stream<PushMessage> get messages => const Stream.empty();

  // web/push.js is missing from a page of the version before, met during a deploy.
  @override
  bool get supported => globalContext.has('pushSupported') && _supported();

  @override
  Future<PushSubscription?> subscription() async =>
      _read(await _subscription().toDart);

  @override
  Future<PushSubscription?> subscribe(String key) async =>
      _read(await _subscribe(key.toJS).toDart);

  @override
  Future<void> unsubscribe() => _unsubscribe().toDart;
}
