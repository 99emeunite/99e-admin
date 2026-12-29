// Choosing a file on the device, or saving one there, behind a small interface so widget tests can use a fake.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

abstract class FilePick {
  /// The bytes of the CSV file chosen; null if cancelled.
  Future<Uint8List?> csv();

  /// The bytes of the PDF file chosen; null if cancelled.
  Future<Uint8List?> pdf();

  /// The PDF files chosen, by their names; none if cancelled.
  Future<List<({String name, Uint8List bytes})>> pdfs();

  /// The bytes of the Excel workbook (.xlsx) chosen; null if cancelled.
  Future<Uint8List?> xlsx();

  /// The bytes of the image chosen; null if cancelled.
  Future<Uint8List?> image();

  /// The photos of receipts chosen, and with [pdfs] the PDF files, in the order the device gives
  /// them; none if cancelled.
  Future<List<Uint8List>> receipts({required bool pdfs});

  /// Saves a PDF where the member chooses; a browser downloads it.
  Future<void> savePdf(String fileName, Uint8List pdf);
}

class PluginFilePick implements FilePick {
  @override
  Future<Uint8List?> csv() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );
    return file?.readAsBytes();
  }

  @override
  Future<Uint8List?> pdf() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    return file?.readAsBytes();
  }

  @override
  Future<List<({String name, Uint8List bytes})>> pdfs() async => [
    for (final f in await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    ))
      (name: f.name, bytes: await f.readAsBytes()),
  ];

  @override
  Future<Uint8List?> xlsx() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );
    return file?.readAsBytes();
  }

  @override
  Future<Uint8List?> image() async {
    final file = await FilePicker.pickFile(type: FileType.image);
    return file?.readAsBytes();
  }

  @override
  Future<List<Uint8List>> receipts({required bool pdfs}) async {
    // Without PDFs, a phone opens its photos.
    final files = pdfs
        ? await FilePicker.pickFiles(
            type: FileType.custom,
            allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
          )
        : await FilePicker.pickFiles(type: FileType.image);
    return [for (final f in files) await f.readAsBytes()];
  }

  @override
  Future<void> savePdf(String fileName, Uint8List pdf) => FilePicker.saveFile(
    fileName: fileName,
    bytes: pdf,
    mimeType: 'application/pdf',
  );
}
