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

/// A phone's browser offers its camera among the files to choose.
const ScanPhotos? scanPhotos = null;
