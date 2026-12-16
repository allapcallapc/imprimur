import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'frame.dart';

/// The paper the photos are printed on.
enum PaperSize {
  /// US Letter, 8.5 × 11 in.
  letter(Size(215.9, 279.4)),

  /// A4, 210 × 297 mm.
  a4(Size(210, 297)),

  /// Each photo on its own page, just large enough for it: for a print
  /// shop, which prints each page at its size.
  perPhoto(null);

  const PaperSize(this.sizeMm);

  /// The sheet's size in millimetres, portrait; null for [perPhoto].
  final Size? sizeMm;
}

/// Space around the printed part of a page: home printers can't print to
/// the edge (most manage 3 to 5 mm).
const pageMarginMm = 5.0;

/// Room on each side of a photo for its cut marks, so they never touch a
/// neighbour's. Tight on purpose: with it, an 8 × 10 in print (a 7.5 ×
/// 9.5 in opening and its bleed) still fits on Letter.
const markSpaceMm = 4.0;

/// Room under a photo (beyond [markSpaceMm]) for its label.
const labelSpaceMm = 4.0;

/// Room on each side of a piece whose marks and label are on it
/// ([PrintPiece.marksOutside] false), so two such pieces never share a cut
/// line. With it, a whole 8 × 10 in frame still fits on Letter.
const insideGapMm = 1.0;

/// A label printed on a piece needs a white border at least this high
/// under its photo (see [PrintCut.marksOutside]).
const insideLabelBandMm = 6.0;

/// Where a frame's print is cut, and where its photo goes in that: the
/// part that shows ([visibleMm]: the opening, Frame.photoSizeMm) and how
/// far the photo reaches past it on each side ([bleedMm],
/// Frame.printBleed). With [wholeFrameMm] (the frame's size) the print is
/// cut to the whole frame, the photo centred where the opening is and
/// white around it, so it fills the frame behind its mat.
class PrintCut {
  const PrintCut({required this.visibleMm, required this.bleedMm, this.wholeFrameMm});

  /// [frame]'s print: cut to the whole frame when [wholeFrame] and its
  /// opening is smaller than it, else to the photo and its bleed.
  factory PrintCut.of(Frame frame, {required bool wholeFrame}) => PrintCut(
        visibleMm: frame.photoSizeMm,
        bleedMm: frame.printBleed,
        wholeFrameMm: wholeFrame && frame.hasMat ? Size(frame.widthMm, frame.heightMm) : null,
      );

  final Size visibleMm;
  final double bleedMm;
  final Size? wholeFrameMm;

  /// The size it's cut to: the whole frame, else the photo with its bleed
  /// (Frame.printSizeMm).
  Size get sizeMm => wholeFrameMm ?? Size(visibleMm.width + 2 * bleedMm, visibleMm.height + 2 * bleedMm);

  /// Where the opening is, from the cut's top-left corner.
  Offset get openingMm => wholeFrameMm == null
      ? Offset(bleedMm, bleedMm)
      : Offset((wholeFrameMm!.width - visibleMm.width) / 2, (wholeFrameMm!.height - visibleMm.height) / 2);

  /// Where the photo is printed, from the cut's top-left corner: the
  /// opening and its bleed, never past the cut.
  Rect get photoAreaMm => Rect.fromLTWH(
        openingMm.dx - bleedMm,
        openingMm.dy - bleedMm,
        visibleMm.width + 2 * bleedMm,
        visibleMm.height + 2 * bleedMm,
      ).intersect(Offset.zero & sizeMm);

  /// Whether its cut marks and label go around it. Cut to the whole frame,
  /// they go on it instead - the cut line drawn on its edge, the label in
  /// the white border under the photo, both hidden by the mat - when that
  /// border has room for the label.
  bool get marksOutside => wholeFrameMm == null || sizeMm.height - photoAreaMm.bottom < insideLabelBandMm;
}

/// One photo to place: [id] names it, [sizeMm] is the part that's cut out
/// (see Frame.printSizeMm), upright. Its cut marks and label go around it
/// when [marksOutside], else on it (in its white border, hidden by the
/// mat - see print_sheet.dart), which takes less paper.
class PrintPiece {
  const PrintPiece(this.id, this.sizeMm, {this.marksOutside = true});

  /// The piece [cut] makes.
  PrintPiece.of(this.id, PrintCut cut)
      : sizeMm = cut.sizeMm,
        marksOutside = cut.marksOutside;

  final int id;
  final Size sizeMm;
  final bool marksOutside;
}

/// Where a [PrintPiece] goes: on [page], with the photo's top-left corner
/// at [topLeftMm] (from the page's top-left corner), turned a quarter turn
/// when [rotated] (then it takes [PrintPiece.sizeMm]'s height across).
class PlacedPiece {
  const PlacedPiece({
    required this.piece,
    required this.page,
    required this.topLeftMm,
    required this.rotated,
  });

  final PrintPiece piece;
  final int page;
  final Offset topLeftMm;
  final bool rotated;

  /// The photo's size on the page, turned or not.
  Size get sizeOnPageMm => rotated ? piece.sizeMm.flipped : piece.sizeMm;
}

/// Pages and where each photo goes on them.
class PrintLayout {
  const PrintLayout({required this.pages, required this.placed, required this.oversized});

