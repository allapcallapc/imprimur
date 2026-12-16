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
      cut: PrintCut(visibleMm: Size(inchesWide * 25.4, inchesHigh * 25.4), bleedMm: 0),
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

  test('embeds a black and white photo grey, losslessly, and the original only for colour', () async {
    final jpeg = photo(80, 60);
    Future<Uint8List> build({required bool grey}) => buildPrintPdf(PrintRequest(
          title: 'Grey',
          paper: PaperSize.a4,
          photos: [piece(1, jpeg, grey: grey)],
        ));
    final grey = await build(grey: true);
    expect(text(grey), contains('/ColorSpace/DeviceGray'));
    expect(text(grey), contains('/Filter/FlateDecode'));
    expect(text(grey), isNot(contains('/DCTDecode')));
    expect(occurrences(grey, jpeg), 0);
    // No blend modes: it prints grey on any printer.
    expect(text(grey), isNot(contains('/BM')));

    final colour = await build(grey: false);
    expect(occurrences(colour, jpeg), 1);
    expect(text(colour), isNot(contains('/DeviceGray')));
  });

  test('turns a black and white photo upright by its orientation flag', () async {
    // 80 × 60 pixels as stored, flagged "turn a quarter turn clockwise".
    final image = img.decodeJpg(photo(80, 60))!..exif.imageIfd.orientation = 6;
    final pdf = await buildPrintPdf(PrintRequest(
      title: 'Turned',
      paper: PaperSize.a4,
      photos: [piece(1, img.encodeJpg(image), grey: true)],
    ));
    expect(text(pdf), contains('/Width 60'));
    expect(text(pdf), contains('/Height 80'));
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

  test('cut to the whole frame, an 8 × 10 frame\'s print fits on Letter', () async {
    // The gallery wall's 10 × 8 in frames, a 6.5 × 4.5 in opening: their
    // marks and label go on the print, so each fits on a Letter page.
    const cut = PrintCut(visibleMm: Size(6.5 * 25.4, 4.5 * 25.4), bleedMm: 3, wholeFrameMm: Size(254, 203.2));
    expect(cut.marksOutside, isFalse);
    final pdf = await buildPrintPdf(PrintRequest(
      title: 'Whole',
      paper: PaperSize.letter,
      photos: [
        for (var id = 1; id <= 2; id++)
          PrintPhoto(
            id: id,
            bytes: photo(90, 60),
            cut: cut,
            crop: PhotoCrop.centred,
            blackAndWhite: id == 2,
            label: 'Tennis courts · 10 × 8 in',
          ),
      ],
    ));
    final boxes = RegExp(r'/MediaBox ?\[0 0 (\S+) (\S+)\]').allMatches(text(pdf)).toList();
    expect([for (final box in boxes) (box[1], box[2])], [('612', '792'), ('612', '792')]);
  });

  test('builds an empty PDF from nothing', () async {
    final pdf = await buildPrintPdf(const PrintRequest(title: 'None', paper: PaperSize.letter, photos: []));
    expect(text(pdf), startsWith('%PDF'));
  });

  group('PrintCut', () {
    // A 10 × 8 in frame with a 6.5 × 4.5 in opening.
    final frame = Frame(
      id: 1,
      name: 'Tennis courts',
      widthMm: 254,
      heightMm: 203.2,
      openingWidthMm: 6.5 * 25.4,
      openingHeightMm: 4.5 * 25.4,
    );

    test('the whole frame: its size, the photo centred where the opening is', () {
      final cut = PrintCut.of(frame, wholeFrame: true);
      expect(cut.sizeMm, const Size(254, 203.2));
      expect(cut.openingMm.dx, closeTo((254 - 165.1) / 2, 1e-9));
      expect(cut.openingMm.dy, closeTo((203.2 - 114.3) / 2, 1e-9));
      // The opening and 3 mm more on each side.
      expect(cut.photoAreaMm.left, closeTo(cut.openingMm.dx - 3, 1e-9));
      expect(cut.photoAreaMm.width, closeTo(165.1 + 6, 1e-9));
      expect(cut.marksOutside, isFalse);
    });

    test('the photo alone: its opening and bleed, marks around it', () {
      final cut = PrintCut.of(frame, wholeFrame: false);
      expect(cut.sizeMm, frame.printSizeMm);
      expect(cut.openingMm, const Offset(3, 3));
      expect(cut.photoAreaMm, Offset.zero & frame.printSizeMm);
      expect(cut.marksOutside, isTrue);
    });

    test('a frame without a mat is cut to its photo either way', () {
      final noMat = Frame(id: 2, name: 'Full', widthMm: 100, heightMm: 150, openingWidthMm: 100, openingHeightMm: 150);
      expect(PrintCut.of(noMat, wholeFrame: true).wholeFrameMm, isNull);
      final noOpening = Frame(id: 3, name: 'Plain', widthMm: 100, heightMm: 150);
      expect(PrintCut.of(noOpening, wholeFrame: true).wholeFrameMm, isNull);
    });

    test('a border too narrow for the label puts the marks around it, the photo never past the cut', () {
      // 4 mm of mat on each side: less than the 3 mm bleed + a label.
      final narrow = Frame(id: 4, name: 'Narrow', widthMm: 108, heightMm: 158, openingWidthMm: 100, openingHeightMm: 150);
      final cut = PrintCut.of(narrow, wholeFrame: true);
      expect(cut.sizeMm, const Size(108, 158));
      expect(cut.marksOutside, isTrue);
      expect(cut.photoAreaMm, const Rect.fromLTWH(1, 1, 106, 156));

      final tight = Frame(id: 5, name: 'Tight', widthMm: 104, heightMm: 154, openingWidthMm: 100, openingHeightMm: 150);
      expect(PrintCut.of(tight, wholeFrame: true).photoAreaMm, const Rect.fromLTWH(0, 0, 104, 154));
    });
  });

  group('photoRectOnPrint', () {
    void expectRect(Rect actual, Rect expected) {
      expect(actual.left, closeTo(expected.left, 1e-9));
      expect(actual.top, closeTo(expected.top, 1e-9));
      expect(actual.width, closeTo(expected.width, 1e-9));
      expect(actual.height, closeTo(expected.height, 1e-9));
    }

    test('draws the opening as the screen does, the photo reaching past it into the bleed', () {
      // Zoomed in: there's photo to spare on every side.
      final rect = photoRectOnPrint(const Size(1000, 1000), const Size(100, 100), 3, const PhotoCrop(zoom: 2, x: 0, y: 0));
      // On screen: 200 × 200 from (-50, -50) in the opening. The cut starts
      // 3 earlier on each side.
      expectRect(rect, const Rect.fromLTWH(-47, -47, 200, 200));
    });

    test('slides the photo by no more than the bleed where it has no more to show', () {
      // Kept at its top-left corner, zoomed a little: the photo starts right
      // at the opening's top-left, so it slides 3 up and left to fill the cut.
      final rect = photoRectOnPrint(const Size(200, 300), const Size(100, 150), 3, const PhotoCrop(zoom: 1.2, x: -1, y: -1));
      expectRect(rect, const Rect.fromLTWH(0, 0, 120, 180));
    });

    test('enlarges the photo just enough when it\'s exactly the opening\'s shape', () {
      final rect = photoRectOnPrint(const Size(200, 300), const Size(100, 150), 3, PhotoCrop.centred);
      // 6% larger, so its 100 wide covers the 106 of the cut (and its 150
      // high grows to 159, more than the 156 needed).
      expectRect(rect, const Rect.fromLTWH(0, -1.5, 106, 159));
    });

    test('without bleed, is exactly the screen\'s crop', () {
      final rect = photoRectOnPrint(const Size(3000, 2000), const Size(100, 100), 0, const PhotoCrop(zoom: 1, x: 1, y: 0));
      expectRect(rect, const Rect.fromLTWH(-50, 0, 150, 100));
    });

    test('always covers the whole cut', () {
      for (final photoSize in const [Size(4000, 3000), Size(3000, 4000), Size(1000, 1000)]) {
        for (final x in const [-1.0, -0.3, 0.0, 1.0]) {
          for (final zoom in const [1.0, 1.04, 3.0]) {
            final rect = photoRectOnPrint(photoSize, const Size(101.6, 152.4), 3, PhotoCrop(zoom: zoom, x: x, y: -x));
            expect(rect.left, lessThanOrEqualTo(1e-9));
            expect(rect.top, lessThanOrEqualTo(1e-9));
            expect(rect.right, greaterThanOrEqualTo(107.6 - 1e-9));
            expect(rect.bottom, greaterThanOrEqualTo(158.4 - 1e-9));
            // Never stretched.
            expect(rect.width / rect.height, closeTo(photoSize.width / photoSize.height, 1e-9));
          }
        }
      }
    });
  });
}
