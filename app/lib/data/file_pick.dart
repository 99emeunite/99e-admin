// Choosing a file on the device, behind a small interface so widget tests can use a fake.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import 'receipt_device.dart';

abstract class FilePick {
  /// The bytes of the CSV file chosen; null if cancelled.
  Future<Uint8List?> csv();

  /// The photos scanned or chosen, in the order the device gives them; none if cancelled.
  Future<List<Uint8List>> photos();

  /// The PDF files chosen; none if cancelled.
  Future<List<Uint8List>> pdfs();
}

class PluginFilePick implements FilePick {
  PluginFilePick({this.scanPhotos});

  /// The device's scanner of documents, which then takes the photos; null where it has none.
  final ScanPhotos? scanPhotos;

  @override
  Future<Uint8List?> csv() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );
    return file?.readAsBytes();
  }

  @override
  Future<List<Uint8List>> photos() async {
    final scan = scanPhotos;
    if (scan != null) return scan();
    final files = await FilePicker.pickFiles(type: FileType.image);
    return [for (final f in files) await f.readAsBytes()];
  }

  @override
  Future<List<Uint8List>> pdfs() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    return [for (final f in files) await f.readAsBytes()];
  }
}
