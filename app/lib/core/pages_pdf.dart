import 'dart:typed_data';

import 'package:pdf/pdf.dart';

/// The PDF of [photos], JPEG images, one a page as wide as an A4 sheet: each is in it as it is.
Future<Uint8List> pdfOfPhotos(List<Uint8List> photos) {
  final pdf = PdfDocument();
  for (final photo in photos) {
    final image = PdfImage.jpeg(pdf, image: photo);
    final width = PdfPageFormat.a4.width;
    final height = width * image.height / image.width;
    PdfPage(
      pdf,
      pageFormat: PdfPageFormat(width, height),
    ).getGraphics().drawImage(image, 0, 0, width, height);
  }
  return pdf.save();
}
