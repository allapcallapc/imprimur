import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/frame.dart';
import '../theme/app_colors.dart';

/// Loads a frame's photo bytes - FrameService.photo, which caches them.
typedef PhotoLoader = Future<Uint8List> Function(Frame frame);

/// [frame]'s photo, filling the space it's given (cropped to fit, centred).
/// Shows a placeholder while it downloads and an icon if it can't be
/// loaded. The frame must have a photo.
class FramePhoto extends StatelessWidget {
  const FramePhoto({super.key, required this.frame, required this.load});

  final Frame frame;
  final PhotoLoader load;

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
      builder: (context, constraints) {
        // Decoded about as large as shown, not at full resolution: a
        // full-size photo per frame would use far more memory than the
        // screen needs. The longest side, since a photo cropped to cover a
        // box of another shape is drawn wider (or taller) than the box.
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final longest = [
          if (constraints.hasBoundedWidth) constraints.maxWidth,
          if (constraints.hasBoundedHeight) constraints.maxHeight,
        ].fold(0.0, (a, b) => a > b ? a : b);
        final width = longest == 0 ? null : (longest * dpr).ceil();
        return FutureBuilder<Uint8List>(
          // FrameService.photo returns the same future while the photo is
          // unchanged, so rebuilding doesn't download it again.
          future: load(frame),
          builder: (context, snapshot) {
            if (snapshot.hasError) return broken;
            final bytes = snapshot.data;
            if (bytes == null) return placeholder;
            return Image.memory(
              bytes,
              key: ValueKey('photo-${frame.id}'),
              fit: BoxFit.cover,
              cacheWidth: width,
              gaplessPlayback: true,
              errorBuilder: (context, error, stackTrace) => broken,
            );
          },
        );
      },
    );
  }
}
