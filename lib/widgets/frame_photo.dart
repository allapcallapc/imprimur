import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/frame.dart';
import '../theme/app_colors.dart';

/// Loads a frame's photo - FrameService.photo, which caches it.
typedef PhotoLoader = Future<PhotoData> Function(Frame frame);

/// [frame]'s photo, filling the space it's given, cropped as the frame says
/// ([Frame.crop]) or as [crop] says when given (the crop screen, while it's
/// being chosen). Shows a placeholder while it downloads and an icon if it
/// can't be loaded. The frame must have a photo. With [blackAndWhite], it's
/// drawn in grey (the photo itself is never changed).
///
/// The photo is requested once per photo (when the widget is created, or
/// the frame gets another photo), not on every rebuild - the wall rebuilds
/// on every drag movement. A failed download is tried again when the frame
/// is reloaded (a new [Frame] for it), e.g. on pull-to-refresh.
class FramePhoto extends StatefulWidget {
  const FramePhoto({
    super.key,
    required this.frame,
    required this.load,
    this.crop,
    this.blackAndWhite = false,
  });

  final Frame frame;
  final PhotoLoader load;
  final PhotoCrop? crop;

  /// Whether to draw it in grey: see Frame.showsBlackAndWhite.
  final bool blackAndWhite;

  @override
  State<FramePhoto> createState() => _FramePhotoState();
}

class _FramePhotoState extends State<FramePhoto> {
  late Future<PhotoData> _photo;
  bool _failed = false;

  /// The frame's crop for the photo it was set for ([_cropPhoto]): while a
  /// replaced photo downloads, the previous one keeps the crop made for it.
  PhotoCrop _crop = PhotoCrop.centred;
  String? _cropPhoto;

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
    final photo = widget.load(widget.frame);
    _photo = photo;
    photo.then<void>((_) {}, onError: (Object _) {
      if (identical(_photo, photo)) _failed = true;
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
      builder: (context, constraints) => FutureBuilder<PhotoData>(
        future: _photo,
        builder: (context, snapshot) {
          if (snapshot.hasError) return broken;
          // While a new photo loads, this is still the previous one - so
          // the image is labelled with the version the bytes came with,
          // never the frame's (possibly newer, or older) one.
          final photo = snapshot.data;
          if (photo == null) return placeholder;
          if (photo.assignedAt == widget.frame.photoAssignedAt) {
            _crop = widget.frame.crop;
            _cropPhoto = photo.assignedAt;
          } else if (_cropPhoto != photo.assignedAt) {
            _crop = PhotoCrop.centred;
          }
          final crop = widget.crop ?? _crop;
          final dpr = MediaQuery.devicePixelRatioOf(context) * decodeZoomFor(crop.zoom);
          // Covering the box with the crop's part of the photo lined up
          // with the box (BoxFit.cover + Alignment), then zoomed about that
          // same point: see PhotoCrop.
          final alignment = Alignment(crop.x, crop.y);
          final image = Image(
            key: ValueKey('photo-${widget.frame.id}'),
            image: _CoverResizedImage(
              photo.bytes,
              frameId: widget.frame.id,
              photoAssignedAt: photo.assignedAt,
              // Whole pixels, so tiny layout differences don't decode again.
              width: constraints.hasBoundedWidth ? (constraints.maxWidth * dpr).ceilToDouble() : 0,
              height: constraints.hasBoundedHeight ? (constraints.maxHeight * dpr).ceilToDouble() : 0,
            ),
            fit: BoxFit.cover,
            alignment: alignment,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) => broken,
          );
          // Always the same widgets around the image, zoomed or not, grey
          // or not, so starting to zoom or switching to black and white
          // doesn't rebuild it (a blank frame).
          return ColorFiltered(
            key: ValueKey('photo-filter-${widget.frame.id}'),
            colorFilter: widget.blackAndWhite ? greyscale : unchangedColors,
            child: ClipRect(
              child: Transform.scale(
                key: ValueKey('photo-zoom-${widget.frame.id}'),
                scale: crop.zoom,
                alignment: alignment,
                child: image,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Draws a photo in grey: each pixel's brightness as people see it, kept as
/// red, green and blue alike. Weighted as PDF's colour blend weighs it
/// (0.30 red, 0.59 green, 0.11 blue), so the print (print_sheet.dart) is
/// the grey the screen shows.
const greyscale = ColorFilter.matrix(<double>[
  0.30, 0.59, 0.11, 0, 0, //
  0.30, 0.59, 0.11, 0, 0, //
  0.30, 0.59, 0.11, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// Leaves a photo's colours as they are (in place of [greyscale]).
const unchangedColors = ColorFilter.matrix(<double>[
  1, 0, 0, 0, 0, //
  0, 1, 0, 0, 0, //
  0, 0, 1, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// How much larger than its box a photo zoomed by [zoom] is decoded, so it
/// stays sharp: [zoom] rounded up to the next step of 1, 1.41, 2, 2.83, 4...
/// (at most PhotoCrop.maxZoom), so pinching doesn't decode it again at
/// every step yet never decodes it more than twice as many pixels as it
/// needs.
@visibleForTesting
double decodeZoomFor(double zoom) {
  if (zoom <= 1) return 1;
  final steps = (2 * math.log(zoom) / math.ln2 - 1e-9).ceil();
  return math.min(math.pow(2, steps / 2).toDouble(), PhotoCrop.maxZoom);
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

  /// Equal for the same bytes at the same size, so a rebuild (every drag
  /// movement on the wall) doesn't make the Image resolve it again.
  @override
  bool operator ==(Object other) =>
      other is _CoverResizedImage &&
      identical(other.bytes, bytes) &&
      other.frameId == frameId &&
      other.photoAssignedAt == photoAssignedAt &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode =>
      Object.hash(identityHashCode(bytes), frameId, photoAssignedAt, width, height);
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
