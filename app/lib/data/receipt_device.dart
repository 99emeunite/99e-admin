import 'dart:typed_data';

import 'receipt_device_io.dart'
    if (dart.library.js_interop) 'receipt_device_web.dart'
    as device;

/// Reads the text of a receipt's photo, one row per printed line.
typedef ReadText = Future<String> Function(Uint8List photo);

/// Draws the first pages of a PDF, each as a JPEG image.
typedef PdfPages = Future<List<Uint8List>> Function(Uint8List pdf);

/// Photographs receipts, one photo each; none if the member gives up.
typedef ScanPhotos = Future<List<Uint8List>> Function();

/// How this device reads a photo, without sending it anywhere; null where it cannot.
final ReadText? deviceReadText = device.readText;

/// Null where the device cannot draw a PDF: it then neither adds nor shows one.
const PdfPages? devicePdfPages = device.pdfPages;

/// The device's own scanner of documents; null where photos are chosen among its files.
final ScanPhotos? deviceScanPhotos = device.scanPhotos;
