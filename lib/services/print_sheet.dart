import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect, Size;

import 'package:archive/archive.dart' show ZLibEncoder;
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4;

import '../models/frame.dart';
import '../models/print_layout.dart';

/// One photo to print: its image file as uploaded ([bytes]), where it's
/// cut and where the photo goes in that ([cut]), how it's cropped, whether
/// in black and white, and the [label] printed with it.
class PrintPhoto {
  const PrintPhoto({
    required this.id,
    required this.bytes,
    required this.cut,
    required this.crop,
    required this.blackAndWhite,
    required this.label,
  });

  final int id;
  final Uint8List bytes;
  final PrintCut cut;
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

/// A label on the piece sits this far above its bottom edge (its baseline)
/// and in from its left edge (see PrintCut.marksOutside).
const _insideLabelInsetMm = 2.5;

/// Where a photo of [photo]'s shape is drawn on its print, from the cut's
/// top-left corner (in [visible]'s unit): exactly as the screen draws it in
/// the [visible] opening with [crop], then reaching [bleed] further on every
/// side. Where the photo has no more to show past an edge of the opening, it's
/// enlarged (about the opening's centre) and slid - by at most [bleed] - just
/// enough to cover the whole cut, so the opening shows as close to the
/// screen as the photo allows.
Rect photoRectOnPrint(Size photo, Size visible, double bleed, PhotoCrop crop) {
  final drawn = crop.drawnSize(photo, visible);
  var rect = Rect.fromLTWH(
    -(crop.x + 1) / 2 * (drawn.width - visible.width),
    -(crop.y + 1) / 2 * (drawn.height - visible.height),
    drawn.width,
    drawn.height,
  );
  final cut = Rect.fromLTRB(-bleed, -bleed, visible.width + bleed, visible.height + bleed);
  final scale = math.max(1.0, math.max(cut.width / rect.width, cut.height / rect.height));
  if (scale > 1) {
    final centre = visible.center(Offset.zero);
    rect = Rect.fromCenter(
      center: centre + (rect.center - centre) * scale,
      width: rect.width * scale,
      height: rect.height * scale,
    );
  }
  double slide(double start, double end, double cutStart, double cutEnd) =>
      start > cutStart ? cutStart - start : (end < cutEnd ? cutEnd - end : 0);
  return rect.shift(Offset(
    slide(rect.left, rect.right, cut.left, cut.right) + bleed,
    slide(rect.top, rect.bottom, cut.top, cut.bottom) + bleed,
  ));
}

/// A PDF of [request]'s photos at their exact size, laid out on its paper
/// (see layOut), each cropped as chosen and grey where asked, with cut marks
/// at its corners and its label under it. A colour photo is embedded as it
/// is: a JPEG byte for byte (turned upright by its orientation flag), PNG
/// and WebP without loss - never shrunk, never re-compressed. A black and
/// white one is turned grey here, pixel by pixel, without loss either (so
/// it prints grey on any printer, not only those that know PDF's blend
/// modes). Cropping clips the photo.
Future<Uint8List> buildPrintPdf(PrintRequest request) {
  final layout = layOut(
    [for (final photo in request.photos) PrintPiece.of(photo.id, photo.cut)],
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
  // One copy of each image, however many frames show it (a Uint8List key
  // is compared by identity, so this costs no hashing of the bytes). Built
  // one at a time, so a grey one's decoded pixels are let go before the next.
  final colour = <Uint8List, PdfImage>{};
  final grey = <Uint8List, PdfImage>{};
  for (final placed in layout.placed) {
    final photo = photos[placed.piece.id]!;
    final image = photo.blackAndWhite
        ? grey.putIfAbsent(photo.bytes, () => _greyImage(document, photo.bytes))
        : colour.putIfAbsent(photo.bytes, () => PdfImage.file(document, bytes: photo.bytes));
    _drawPiece(pages[placed.page].getGraphics(), image, photo, placed, layout.pages[placed.page], font);
  }
  return document.save();
}

/// The photo in [bytes], upright and grey (each pixel's brightness weighted
/// as FramePhoto's greyscale weighs it, over white where it's transparent),
/// as an 8-bit DeviceGray image compressed without loss.
PdfImage _greyImage(PdfDocument document, Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Unable to decode the photo');
  final photo = img.bakeOrientation(decoded);
  final pixels = Uint8List(photo.width * photo.height);
  var i = 0;
  for (final p in photo) {
    final grey = 0.30 * p.rNormalized + 0.59 * p.gNormalized + 0.11 * p.bNormalized;
    final alpha = photo.hasAlpha ? p.aNormalized : 1;
    pixels[i++] = ((grey * alpha + 1 - alpha) * 255).round().clamp(0, 255);
  }
  final compressed = const ZLibEncoder().encodeBytes(pixels);
  // jpegStream is the package's one way to hand it a stream as it is: its
  // filter and colour space are then set to what this stream really is.
  final image = PdfImage.jpegStream(
    document,
    width: photo.width,
    height: photo.height,
    length: compressed.length,
    write: (out) => out.putBytes(compressed),
  );
  image.params['/Filter'] = const PdfName('/FlateDecode');
  image.params['/ColorSpace'] = const PdfName('/DeviceGray');
  return image;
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
  final cut = photo.cut;
  final width = cut.sizeMm.width * pt;
  final height = cut.sizeMm.height * pt;
  final onPage = placed.sizeOnPageMm;
  // The photo's bottom-left corner on the page (PDF measures up from the
  // bottom).
  final left = placed.topLeftMm.dx * pt;
  final bottom = (pageMm.height - placed.topLeftMm.dy - onPage.height) * pt;

  graphics.saveContext();
  // From here on the photo is drawn upright with its bottom-left corner at
  // (0, 0) - turned a quarter turn onto the page when [placed] is rotated.
  graphics.setTransform(_upright(placed, left, bottom, onPage));

  // The photo, cropped as on screen (photoRectOnPrint) and clipped to its
  // area (the paper stays white around it).
  final area = cut.photoAreaMm;
  graphics.saveContext();
  graphics.drawRect(area.left * pt, height - area.bottom * pt, area.width * pt, area.height * pt);
  graphics.clipPath();
  final rect = photoRectOnPrint(
    Size(image.width.toDouble(), image.height.toDouble()),
    cut.visibleMm,
    cut.bleedMm,
    photo.crop,
  ).shift(cut.openingMm - Offset(cut.bleedMm, cut.bleedMm));
  graphics.drawImage(image, rect.left * pt, height - rect.bottom * pt, rect.width * pt, rect.height * pt);
  graphics.restoreContext();

  if (!cut.marksOutside) {
    // The cut line on the piece's edge, and the label in its white border:
    // hidden behind the mat once it's framed.
    graphics.setStrokeColor(_insideMarkColor);
    graphics.setLineWidth(0.3);
    graphics.drawRect(0, 0, width, height);
    graphics.strokePath();
    const inset = _insideLabelInsetMm * pt;
    final label = _fitted(font, _printable(font, photo.label), width - 2 * inset);
    graphics.setFillColor(_insideMarkColor);
    graphics.drawString(font, _labelFontSize, label, inset, inset);
    graphics.restoreContext();
    return;
  }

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

/// Grey: the cut line and label printed on a piece are only guides.
const _insideMarkColor = PdfColor(0.55, 0.55, 0.55);

/// Puts (0, 0) at the photo's bottom-left corner, upright - turned a
/// quarter turn onto the page when [placed] is rotated. [left] and [bottom]
/// are its corner on the page, in points.
Matrix4 _upright(PlacedPiece placed, double left, double bottom, Size onPage) => placed.rotated
    ? Matrix4(0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, left + onPage.width * _pointsPerMm, bottom, 0, 1)
    : Matrix4.translationValues(left, bottom, 0);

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
