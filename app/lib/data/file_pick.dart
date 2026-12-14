// Choosing a file on the device, behind a small interface so widget tests can use a fake.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

abstract class FilePick {
  /// The bytes of the CSV file chosen; null if cancelled.
  Future<Uint8List?> csv();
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
}
