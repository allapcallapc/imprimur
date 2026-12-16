import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/frame.dart';
import '../models/print_layout.dart';
import '../services/frame_service.dart';
import '../services/pdf_sharer.dart';
import '../services/print_sheet.dart';
import '../widgets/frame_photo.dart';
import 'crop_screen.dart';

/// A frame to offer for printing, and whether its photo prints in black
/// and white (Frame.showsBlackAndWhite, which needs its set).
class PrintableFrame {
  const PrintableFrame(this.frame, {required this.blackAndWhite});

  final Frame frame;
  final bool blackAndWhite;
}

/// Opens the print screen for [frames] (those with a photo are offered,
/// all ticked). [title] names the PDF.
Future<void> showPrintScreen(
  BuildContext context,
  FrameService service, {
  required String title,
  required List<PrintableFrame> frames,
}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PrintScreen(service: service, title: title, frames: frames),
    ));

/// Makes a PDF of photos at their exact size, to print at home or at a
/// print shop and cut out: choose which ones and the paper, see whether
/// each is sharp enough, then share the PDF (print_sheet.dart builds it).
class PrintScreen extends StatefulWidget {
  const PrintScreen({
    super.key,
    required this.service,
    required this.title,
    required this.frames,
    this.sharer = const PdfSharer(),
  });

  final FrameService service;
  final String title;
  final List<PrintableFrame> frames;

  /// Hands over the finished PDF - a fake one in tests.
  final PdfSharer sharer;

  @override
  State<PrintScreen> createState() => _PrintScreenState();
}

class _PrintScreenState extends State<PrintScreen> {
  late final List<PrintableFrame> _frames = [
    for (final f in widget.frames)
      if (f.frame.hasPhoto) f,
  ];
  late final Set<int> _selected = {for (final f in _frames) f.frame.id};
  var _paper = PaperSize.letter;

  /// Whether a frame with a mat gets a print of its whole size (PrintCut).
  var _wholeFrame = true;
  var _building = false;

  /// Each photo's size in pixels, read once (for its pixels per inch).
  final _pixels = <int, Future<Size>>{};

  Future<Size> _pixelsOf(Frame frame) => _pixels.putIfAbsent(
        frame.id,
        () => widget.service.photo(frame).then((photo) => photoPixelSize(photo.bytes)),
      );

  List<PrintableFrame> get _chosen => [
        for (final f in _frames)
          if (_selected.contains(f.frame.id)) f,
      ];

  PrintLayout get _layout => layOut(
        [for (final f in _chosen) PrintPiece.of(f.frame.id, _cutOf(f.frame))],
        _paper,
      );

  PrintCut _cutOf(Frame frame) => PrintCut.of(frame, wholeFrame: _wholeFrame);

  String _paperName(PaperSize paper) {
    final l10n = context.l10n;
    return switch (paper) {
      PaperSize.letter => l10n.paperLetter,
      PaperSize.a4 => l10n.paperA4,
      PaperSize.perPhoto => l10n.paperPerPhoto,
    };
  }

