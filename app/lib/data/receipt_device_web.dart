import 'dart:js_interop';
import 'dart:typed_data';

import 'receipt_device.dart';

/// Tesseract.js in the browser, started by web/ocr/read.js.
@JS('readReceiptText')
external JSPromise<JSString> _read(JSUint8Array photo);

/// pdf.js in the browser, started by web/ocr/pdf-pages.js.
@JS('receiptPdfPages')
external JSPromise<JSArray<JSUint8Array>> _pages(JSUint8Array pdf);

Future<String> readText(Uint8List photo) async =>
    (await _read(photo.toJS).toDart).toDart;

Future<List<Uint8List>> pdfPages(Uint8List pdf) async => [
  for (final page in (await _pages(pdf.toJS).toDart).toDart) page.toDart,
];

/// The browser's camera, opened by web/camera.js: what it took, or why it did not open.
extension type _Shots._(JSObject _) implements JSObject {
  external JSArray<JSUint8Array> get photos;
  external JSString? get error;
}

@JS('takeReceiptPhotos')
external JSPromise<_Shots> _shoot(bool pages);

const TakePhotos takePhotos = _takePhotos;

Future<List<Uint8List>> _takePhotos({required bool pages}) async {
  final shots = await _shoot(pages).toDart;
  if (shots.error case final error?) {
    throw CameraUnavailable(CameraTrouble.values.byName(error.toDart));
  }
  return [for (final photo in shots.photos.toDart) photo.toDart];
}