  /// Each page's size in millimetres.
  final List<Size> pages;
  final List<PlacedPiece> placed;

  /// Ids of the pieces too large for the paper, either way round: each got
  /// a page of its own, just large enough.
  final Set<int> oversized;
}

/// How far a piece's cut starts from the left and top of the space it
/// takes on the page.
double _inset(PrintPiece piece) => piece.marksOutside ? markSpaceMm : insideGapMm;

/// The space [piece] takes on the page, its marks and label included, when
/// it's [size] across (turned or not).
Size _footprint(PrintPiece piece, Size size) => piece.marksOutside
    ? Size(size.width + 2 * markSpaceMm, size.height + 2 * markSpaceMm + labelSpaceMm)
    : Size(size.width + 2 * insideGapMm, size.height + 2 * insideGapMm);

/// A page just large enough for [piece].
Size _ownPage(PrintPiece piece) {
  final footprint = _footprint(piece, piece.sizeMm);
  return Size(footprint.width + 2 * pageMarginMm, footprint.height + 2 * pageMarginMm);
}

/// Lays [pieces] out on sheets of [paper]: in rows, the largest first, each
/// turned whichever way fits best, a new page when one is full. A piece too
/// large for the paper gets a page of its own. With [PaperSize.perPhoto],
/// every piece does.
PrintLayout layOut(List<PrintPiece> pieces, PaperSize paper) {
  final pages = <Size>[];
  final placed = <PlacedPiece>[];
  final oversized = <int>{};

  void ownPage(PrintPiece piece) {
    placed.add(PlacedPiece(
      piece: piece,
      page: pages.length,
      topLeftMm: Offset(pageMarginMm + _inset(piece), pageMarginMm + _inset(piece)),
      rotated: false,
    ));
    pages.add(_ownPage(piece));
  }

  final sheet = paper.sizeMm;
  if (sheet == null) {
    pieces.forEach(ownPage);
    return PrintLayout(pages: pages, placed: placed, oversized: oversized);
  }

  final usable = Size(sheet.width - 2 * pageMarginMm, sheet.height - 2 * pageMarginMm);
  bool fits(Size footprint) => footprint.width <= usable.width + 1e-9 && footprint.height <= usable.height + 1e-9;

  // Largest first, so small ones fill the gaps left in each row.
  final sorted = [...pieces]..sort((a, b) {
      double longest(PrintPiece p) => math.max(p.sizeMm.width, p.sizeMm.height);
      return longest(b).compareTo(longest(a));
    });

  // The page being filled: its rows so far, and the current row.
  int? page;
  var rowTop = 0.0; // From the usable area's top.
  var rowHeight = 0.0;
  var rowRight = 0.0; // How far the current row is filled.

  for (final piece in sorted) {
    final ways = [
      (rotated: false, footprint: _footprint(piece, piece.sizeMm)),
      (rotated: true, footprint: _footprint(piece, piece.sizeMm.flipped)),
    ].where((w) => fits(w.footprint)).toList();
    if (ways.isEmpty) {
      oversized.add(piece.id);
      ownPage(piece);
      continue;
    }

    ({bool rotated, Size footprint})? chosen;
    if (page != null) {
      // In the current row: the way that keeps the row lowest.
      final inRow = ways.where((w) =>
          rowRight + w.footprint.width <= usable.width + 1e-9 &&
          rowTop + w.footprint.height <= usable.height + 1e-9);
      chosen = _lowest(inRow, rowHeight);
      if (chosen == null) {
        // A new row below: the lowest way that fits under the others.
        final below = rowTop + rowHeight;
        final inNewRow = ways.where((w) => below + w.footprint.height <= usable.height + 1e-9);
        chosen = _lowest(inNewRow, 0);
        if (chosen != null) {
          rowTop = below;
          rowHeight = 0;
          rowRight = 0;
        }
      }
    }
    if (chosen == null) {
      // A new page: the lowest way, so more rows fit under it.
      page = pages.length;
      pages.add(sheet);
      rowTop = 0;
      rowHeight = 0;
      rowRight = 0;
      chosen = _lowest(ways, 0)!;
    }

    placed.add(PlacedPiece(
      piece: piece,
      page: page!,
      topLeftMm: Offset(
        pageMarginMm + rowRight + _inset(piece),
        pageMarginMm + rowTop + _inset(piece),
      ),
      rotated: chosen.rotated,
    ));
    rowRight += chosen.footprint.width;
    rowHeight = math.max(rowHeight, chosen.footprint.height);
  }
  return PrintLayout(pages: pages, placed: placed, oversized: oversized);
}

/// Of [ways], the one leaving the row lowest (a row already [rowHeight]
/// high), then the narrowest; null when there are none.
({bool rotated, Size footprint})? _lowest(Iterable<({bool rotated, Size footprint})> ways, double rowHeight) {
  ({bool rotated, Size footprint})? best;
  for (final way in ways) {
    if (best == null) {
      best = way;
      continue;
    }
    final height = math.max(rowHeight, way.footprint.height);
    final bestHeight = math.max(rowHeight, best.footprint.height);
    if (height < bestHeight - 1e-9 ||
        (height < bestHeight + 1e-9 && way.footprint.width < best.footprint.width - 1e-9)) {
      best = way;
    }
  }
  return best;
}
