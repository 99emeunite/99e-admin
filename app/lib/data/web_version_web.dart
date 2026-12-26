import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

@JS('openLatest')
external JSPromise<JSAny?> _openLatest();

final Future<void> Function() openLatest = _open;

// web/flutter_bootstrap.js has no openLatest in a page of the version before, met during a deploy.
Future<void> _open() async {
  if (globalContext.has('openLatest')) {
    await _openLatest().toDart;
  } else {
    web.window.location.reload();
  }
}
