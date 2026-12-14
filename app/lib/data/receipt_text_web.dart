import 'dart:js_interop';
import 'dart:typed_data';

/// Tesseract.js in the browser, started by web/ocr/read.js.
@JS('readReceiptText')
external JSPromise<JSString> _read(JSUint8Array photo);

Future<String> readText(Uint8List photo) async =>
    (await _read(photo.toJS).toDart).toDart;
