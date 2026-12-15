// Choosing a file on the device, behind a small interface so widget tests can use a fake.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

abstract class FilePick {
  /// The bytes of the CSV file chosen; null if cancelled.
  Future<Uint8List?> csv();

  /// The photos chosen, in the order the device gives them; none if cancelled.
  Future<List<Uint8List>> photos();

  /// The PDF files chosen; none if cancelled.
  Future<List<Uint8List>> pdfs();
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
  Future<List<Uint8List>> photos() async {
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