  Future<void> _create() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final chosen = _chosen;
    setState(() => _building = true);
    try {
      final List<PhotoData> photos;
      try {
        photos = await Future.wait([for (final f in chosen) widget.service.photo(f.frame)]);
      } catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.describeError(e))));
        return;
      }
      final request = PrintRequest(
        title: widget.title,
        paper: _paper,
        photos: [
          for (final (i, f) in chosen.indexed)
            PrintPhoto(
              id: f.frame.id,
              bytes: photos[i].bytes,
              cut: _cutOf(f.frame),
              crop: f.frame.crop,
              blackAndWhite: f.blackAndWhite,
              label: l10n.printLabel(f.frame.name, l10n.printSizeOf(f.frame, wholeFrame: _wholeFrame)),
            ),
        ],
      );
      try {
        // Off the main thread where there is one, so the screen keeps
        // moving while large photos are embedded (inline on the web).
        final pdf = await compute(buildPrintPdf, request);
        await widget.sharer.share(pdf, _filename(widget.title));
      } catch (_) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.pdfFailed)));
      }
    } finally {
      if (mounted) setState(() => _building = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (_frames.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.printPhotos)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(l10n.printNoPhotos, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final layout = _layout;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.printPhotos)),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.straighten),
                const SizedBox(width: 12),
                Expanded(child: Text(l10n.printHint, key: const ValueKey('print-hint'))),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.printPaper, style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                SegmentedButton<PaperSize>(
                  segments: [
                    for (final paper in PaperSize.values)
                      ButtonSegment(value: paper, label: Text(_paperName(paper))),
                  ],
                  selected: {_paper},
                  showSelectedIcon: false,
                  onSelectionChanged: _building ? null : (chosen) => setState(() => _paper = chosen.single),
                ),
              ],
            ),
          ),
          if (_frames.any((f) => f.frame.hasMat))
            SwitchListTile(
              key: const ValueKey('whole-frame'),
              title: Text(l10n.printWholeFrame),
              subtitle: Text(l10n.printWholeFrameHint),
              value: _wholeFrame,
              onChanged: _building ? null : (on) => setState(() => _wholeFrame = on),
            ),
          const Divider(),
          if (_frames.length > 1) _selectAll(),
          for (final f in _frames) _tile(f, oversized: layout.oversized.contains(f.frame.id)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            key: const ValueKey('create-pdf'),
            onPressed: _selected.isEmpty || _building ? null : _create,
            icon: _building
                ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.picture_as_pdf_outlined),
            label: Text(_building ? l10n.creatingPdf : l10n.createPdf(layout.pages.length)),
          ),
        ),
      ),
    );
  }

  /// Ticks every photo, or none when they all are; shows how many are.
  Widget _selectAll() {
    final all = _selected.length == _frames.length;
    return CheckboxListTile(
      key: const ValueKey('select-all'),
      tristate: true,
      // Partly ticked shows a dash; tapping it ticks them all.
      value: all ? true : (_selected.isEmpty ? false : null),
      onChanged: _building
          ? null
          : (_) => setState(() {
                if (all) {
                  _selected.clear();
                } else {
                  _selected.addAll([for (final f in _frames) f.frame.id]);
                }
              }),
      title: Text(
        context.l10n.printSelectAll(_selected.length, _frames.length),
        style: Theme.of(context).textTheme.titleSmall,
      ),
    );
  }

  Widget _tile(PrintableFrame printable, {required bool oversized}) {
    final l10n = context.l10n;
    final frame = printable.frame;
    final warning = Theme.of(context).colorScheme.error;
    return CheckboxListTile(
      key: ValueKey('print-frame-${frame.id}'),
      value: _selected.contains(frame.id),
      onChanged: _building
          ? null
          : (on) => setState(() => on! ? _selected.add(frame.id) : _selected.remove(frame.id)),
      secondary: SizedBox.square(
        dimension: 48,
        child: Center(
          child: AspectRatio(
            aspectRatio: frame.photoAspectRatio,
            child: FramePhoto(frame: frame, load: widget.service.photo, blackAndWhite: printable.blackAndWhite),
          ),
        ),
      ),
      title: Text(frame.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.printCutSize(l10n.printSizeOf(frame, wholeFrame: _wholeFrame))),
          FutureBuilder<Size>(
            future: _pixelsOf(frame),
            builder: (context, snapshot) {
              final pixels = snapshot.data;
              if (pixels == null) return const SizedBox.shrink();
              // As printed: a little larger than on screen when the photo
              // has to reach into the extra edge.
              final printed = photoRectOnPrint(pixels, frame.photoSizeMm, frame.printBleed, frame.crop);
              final ppi = (pixels.width / printed.width * 25.4).floor();
              final sharp = ppi >= minSharpPixelsPerInch;
              return Text(
                sharp ? l10n.printPpiGood(ppi) : l10n.printPpiLow(ppi),
                key: ValueKey('print-ppi-${frame.id}'),
                style: sharp ? null : TextStyle(color: warning),
              );
            },
          ),
          if (oversized)
            Text(
              l10n.printOversized(_paperName(_paper)),
              key: ValueKey('print-oversized-${frame.id}'),
              style: TextStyle(color: warning),
            ),
        ],
      ),
    );
  }
}

/// [title] as a file name: without characters file systems refuse.
String _filename(String title) {
  final safe = title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '').trim();
  return '${safe.isEmpty ? 'imprimur' : safe}.pdf';
}
