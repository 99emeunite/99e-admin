import 'dart:typed_data';

import 'receipt_device_io.dart'
    if (dart.library.js_interop) 'receipt_device_web.dart'
    as device;

/// Reads the text of a receipt's photo, one row per printed line.
typedef ReadText = Future<String> Function(Uint8List photo);

/// As many pages as a device draws of a PDF (web/ocr/pdf-pages.js has its own).
const maxPdfPages = 20;

/// Draws the first pages of a PDF, each as a JPEG image.
typedef PdfPages = Future<List<Uint8List>> Function(Uint8List pdf);

/// Photographs receipts, one photo each, or the [pages] of one invoice; none if the member gives up.
/// Throws [CameraUnavailable] when the camera does not open.
typedef TakePhotos = Future<List<Uint8List>> Function({required bool pages});

enum CameraTrouble {
  /// The member, or the browser, did not let the app use it.
  denied,
  missing,

  /// Another application holds it, or the browser offers none to this page.
  failed,
}

class CameraUnavailable implements Exception {
  const CameraUnavailable(this.trouble);

  final CameraTrouble trouble;

  @override
  String toString() => 'CameraUnavailable(${trouble.name})';
}

/// How this device reads a photo, without sending it anywhere; null where it cannot.
final ReadText? deviceReadText = device.readText;

/// Null where the device cannot draw a PDF: it then neither adds nor shows one.
final PdfPages? devicePdfPages = device.pdfPages;

/// The device's own scanner of documents, or the browser's camera; null where photos are chosen
/// among its files.
final TakePhotos? deviceTakePhotos = device.takePhotos;
