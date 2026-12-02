import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// Lets the user pick one photo from their gallery. A class rather than a
/// direct image_picker call so tests can hand screens a fake one.
class PhotoPicker {
  const PhotoPicker();

  /// The picked photo's bytes as stored on the phone (full resolution,
  /// never re-compressed: it's printed later), or null if the user backed
  /// out.
  Future<Uint8List?> pick() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      // Skips the photo-library permission prompt on iOS; the location and
      // other metadata aren't needed.
      requestFullMetadata: false,
    );
    return file?.readAsBytes();
  }
}
