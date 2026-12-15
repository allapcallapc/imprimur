import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imprimur/widgets/frame_photo.dart';

/// Frame [frameId]'s photo, drawn in grey (see FramePhoto.blackAndWhite).
Finder greyPhoto(int frameId) => find.byWidgetPredicate(
      (widget) =>
          widget is ColorFiltered &&
          widget.key == ValueKey('photo-filter-$frameId') &&
          widget.colorFilter == greyscale,
      description: 'frame $frameId\'s photo in grey',
    );
