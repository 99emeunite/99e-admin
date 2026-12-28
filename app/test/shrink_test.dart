import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:admin_scouts/core/shrink.dart';

/// A photo [width] × [height]: red on the left half, blue on the right.
img.Image photo(int width, int height, {int channels = 3}) {
  final image = img.Image(width: width, height: height, numChannels: channels);
  for (final p in image) {
    p
      ..r = p.x < width ~/ 2 ? 200 : 0
      ..g = 0
      ..b = p.x < width ~/ 2 ? 0 : 200
      ..a = 255;
  }
  return image;
}

img.Image shrunk(Uint8List bytes) {
  final out = shrinkPhoto(bytes);
  expect(out, isNotNull);
  expect(img.findFormatForData(out!), img.ImageFormat.jpg);
  return img.decodeJpg(out)!;
}

void expectGray(img.Image image) {
  for (final p in image) {
    expect((p.r - p.g).abs(), lessThanOrEqualTo(2));
    expect((p.b - p.g).abs(), lessThanOrEqualTo(2));
  }
}

void main() {
  test('a tall photo is 1024 pixels high at most, in grayscale', () {
    final out = shrunk(img.encodeJpg(photo(1500, 4000), quality: 95));
    expect((out.width, out.height), (384, 1024));
    expectGray(out);
    // Red and blue are two different grays, not mixed up.
    final left = out.getPixel(out.width ~/ 4, 500).g;
    final right = out.getPixel(out.width * 3 ~/ 4, 500).g;
    expect((left - right).abs(), greaterThan(20));
  });

  test('a wide photo is 1024 pixels wide at most', () {
    final out = shrunk(img.encodeJpg(photo(3000, 2000), quality: 95));
    expect((out.width, out.height), (1024, 683));
  });

  test('a small photo keeps its size, in grayscale', () {
    final out = shrunk(img.encodeJpg(photo(600, 900), quality: 95));
    expect((out.width, out.height), (600, 900));
    expectGray(out);
  });

  test('the orientation of the camera is applied', () {
    final image = photo(2000, 1000)..exif.imageIfd.orientation = 6;
    final out = shrunk(img.encodeJpg(image, quality: 95));
    expect((out.width, out.height), (512, 1024));
  });

  test('a PNG becomes a JPEG; transparent is white', () {
    final image = photo(100, 100, channels: 4);
    for (final p in image) {
      p.a = 0;
    }
    final out = shrunk(img.encodePng(image));
    expect(out.getPixel(50, 50).g, greaterThan(250));
  });

  test('an image kept in colour is shrunk too; transparent is white', () {
    final red = shrinkPhoto(
      img.encodePng(photo(800, 400)),
      side: maxArticleSide,
      color: true,
    )!;
    final out = img.decodeJpg(red)!;
    expect((out.width, out.height), (512, 256));
    final left = out.getPixel(100, 100);
    expect(left.r - left.b, greaterThan(100));

    final image = photo(100, 100, channels: 4);
    for (final p in image) {
      p.a = 0;
    }
    final clear = img.decodeJpg(
      shrinkPhoto(img.encodePng(image), color: true)!,
    )!;
    expect(clear.getPixel(50, 50).g, greaterThan(250));
  });

  test('what is not an image is left to the caller', () {
    expect(shrinkPhoto(Uint8List.fromList('scan-1'.codeUnits)), isNull);
    expect(shrinkPhoto(Uint8List(0)), isNull);
  });
}
