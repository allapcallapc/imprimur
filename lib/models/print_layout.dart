import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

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

/// One photo to place: [id] names it, [sizeMm] is the part that's cut out
/// (see Frame.printSizeMm), upright.
class PrintPiece {
  const PrintPiece(this.id, this.sizeMm);

  final int id;
  final Size sizeMm;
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

/// The space a photo takes on the page, its marks and label included.
Size _footprint(Size photo) =>
    Size(photo.width + 2 * markSpaceMm, photo.height + 2 * markSpaceMm + labelSpaceMm);

/// A page just large enough for one photo of [photo]'s size.
Size _ownPage(Size photo) {
  final footprint = _footprint(photo);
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
      topLeftMm: const Offset(pageMarginMm + markSpaceMm, pageMarginMm + markSpaceMm),
      rotated: false,
    ));
    pages.add(_ownPage(piece.sizeMm));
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
      (rotated: false, footprint: _footprint(piece.sizeMm)),
      (rotated: true, footprint: _footprint(piece.sizeMm.flipped)),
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
        pageMarginMm + rowRight + markSpaceMm,
        pageMarginMm + rowTop + markSpaceMm,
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
