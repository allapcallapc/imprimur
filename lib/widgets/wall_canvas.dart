import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/frame.dart';
import '../models/wall_layout.dart';
import '../theme/app_colors.dart';
import 'frame_photo.dart';

/// Draws a set's frames to scale, the way they hang on the wall. When
/// [onFrameMoved] is given, frames can be dragged; on release the frame
/// snaps (see [WallLayout.snap]) and [onFrameMoved] gets its new position.
/// Without it the canvas is a read-only preview.
class WallCanvas extends StatefulWidget {
  const WallCanvas({
    super.key,
    required this.frames,
    this.onFrameMoved,
    this.onFrameTap,
    this.showLabels = true,
    this.loadPhoto,
    this.blackAndWhite = false,
    this.highlighted = const {},
  });

  /// The set's frames. Frames without a position aren't drawn.
  final List<Frame> frames;
  final void Function(Frame frame, double xMm, double yMm)? onFrameMoved;
  final void Function(Frame frame)? onFrameTap;

  /// Name and size inside each frame - off for small previews.
  final bool showLabels;

  /// Loads a frame's photo, drawn inside its moulding in place of the
  /// label. Without it, frames are drawn empty.
  final PhotoLoader? loadPhoto;

  /// The set's default: its photos in black and white unless a frame says
  /// otherwise.
  final bool blackAndWhite;

  /// Frames drawn highlighted, like the one being dragged - e.g. those that
  /// changed at a point of the set's history.
  final Set<int> highlighted;

  @override
  State<WallCanvas> createState() => _WallCanvasState();
}

class _WallCanvasState extends State<WallCanvas> {
  /// Within this many screen pixels, a dragged frame lines up with another
  /// frame's edge or centre.
  static const _snapThresholdPx = 10.0;

  int? _dragId;
  double _dragX = 0;
  double _dragY = 0;

  /// Bounds are frozen while dragging, so the drawing doesn't rescale under
  /// the user's finger as the frame moves outwards.
  ({double widthMm, double heightMm})? _frozenBounds;
  double _scale = 1;

  List<Frame> get _placed => [
        for (final f in widget.frames)
          if (f.xMm != null && f.yMm != null) f,
      ];

  void _startDrag(Frame frame) {
    setState(() {
      _frozenBounds = WallLayout.bounds(widget.frames);
      _dragId = frame.id;
      _dragX = frame.xMm!;
      _dragY = frame.yMm!;
    });
  }

  /// Keeps the dragged frame inside the drawn wall, so it never slides out
  /// of sight. The wall keeps a margin around the frames, so each drop
  /// grows it and the next drag can go further.
  void _updateDrag(Frame frame, DragUpdateDetails details) {
    final bounds = _frozenBounds!;
    setState(() {
      _dragX = (_dragX + details.delta.dx / _scale)
          .clamp(0.0, math.max(0.0, bounds.widthMm - frame.widthMm));
      _dragY = (_dragY + details.delta.dy / _scale)
          .clamp(0.0, math.max(0.0, bounds.heightMm - frame.heightMm));
    });
  }

