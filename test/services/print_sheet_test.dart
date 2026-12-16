import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:imprimur/models/frame.dart';
import 'package:imprimur/models/print_layout.dart';
import 'package:imprimur/services/print_sheet.dart';

/// A small striped photo, as a JPEG or a PNG.
Uint8List photo(int width, int height, {bool png = false}) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      image.setPixelRgb(x, y, x * 255 ~/ width, 128, y * 255 ~/ height);
    }
  }
  return png ? img.encodePng(image) : img.encodeJpg(image, quality: 90);
}

PrintPhoto piece(int id, Uint8List bytes, {double inchesWide = 4, double inchesHigh = 6, bool grey = false}) =>
    PrintPhoto(
      id: id,
      bytes: bytes,
      sizeMm: Size(inchesWide * 25.4, inchesHigh * 25.4),
      crop: PhotoCrop.centred,
      blackAndWhite: grey,
      label: 'Frame $id — 4 × 6 in',
    );

/// The PDF's text, for looking for markers in it (its image streams are
/// binary, but its structure is plain ASCII).
String text(Uint8List pdf) => String.fromCharCodes(pdf);

/// Whether [needle] occurs in [haystack] byte for byte, and how often.
int occurrences(Uint8List haystack, Uint8List needle) {
  var count = 0;
  outer:
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) continue outer;
    }
    count++;
  }
  return count;
}

void main() {
  test('builds a PDF with a Letter page per sheet', () async {
    final pdf = await buildPrintPdf(PrintRequest(
      title: 'Gallery wall',
      paper: PaperSize.letter,
      photos: [for (var id = 1; id <= 3; id++) piece(id, photo(60, 90))],
    ));
    final source = text(pdf);
    expect(source, startsWith('%PDF'));
    // Two 4×6 prints fit on a Letter page (on their side, one above the
    // other), so three take two pages.
    final boxes = RegExp(r'/MediaBox ?\[0 0 (\d+(?:\.\d+)?) (\d+(?:\.\d+)?)\]').allMatches(source).toList();
    expect(boxes, hasLength(2));
    for (final box in boxes) {
      expect(double.parse(box[1]!), closeTo(612, 0.01)); // 8.5 in.
      expect(double.parse(box[2]!), closeTo(792, 0.01)); // 11 in.
    }
    expect(source, contains('Gallery wall'));
  });

  test('embeds a JPEG byte for byte, once however many frames show it', () async {
    final jpeg = photo(80, 60);
    final pdf = await buildPrintPdf(PrintRequest(
      title: 'Twice',
      paper: PaperSize.letter,
      photos: [piece(1, jpeg), piece(2, jpeg)],
    ));
    expect(occurrences(pdf, jpeg), 1);
  });

  test('draws black and white with the colour blend, and only when asked', () async {
    Future<String> build({required bool grey}) async => text(await buildPrintPdf(PrintRequest(
          title: 'Grey',
          paper: PaperSize.a4,
          photos: [piece(1, photo(40, 40, png: true), grey: grey)],
        )));
    expect(await build(grey: true), contains('/BM/Color'));
    expect(await build(grey: false), isNot(contains('/BM')));
  });

  test('a page per photo, each just large enough', () async {
    final pdf = await buildPrintPdf(PrintRequest(
      title: 'Each',
      paper: PaperSize.perPhoto,
      photos: [piece(1, photo(20, 30)), piece(2, photo(30, 20), inchesWide: 8, inchesHigh: 10)],
    ));
    final layout = layOut([
      PrintPiece(1, const Size(4 * 25.4, 6 * 25.4)),
      PrintPiece(2, const Size(8 * 25.4, 10 * 25.4)),
    ], PaperSize.perPhoto);
    final boxes = RegExp(r'/MediaBox ?\[0 0 (\S+) (\S+)\]').allMatches(text(pdf)).toList();
    expect(boxes, hasLength(2));
    for (var i = 0; i < 2; i++) {
      expect(double.parse(boxes[i][1]!), closeTo(layout.pages[i].width * 72 / 25.4, 0.01));
      expect(double.parse(boxes[i][2]!), closeTo(layout.pages[i].height * 72 / 25.4, 0.01));
    }
  });

  test('builds an empty PDF from nothing', () async {
    final pdf = await buildPrintPdf(const PrintRequest(title: 'None', paper: PaperSize.letter, photos: []));
    expect(text(pdf), startsWith('%PDF'));
  });
}
