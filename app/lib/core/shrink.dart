// As ticket-scanner stores its photos (its app/lib/core/shrink.dart).
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// The longest side of a stored photo, in pixels.
const maxPhotoSide = 1024;

/// That of a page of an invoice, whose small print stays readable: an A4 sheet at 150 dpi.
const maxPageSide = 1754;

/// That of an article's image, shown small.
const maxArticleSide = 512;

/// The JPEG quality of a stored photo: the print of a receipt stays sharp.
const photoQuality = 90;

/// The photo [bytes] (JPEG, PNG, WebP…) as it is stored: in grayscale unless in [color], at
/// most [side] pixels wide and high, as a JPEG of [photoQuality]. Null if [bytes] is not an image.
Uint8List? shrinkPhoto(
  Uint8List bytes, {
  int side = maxPhotoSide,
  bool color = false,
}) {
  final image = _decode(bytes);
  return image == null ? null : _shrink(image, side, color);
}

img.Image? _decode(Uint8List bytes) {
  img.Image? image;
  try {
    image = img.decodeImage(bytes);
  } catch (_) {
    return null;
  }
  if (image == null) return null;
  final exif = image.exif.imageIfd;
  if (exif.hasOrientation && exif.orientation != 1) {
    image = img.bakeOrientation(image);
  }
  return image;
}

Uint8List _shrink(img.Image image, int maxSide, bool color) {
  final side = max(image.width, image.height);
  if (side > maxSide) {
    final k = maxSide / side;
    // Each pixel the average of those it covers: the thin strokes of the print stay readable.
    image = img.copyResize(
      image,
      width: max(1, (image.width * k).round()),
      height: max(1, (image.height * k).round()),
      interpolation: img.Interpolation.average,
    );
  }
  if (!color) image = img.grayscale(image);
  // The chroma, halved, costs little, and almost nothing with no color left.
  return img.encodeJpg(
    image,
    quality: photoQuality,
    chroma: img.JpegChroma.yuv420,
  );
}
