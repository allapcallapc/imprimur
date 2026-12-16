import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:pdf/pdf.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4;

import '../models/frame.dart';
import '../models/print_layout.dart';

/// One photo to print: its image file as uploaded ([bytes]), the size it's
/// cut to ([sizeMm], Frame.printSizeMm), how it's cropped to that shape,
/// whether in black and white, and the [label] printed under it.
class PrintPhoto {
  const PrintPhoto({
    required this.id,
    required this.bytes,
    required this.sizeMm,
    required this.crop,
    required this.blackAndWhite,
    required this.label,
  });

  final int id;
  final Uint8List bytes;
  final Size sizeMm;
  final PhotoCrop crop;
  final bool blackAndWhite;
  final String label;
}

/// What to print, and on which paper - everything [buildPrintPdf] needs,
/// so it can run in the background (compute).
class PrintRequest {
  const PrintRequest({required this.photos, required this.paper, required this.title});

  final List<PrintPhoto> photos;
  final PaperSize paper;
  final String title;
}

const _pointsPerMm = 72 / 25.4;

/// Cut marks start this far from a photo's corner, and are this long.
const _markGapMm = 1.0;
const _markLengthMm = 2.5;

const _labelFontSize = 7.0;

/// A PDF of [request]'s photos at their exact size, laid out on its paper
/// (see layOut), each cropped as chosen and grey where asked, with cut marks
/// at its corners and its label under it. Photos are embedded as they are:
/// a JPEG byte for byte (turned upright by its orientation flag), PNG and
/// WebP without loss - never shrunk, never re-compressed. Cropping clips the
/// photo, and black and white is white painted over it with PDF's colour
/// blend, so the photo itself is never changed either.
Future<Uint8List> buildPrintPdf(PrintRequest request) {
  final layout = layOut(
    [for (final photo in request.photos) PrintPiece(photo.id, photo.sizeMm)],
    request.paper,
  );
  final document = PdfDocument();
  PdfInfo(document, title: request.title, creator: 'Imprimur'); // Registers itself.
  final font = PdfFont.helvetica(document);
  final pages = [
    for (final size in layout.pages)
      PdfPage(document, pageFormat: PdfPageFormat(size.width * _pointsPerMm, size.height * _pointsPerMm)),
  ];
  final photos = {for (final photo in request.photos) photo.id: photo};
  // One copy of each image file, however many frames show it (a Uint8List
  // key is compared by identity, so this costs no hashing of the bytes).
  final images = <Uint8List, PdfImage>{};
  for (final placed in layout.placed) {
    final photo = photos[placed.piece.id]!;
    final image = images.putIfAbsent(photo.bytes, () => PdfImage.file(document, bytes: photo.bytes));
    _drawPiece(pages[placed.page].getGraphics(), image, photo, placed, layout.pages[placed.page], font);
  }
  return document.save();
}

void _drawPiece(
  PdfGraphics graphics,
  PdfImage image,
  PrintPhoto photo,
  PlacedPiece placed,
  Size pageMm,
  PdfFont font,
) {
  const pt = _pointsPerMm;
  final width = photo.sizeMm.width * pt;
  final height = photo.sizeMm.height * pt;
  final onPage = placed.sizeOnPageMm;
  // The photo's bottom-left corner on the page (PDF measures up from the
  // bottom).
  final left = placed.topLeftMm.dx * pt;
  final bottom = (pageMm.height - placed.topLeftMm.dy - onPage.height) * pt;

  graphics.saveContext();
  // From here on the photo is drawn upright with its bottom-left corner at
  // (0, 0) - turned a quarter turn onto the page when [placed] is rotated.
  graphics.setTransform(
    placed.rotated
        ? Matrix4(0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, left + onPage.width * pt, bottom, 0, 1)
        : Matrix4.translationValues(left, bottom, 0),
  );

  // The photo, cropped: drawn as the screen draws it (PhotoCrop), clipped
  // to the cut size.
  graphics.saveContext();
  graphics.drawRect(0, 0, width, height);
  graphics.clipPath();
  final drawn = photo.crop.drawnSize(
    Size(image.width.toDouble(), image.height.toDouble()),
    Size(width, height),
  );
  final overflowLeft = (photo.crop.x + 1) / 2 * (drawn.width - width);
  final overflowTop = (photo.crop.y + 1) / 2 * (drawn.height - height);
  graphics.drawImage(image, -overflowLeft, height + overflowTop - drawn.height, drawn.width, drawn.height);
  if (photo.blackAndWhite) {
    // White painted over the photo with the "color" blend keeps the photo's
    // luminosity and takes white's colour (none): grey. Filling past the cut
    // (it's clipped anyway) covers the edge pixels fully - a luminosity blend
    // of the image itself left a coloured row there in some renderers.
    graphics.setGraphicState(const PdfGraphicState(blendMode: PdfBlendMode.color));
    graphics.setFillColor(PdfColors.white);
    graphics.drawRect(-1, -1, width + 2, height + 2);
    graphics.fillPath();
  }
  graphics.restoreContext();

  // Cut marks: at each corner, a short line along each edge, outside it.
  graphics.setStrokeColor(PdfColors.black);
  graphics.setLineWidth(0.3);
  const gap = _markGapMm * pt;
  const length = _markLengthMm * pt;
  for (final (x, y) in [(0.0, 0.0), (width, 0.0), (0.0, height), (width, height)]) {
    final outX = x == 0 ? -1 : 1;
    final outY = y == 0 ? -1 : 1;
    graphics
      ..moveTo(x + outX * gap, y)
      ..lineTo(x + outX * (gap + length), y)
      ..moveTo(x, y + outY * gap)
      ..lineTo(x, y + outY * (gap + length));
  }
  graphics.strokePath();
  graphics.restoreContext();

  // The label, under the photo's marks, never wider than its space.
  final room = (onPage.width + 2 * markSpaceMm - 1) * pt;
  final label = _fitted(font, _printable(font, photo.label), room);
  graphics.setFillColor(PdfColors.black);
  graphics.drawString(
    font,
    _labelFontSize,
    label,
    left - (markSpaceMm - 0.5) * pt,
    bottom - (markSpaceMm + 2.5) * pt,
  );
}

/// Plain stand-ins for punctuation the label font may lack.
const _plainPunctuation = {
  0x2013: 0x2d, 0x2014: 0x2d, // – —
  0x2018: 0x27, 0x2019: 0x27, // ‘ ’
  0x201c: 0x22, 0x201d: 0x22, // “ ”
  0x00a0: 0x20, 0x202f: 0x20, // No-break spaces (French uses them).
};

/// [text] with every character the font can't show replaced: by a plain
/// stand-in where there is one, else by "?".
String _printable(PdfFont font, String text) => String.fromCharCodes(text.runes.map((rune) {
      if (font.isRuneSupported(rune)) return rune;
      final plain = _plainPunctuation[rune];
      return plain != null && font.isRuneSupported(plain) ? plain : 0x3f;
    }));

/// [text], cut short with "…" (or "..." where the font lacks it) to fit
/// [width] points at the label's size.
String _fitted(PdfFont font, String text, double width) {
  double measure(String s) => font.stringMetrics(s).advanceWidth * _labelFontSize;
  if (measure(text) <= width) return text;
  final ellipsis = font.isRuneSupported(0x2026) ? '…' : '...';
  var end = text.length;
  while (end > 0 && measure('${text.substring(0, end).trimRight()}$ellipsis') > width) {
    end--;
  }
  return '${text.substring(0, end).trimRight()}$ellipsis';
}
