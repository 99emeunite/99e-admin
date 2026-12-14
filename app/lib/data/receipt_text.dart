import 'dart:typed_data';

import 'receipt_text_none.dart'
    if (dart.library.js_interop) 'receipt_text_web.dart'
    as device;

/// Reads the text of a receipt's photo, one row per printed line.
typedef ReadText = Future<String> Function(Uint8List photo);

/// How this device reads a photo, without sending it anywhere; null where it cannot.
const ReadText? deviceReadText = device.readText;
