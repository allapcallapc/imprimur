import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/models/print_layout.dart';

/// A photo's print size (an opening of [width] × [height] in, plus 3 mm of
/// bleed on each side).
Size print(double width, double height) => Size(width * 25.4 + 6, height * 25.4 + 6);

/// The 14-frame gallery wall: two 11 × 14 (8 × 10 mats), six 8 × 10 (5 × 7
/// mats), six 5 × 7 (4 × 6 mats).
List<PrintPiece> galleryWall() => [
      for (var i = 0; i < 2; i++) PrintPiece(i, print(7.5, 9.5)),
      for (var i = 2; i < 8; i++) PrintPiece(i, print(6.5, 4.5)),
      for (var i = 8; i < 14; i++) PrintPiece(i, print(3.5, 5.5)),
    ];

void main() {
  /// Every photo, with the room for its marks and label, inside its page's
  /// printable part, and no two overlapping.
  void expectTidy(PrintLayout layout) {
    Rect footprint(PlacedPiece p) => Rect.fromLTWH(
          p.topLeftMm.dx - markSpaceMm,
          p.topLeftMm.dy - markSpaceMm,
          p.sizeOnPageMm.width + 2 * markSpaceMm,
          p.sizeOnPageMm.height + 2 * markSpaceMm + labelSpaceMm,
        );
    for (final p in layout.placed) {
      final page = layout.pages[p.page];
      final printable = Rect.fromLTWH(
        pageMarginMm,
        pageMarginMm,
        page.width - 2 * pageMarginMm,
        page.height - 2 * pageMarginMm,
      ).inflate(1e-6);
      expect(printable.contains(footprint(p).topLeft) && printable.contains(footprint(p).bottomRight), isTrue,
          reason: 'piece ${p.piece.id} on page ${p.page}');
      for (final q in layout.placed) {
        if (identical(p, q) || p.page != q.page) continue;
        expect(footprint(p).deflate(1e-6).overlaps(footprint(q).deflate(1e-6)), isFalse,
            reason: 'pieces ${p.piece.id} and ${q.piece.id}');
      }
    }
  }

  test('an 8 × 10 print with its bleed fits on Letter', () {
    final layout = layOut([PrintPiece(1, print(7.5, 9.5))], PaperSize.letter);
    expect(layout.pages, [PaperSize.letter.sizeMm]);
    expect(layout.oversized, isEmpty);
    expect(layout.placed.single.rotated, isFalse);
    expect(layout.placed.single.topLeftMm, const Offset(pageMarginMm + markSpaceMm, pageMarginMm + markSpaceMm));
    expectTidy(layout);
  });

  test('lays out a whole gallery wall on Letter, every photo once, tidily', () {
    final layout = layOut(galleryWall(), PaperSize.letter);
    expect(layout.placed.map((p) => p.piece.id).toSet(), {for (var i = 0; i < 14; i++) i});
    expect(layout.oversized, isEmpty);
    expect(layout.pages.every((p) => p == PaperSize.letter.sizeMm), isTrue);
    // Two small 5 × 7 prints fit side by side; larger ones are turned when
    // that fits more on a page.
    expect(layout.pages.length, lessThanOrEqualTo(8));
    expectTidy(layout);
  });

  test('turns a photo when only that way fits', () {
    // 250 mm wide: only fits across Letter's height.
    final layout = layOut([const PrintPiece(1, Size(250, 100))], PaperSize.letter);
    expect(layout.placed.single.rotated, isTrue);
    expect(layout.placed.single.sizeOnPageMm, const Size(100, 250));
    expectTidy(layout);
  });

  test('a photo too large for the paper gets a page of its own, just large enough', () {
    final layout = layOut(
      [const PrintPiece(1, Size(100, 100)), PrintPiece(2, print(16, 20))],
      PaperSize.a4,
    );
    expect(layout.oversized, {2});
    final big = layout.placed.firstWhere((p) => p.piece.id == 2);
    final page = layout.pages[big.page];
    expect(page.width, closeTo(print(16, 20).width + 2 * (markSpaceMm + pageMarginMm), 1e-9));
    expect(page.height, closeTo(print(16, 20).height + 2 * (markSpaceMm + pageMarginMm) + labelSpaceMm, 1e-9));
    final small = layout.placed.firstWhere((p) => p.piece.id == 1);
    expect(layout.pages[small.page], PaperSize.a4.sizeMm);
    expectTidy(layout);
  });

  test('one page per photo, each just large enough', () {
    final layout = layOut(galleryWall(), PaperSize.perPhoto);
    expect(layout.pages, hasLength(14));
    expect(layout.oversized, isEmpty);
    for (final p in layout.placed) {
      expect(p.rotated, isFalse);
      expect(layout.pages[p.page].width, closeTo(p.piece.sizeMm.width + 2 * (markSpaceMm + pageMarginMm), 1e-9));
    }
    expectTidy(layout);
  });

  test('nothing to print, no pages', () {
    expect(layOut(const [], PaperSize.letter).pages, isEmpty);
  });

  test('pieces with their marks on them need only a small gap: a whole 8 × 10 fits Letter', () {
    final layout = layOut([const PrintPiece(1, Size(203.2, 254), marksOutside: false)], PaperSize.letter);
    expect(layout.oversized, isEmpty);
    expect(layout.placed.single.topLeftMm, const Offset(pageMarginMm + insideGapMm, pageMarginMm + insideGapMm));
    // With its marks around it, it doesn't.
    expect(layOut([const PrintPiece(1, Size(203.2, 254))], PaperSize.letter).oversized, {1});
  });

  test('pieces with their marks on them never touch', () {
    final layout = layOut([
      for (var i = 0; i < 6; i++) PrintPiece(i, const Size(127, 88.9), marksOutside: false),
    ], PaperSize.letter);
    final rects = [for (final p in layout.placed) (p.page, p.topLeftMm & p.sizeOnPageMm)];
    for (final (pageA, a) in rects) {
      for (final (pageB, b) in rects) {
        if (identical(a, b) || pageA != pageB) continue;
        expect(a.inflate(insideGapMm - 1e-9).overlaps(b.inflate(insideGapMm - 1e-9)), isFalse);
      }
    }
  });
}
