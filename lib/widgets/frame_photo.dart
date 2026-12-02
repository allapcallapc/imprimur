import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/frame.dart';
import '../theme/app_colors.dart';

/// Loads a frame's photo bytes - FrameService.photo, which caches them.
typedef PhotoLoader = Future<Uint8List> Function(Frame frame);

/// [frame]'s photo, filling the space it's given (cropped to fit, centred).
/// Shows a placeholder while it downloads and an icon if it can't be
/// loaded. The frame must have a photo.
///
/// The photo is requested once per photo (when the widget is created, or
/// the frame gets another photo), not on every rebuild - the wall rebuilds
/// on every drag movement. A failed download is tried again when the frame
/// is reloaded (a new [Frame] for it), e.g. on pull-to-refresh.
class FramePhoto extends StatefulWidget {
  const FramePhoto({super.key, required this.frame, required this.load});

  final Frame frame;
  final PhotoLoader load;

  @override
  State<FramePhoto> createState() => _FramePhotoState();
}

class _FramePhotoState extends State<FramePhoto> {
  late Future<Uint8List> _bytes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _request();
  }

  @override
  void didUpdateWidget(FramePhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    final frame = widget.frame;
    final old = oldWidget.frame;
    final otherPhoto =
        frame.id != old.id || frame.photoAssignedAt != old.photoAssignedAt;
    if (otherPhoto || (_failed && !identical(frame, old))) _request();
  }

  void _request() {
    _failed = false;
    final bytes = widget.load(widget.frame);
    _bytes = bytes;
    bytes.then<void>((_) {}, onError: (Object _) {
      if (identical(_bytes, bytes)) _failed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: Color.lerp(AppColors.offWhite, AppColors.lilac, 0.5)!,
    );
    final broken = Stack(
      fit: StackFit.expand,
      children: [
        placeholder,
        const Icon(Icons.broken_image_outlined, color: AppColors.indigo),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) => FutureBuilder<Uint8List>(
        future: _bytes,
        builder: (context, snapshot) {
          if (snapshot.hasError) return broken;
          final bytes = snapshot.data;
          if (bytes == null) return placeholder;
          final dpr = MediaQuery.devicePixelRatioOf(context);
          return Image(
            key: ValueKey('photo-${widget.frame.id}'),
            image: _CoverResizedImage(
              bytes,
              frameId: widget.frame.id,
              photoAssignedAt: widget.frame.photoAssignedAt!,
              // Whole pixels, so tiny layout differences don't decode again.
              width: constraints.hasBoundedWidth ? (constraints.maxWidth * dpr).ceilToDouble() : 0,
              height: constraints.hasBoundedHeight ? (constraints.maxHeight * dpr).ceilToDouble() : 0,
            ),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) => broken,
          );
        },
      ),
    );
  }
}

/// [bytes] decoded just large enough to cover a [width] × [height] box (in
/// physical pixels), never larger than the photo itself. Full resolution
/// per frame would use far more memory than the screen needs, and sizing
/// by the box alone would blur a photo whose shape differs from it (a
/// landscape photo covering a portrait box is drawn wider than the box).
/// A 0 side means unknown: the photo is decoded at full size.
///
/// Flutter's image cache keeps its keys (up to 1000 of them) for as long as
/// their decoded image is cached, so the key ([_PhotoImageKey]) names the
/// photo - frame, photo version, size - rather than holding its
/// full-resolution bytes: those would otherwise stay in memory long after
/// FrameService's cache dropped them.
class _CoverResizedImage extends ImageProvider<_PhotoImageKey> {
  const _CoverResizedImage(
    this.bytes, {
    required this.frameId,
    required this.photoAssignedAt,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int frameId;
  final String photoAssignedAt;
  final double width;
  final double height;

  @override
  Future<_PhotoImageKey> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(_PhotoImageKey(frameId, photoAssignedAt, width, height));

  @override
  ImageStreamCompleter loadImage(_PhotoImageKey key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _decode(decode), scale: 1);

  Future<ui.Codec> _decode(ImageDecoderCallback decode) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    return decode(
      buffer,
      getTargetSize: (photoWidth, photoHeight) {
        if (width <= 0 || height <= 0) return ui.TargetImageSize();
        // Phone photos are often stored sideways with a flag to rotate them
        // on display, and these sizes may be the stored ones. So: the
        // photo's shorter side covers the box's longer side, which covers
        // the box whichever way the photo ends up turned.
        final scale = math.min(
          1.0,
          math.max(width, height) / math.min(photoWidth, photoHeight),
        );
        return ui.TargetImageSize(width: (photoWidth * scale).ceil());
      },
    );
  }

}

/// Which decoded photo a [_CoverResizedImage] is: a frame's photo (by its
/// photoAssignedAt, which changes with every new photo) at one size.
@immutable
class _PhotoImageKey {
  const _PhotoImageKey(this.frameId, this.photoAssignedAt, this.width, this.height);

  final int frameId;
  final String photoAssignedAt;
  final double width;
  final double height;

  @override
  bool operator ==(Object other) =>
      other is _PhotoImageKey &&
      other.frameId == frameId &&
      other.photoAssignedAt == photoAssignedAt &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(frameId, photoAssignedAt, width, height);
}
