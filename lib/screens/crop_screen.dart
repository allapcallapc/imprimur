import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/frame.dart';
import '../services/frame_service.dart';
import '../theme/app_colors.dart';
import '../widgets/frame_photo.dart';
import 'frame_actions.dart' show runWithSnackbar;

/// Fewer pixels per inch than this and a print may look blurry: 300 is
/// ideal, 150 is about the least that still looks sharp at arm's length.
const minSharpPixelsPerInch = 150;

/// Opens the crop screen for [frame]'s photo (it must have one). Returns
/// true when a new crop was saved.
Future<bool> showCropScreen(
  BuildContext context,
  FrameService service,
  Frame frame, {
  bool blackAndWhite = false,
}) async {
  final saved = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (context) => CropScreen(frame: frame, service: service, blackAndWhite: blackAndWhite),
    ),
  );
  return saved ?? false;
}

/// Chooses which part of a frame's photo shows in its opening (else the
/// whole frame): drag to move the photo, pinch or use the slider to zoom.
/// Says how many pixels per inch the print would get, and warns when
/// that's too few to look sharp.
class CropScreen extends StatefulWidget {
  const CropScreen({
    super.key,
    required this.frame,
    required this.service,
    this.blackAndWhite = false,
  });

  final Frame frame;
  final FrameService service;

  /// Shows the photo in grey, as it will be printed.
  final bool blackAndWhite;

  @override
  State<CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<CropScreen> {
  late PhotoCrop _crop = widget.frame.crop;

  /// The photo's full size in pixels, the way it's shown (turned upright).
  late final Future<Size> _pixels = widget.service.photo(widget.frame).then((p) => photoPixelSize(p.bytes));

  // The crop and focal point a pinch or drag started from: the gesture is
  // applied to these as a whole, so rounding never adds up.
  PhotoCrop? _gestureCrop;
  Offset _gestureFocal = Offset.zero;

  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    final crop = _crop == PhotoCrop.centred ? null : _crop;
    var photoChanged = false;
    final saved = await runWithSnackbar(context, () async {
      try {
        return await widget.service.cropPhoto(widget.frame, crop);
      } on FrameServiceException catch (e) {
        photoChanged = e.code == 'photo_changed';
        rethrow;
      }
    });
    if (!mounted) return;
    if (saved || photoChanged) {
      // Another photo: this crop was for the old one, and trying again
      // can't help - back to the frame, which reloads (the snackbar says
      // why).
      Navigator.pop(context, true);
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.cropPhoto),
        actions: [
          TextButton(
            onPressed: _saving || _crop == PhotoCrop.centred
                ? null
                : () => setState(() => _crop = PhotoCrop.centred),
            child: Text(l10n.cropReset),
          ),
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(l10n.save),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<Size>(
          future: _pixels,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(l10n.describeError(snapshot.error!), textAlign: TextAlign.center),
                ),
              );
            }
            final pixels = snapshot.data;
            if (pixels == null) return const Center(child: CircularProgressIndicator());
            return _editor(context, pixels);
          },
        ),
      ),
    );
  }

  Widget _editor(BuildContext context, Size pixels) {
    final l10n = context.l10n;
    final frame = widget.frame;
    final ppi = _crop.pixelsPerInch(pixels, frame.photoSizeMm).floor();
    final sharp = ppi >= minSharpPixelsPerInch;
    final printSize = l10n.photoSizeOf(frame);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: AspectRatio(
                aspectRatio: frame.photoAspectRatio,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final box = constraints.biggest;
                    return GestureDetector(
                      key: const ValueKey('crop-area'),
                      onScaleStart: (details) {
                        _gestureCrop = _crop;
                        _gestureFocal = details.localFocalPoint;
                      },
                      onScaleUpdate: (details) {
                        final start = _gestureCrop;
                        if (start == null) return;
                        setState(() {
                          _crop = start
                              .zoomedTo(start.zoom * details.scale, pixels, box, focal: _gestureFocal)
                              .dragged(details.localFocalPoint - _gestureFocal, pixels, box);
                        });
                      },
                      onScaleEnd: (_) => _gestureCrop = null,
                      child: DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.navy, width: 2),
                        ),
                        child: FramePhoto(
                          frame: frame,
                          load: widget.service.photo,
                          crop: _crop,
                          blackAndWhite: widget.blackAndWhite,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(l10n.cropHint, textAlign: TextAlign.center),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              const Icon(Icons.zoom_out),
              Expanded(
                // Logarithmic, so each step zooms by the same factor.
                child: Slider(
                  key: const ValueKey('crop-zoom'),
                  label: l10n.cropZoom,
                  value: math.log(_crop.zoom),
                  max: math.log(PhotoCrop.maxZoom),
                  onChanged: (value) => setState(() {
                    // About the middle of the box: its size doesn't
                    // matter for that, only its shape.
                    final box = Size(frame.photoAspectRatio, 1);
                    _crop = _crop.zoomedTo(math.exp(value), pixels, box);
                  }),
                ),
              ),
              const Icon(Icons.zoom_in),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Row(
            children: [
              Icon(
                sharp ? Icons.check_circle_outline : Icons.warning_amber_rounded,
                color: sharp ? AppColors.indigo : Theme.of(context).colorScheme.error,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  key: const ValueKey('print-resolution'),
                  sharp
                      ? l10n.printResolutionGood(ppi, printSize)
                      : l10n.printResolutionLow(ppi, printSize),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The full size in pixels of the photo in [bytes], the way it's shown:
/// phone photos are often stored sideways with a flag to turn them upright,
/// and the size the decoder reports may be the sideways one - so the shape
/// comes from a small decoded copy, which is turned upright. (The decoder's
/// size is read in getTargetSize: ImageDescriptor's isn't available on the
/// web.)
Future<Size> photoPixelSize(Uint8List bytes) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  var full = Size.zero;
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (width, height) {
      full = Size(width.toDouble(), height.toDouble());
      return ui.TargetImageSize(width: math.min(64, width));
    },
  );
  try {
    final image = (await codec.getNextFrame()).image;
    final landscape = image.width > image.height;
    final portrait = image.width < image.height;
    image.dispose();
    if ((landscape && full.width < full.height) || (portrait && full.width > full.height)) {
      full = full.flipped;
    }
    return full;
  } finally {
    codec.dispose();
  }
}
