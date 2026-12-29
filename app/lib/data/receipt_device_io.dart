import 'dart:io';

import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../core/ocr_lines.dart';
import 'receipt_device.dart';

// ML Kit, as in ticket-scanner (its app/lib/data/reader.dart and scanner.dart). On Android only:
// the iOS project does not carry ML Kit's model yet (see the README).
final ReadText? readText = Platform.isAndroid ? _readText : null;
final PdfPages? pdfPages = Platform.isAndroid ? _pdfPages : null;
final TakePhotos? takePhotos = Platform.isAndroid ? _scanPhotos : null;

/// Android's own renderer of PDFs (MainActivity.kt), as many pages and as large as pdf.js draws them
/// in the browser (web/ocr/pdf-pages.js).
Future<List<Uint8List>> _pdfPages(Uint8List pdf) async =>
    (await const MethodChannel('admin-scouts/pdf').invokeListMethod<Uint8List>(
      'pages',
      {'pdf': pdf, 'maxPages': maxPdfPages, 'side': 2000},
    ))!;

/// ML Kit's text recognition (Latin script), on the phone, offline.
Future<String> _readText(Uint8List photo) async {
  // ML Kit reads a file, which it turns as the camera held it.
  final dir = await Directory.systemTemp.createTemp('receipt');
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final file = File('${dir.path}/photo.jpg');
    await file.writeAsBytes(photo);
    final result = await recognizer.processImage(
      InputImage.fromFilePath(file.path),
    );
    return receiptText([
      for (final block in result.blocks)
        for (final line in block.lines)
          OcrLine(
            line.text,
            left: line.boundingBox.left,
            top: line.boundingBox.top,
            right: line.boundingBox.right,
            bottom: line.boundingBox.bottom,
          ),
    ]);
  } finally {
    await recognizer.close();
    await dir.delete(recursive: true);
  }
}

/// Google's document scanner (ML Kit, Google Play services): it finds the edges of the receipt,
/// lets the member move the corners, turn it and pick a filter, scans several in a row and takes
/// photos already on the phone. No camera permission needed.
Future<List<Uint8List>> _scanPhotos({required bool pages}) async {
  final scanner = DocumentScanner(
    options: DocumentScannerOptions(
      documentFormats: const {DocumentFormat.jpeg},
      pageLimit: 20,
      mode: ScannerMode.full,
      isGalleryImport: true,
    ),
  );
  try {
    final result = await scanner.scanDocument();
    return [
      for (final path in result.images ?? const <String>[])
        await File(path).readAsBytes(),
    ];
  } on PlatformException catch (e) {
    if (e.message == 'Operation cancelled') return [];
    rethrow;
  } finally {
    await scanner.close();
  }
}