  void _endDrag(Frame frame) {
    final snapped = WallLayout.snap(
      moving: frame,
      xMm: _dragX,
      yMm: _dragY,
      others: widget.frames,
      thresholdMm: _snapThresholdPx / _scale,
    );
    setState(() {
      _dragId = null;
      _frozenBounds = null;
    });
    if (snapped.xMm != frame.xMm || snapped.yMm != frame.yMm) {
      widget.onFrameMoved?.call(frame, snapped.xMm, snapped.yMm);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bounds = _frozenBounds ?? WallLayout.bounds(widget.frames);
    return LayoutBuilder(
      builder: (context, constraints) {
        final byWidth = constraints.maxWidth / bounds.widthMm;
        final byHeight = constraints.hasBoundedHeight
            ? constraints.maxHeight / bounds.heightMm
            : double.infinity;
        _scale = math.min(byWidth, byHeight);
        return Center(
          child: Container(
            key: const ValueKey('wall'),
            width: bounds.widthMm * _scale,
            height: bounds.heightMm * _scale,
            decoration: BoxDecoration(
              color: AppColors.offWhite,
              border: Border.all(color: AppColors.lilac),
            ),
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [for (final frame in _placed) _buildFrame(frame)],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFrame(Frame frame) {
    final dragging = frame.id == _dragId;
    final x = dragging ? _dragX : frame.xMm!;
    final y = dragging ? _dragY : frame.yMm!;
    final interactive = widget.onFrameMoved != null;
    return Positioned(
      key: ValueKey('frame-${frame.id}'),
      left: x * _scale,
      top: y * _scale,
      width: frame.widthMm * _scale,
      height: frame.heightMm * _scale,
      child: GestureDetector(
        onTap: widget.onFrameTap == null ? null : () => widget.onFrameTap!(frame),
        onPanStart: interactive ? (_) => _startDrag(frame) : null,
        onPanUpdate: interactive ? (details) => _updateDrag(frame, details) : null,
        onPanEnd: interactive ? (_) => _endDrag(frame) : null,
        child: _FrameTile(
          frame: frame,
          scale: _scale,
          highlighted: dragging || widget.highlighted.contains(frame.id),
          showLabel: widget.showLabels,
          loadPhoto: widget.loadPhoto,
          blackAndWhite: frame.showsBlackAndWhite(setDefault: widget.blackAndWhite),
        ),
      ),
    );
  }
}

/// One frame, to scale: a dark moulding around its photo. With a known
/// photo opening, the photo shows only in that window, centred in a white
/// mat; without one, it fills the frame. A frame without a photo shows its
/// name and size (or nothing, as a preview).
class _FrameTile extends StatelessWidget {
  const _FrameTile({
    required this.frame,
    required this.scale,
    required this.highlighted,
    required this.showLabel,
    required this.blackAndWhite,
    this.loadPhoto,
  });

  final Frame frame;
  final double scale;
  final bool highlighted;
  final bool showLabel;
  final PhotoLoader? loadPhoto;

  /// Whether the photo is drawn in grey.
  final bool blackAndWhite;

  @override
  Widget build(BuildContext context) {
    // About a 2 cm moulding, never thinner than a hairline. The frame being
    // dragged is the one warm (amber) highlight.
    final border = math.max(1.5, 20 * scale);
    final photo = loadPhoto != null && frame.hasPhoto
        ? FramePhoto(frame: frame, load: loadPhoto!, blackAndWhite: blackAndWhite)
        : null;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.lerp(AppColors.offWhite, AppColors.lilac, 0.25),
        border: Border.all(
          color: highlighted ? AppColors.amber : AppColors.navy,
          width: border,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: highlighted ? 0.3 : 0.15),
            blurRadius: highlighted ? 8 : 3,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      // Inside the moulding: the child is painted over the border, so
      // without this it would cover the moulding.
      child: Padding(
        padding: EdgeInsets.all(border),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (frame.hasOpening) ...[
              const ColoredBox(color: AppColors.offWhite), // The mat.
              Center(
                // Its size to scale; never more than inside the moulding,
                // and always its own shape (the photo's crop).
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: frame.openingWidthMm! * scale,
                    maxHeight: frame.openingHeightMm! * scale,
                  ),
                  child: AspectRatio(
                    key: ValueKey('opening-${frame.id}'),
                    aspectRatio: frame.photoAspectRatio,
                    child: photo ??
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color.lerp(AppColors.offWhite, AppColors.lilac, 0.5),
                          border: Border.all(color: AppColors.navy.withValues(alpha: 0.3), width: 0.5),
                        ),
                      ),
                  ),
                ),
              ),
            ] else
              ?photo,
            if (photo == null && showLabel)
              Padding(
                padding: const EdgeInsets.all(2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        frame.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        context.l10n.outerSizeOf(frame),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            // Marks it for tests. A leaf, last: keying the decoration would
            // rebuild the photo (reloading it) whenever the highlight
            // changes.
            if (highlighted) SizedBox.shrink(key: ValueKey('highlighted-${frame.id}')),
          ],
        ),
      ),
    );
  }
}
