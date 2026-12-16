import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Size;

/// A downloaded photo: its image bytes, and which of the frame's photos
/// they are (the frame's photoAssignedAt when they were downloaded - see
/// [Frame.photoAssignedAt]). Kept together so the bytes are never mistaken
/// for another version of the photo.
typedef PhotoData = ({Uint8List bytes, String assignedAt});

/// The unit a frame's size was entered in. Sizes and positions are always
/// stored in millimetres (see the backend's 0002 migration); the unit only
/// decides how they're shown back and typed in.
enum LengthUnit {
  inch('in', 25.4, 2),
  cm('cm', 10, 1);

  const LengthUnit(this.code, this.mmPerUnit, this.decimals);

  /// The value the backend stores ("in" / "cm").
  final String code;
  final double mmPerUnit;

  /// Decimals kept when showing a length in this unit.
  final int decimals;

  static LengthUnit fromCode(String? code) =>
      code == 'cm' ? LengthUnit.cm : LengthUnit.inch;

  double toMm(double value) => value * mmPerUnit;

  double fromMm(double mm) => mm / mmPerUnit;

  /// A length in this unit as a short number, e.g. 203.2 mm -> "8" (in),
  /// 127 mm -> "12.7" (cm), or "12,7" with a [decimalSeparator] of ","
  /// (French). Trailing zeros are dropped.
  String formatNumber(double mm, {String decimalSeparator = '.'}) {
    var text = fromMm(mm).toStringAsFixed(decimals);
    if (text.contains('.')) text = text.replaceFirst(RegExp(r'\.?0+$'), '');
    return text.replaceFirst('.', decimalSeparator);
  }
}

/// Which part of a frame's photo shows in its opening (see the backend's
/// 0005 migration): the photo scaled to just cover the opening, zoomed by
/// [zoom] (1: not zoomed), with [x]/[y] from -1 (its left/top edge)
/// through 0 (its centre) to 1 (its right/bottom edge) - Flutter's
/// BoxFit.cover and Alignment. So it never points outside the photo, and
/// still means something if the opening changes shape.
class PhotoCrop {
  const PhotoCrop({this.zoom = 1, this.x = 0, this.y = 0});

  /// Centred, not zoomed: what a photo shows until it's cropped.
  static const centred = PhotoCrop();

  /// Most a photo can be zoomed into (the backend allows the same).
  static const maxZoom = 20.0;

  final double zoom;
  final double x;
  final double y;

  factory PhotoCrop.fromJson(Map<String, dynamic> json) => PhotoCrop(
        zoom: (json['zoom'] as num).toDouble(),
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {'zoom': zoom, 'x': x, 'y': y};

  /// The size the whole photo ([photo], any unit) is drawn at to fill a
  /// [box] with this crop: just covering it, times [zoom].
  Size drawnSize(Size photo, Size box) {
    final cover = math.max(box.width / photo.width, box.height / photo.height);
    return photo * (cover * zoom);
  }

  /// This crop with the photo dragged by [delta] (box pixels) inside a
  /// [box] showing a [photo] - so the part under the finger follows it -
  /// stopped at the photo's edges.
  PhotoCrop dragged(Offset delta, Size photo, Size box) {
    final drawn = drawnSize(photo, box);
    // The photo's left edge sits (x + 1) / 2 of its overflow left of the
    // box's: moving it right by d takes 2d / overflow off x.
    double along(double value, double d, double overflow) =>
        overflow <= 0 ? value : (value - 2 * d / overflow).clamp(-1.0, 1.0);
    return PhotoCrop(
      zoom: zoom,
      x: along(x, delta.dx, drawn.width - box.width),
      y: along(y, delta.dy, drawn.height - box.height),
    );
  }

  /// This crop zoomed to [newZoom] (kept between 1 and [maxZoom]), keeping
  /// the point at [focal] (box pixels; the box's centre by default) still,
  /// as far as the photo's edges allow.
  PhotoCrop zoomedTo(double newZoom, Size photo, Size box, {Offset? focal}) {
    final target = newZoom.clamp(1.0, maxZoom);
    final point = focal ?? box.center(Offset.zero);
    // Where [point] is on the photo (0..1 across it), now.
    final before = drawnSize(photo, box);
    final left = (x + 1) / 2 * (before.width - box.width);
    final top = (y + 1) / 2 * (before.height - box.height);
    final u = (left + point.dx) / before.width;
    final v = (top + point.dy) / before.height;
    // Put the same spot of the photo back under [point].
    final after = PhotoCrop(zoom: target).drawnSize(photo, box);
    double align(double offset, double overflow) =>
        overflow <= 0 ? 0 : (2 * offset / overflow - 1).clamp(-1.0, 1.0);
    return PhotoCrop(
      zoom: target,
      x: align(u * after.width - point.dx, after.width - box.width),
      y: align(v * after.height - point.dy, after.height - box.height),
    );
  }

  /// How many of the photo's pixels ([photoPixels], its full size) per
  /// inch a print of a [printMm] opening would get with this crop.
  double pixelsPerInch(Size photoPixels, Size printMm) {
    final drawn = drawnSize(photoPixels, printMm);
    // Photo pixels per millimetre of the print, times 25.4.
    return photoPixels.width / drawn.width * 25.4;
  }

  @override
  bool operator ==(Object other) =>
      other is PhotoCrop && other.zoom == zoom && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(zoom, x, y);

  @override
  String toString() => 'PhotoCrop(zoom: $zoom, x: $x, y: $y)';
}

/// How far over the frame's size a photo opening may be typed and still
/// count as the whole frame: sizes are shown rounded to 2 decimals, up to
/// 0.005 in (0.127 mm) off. The backend allows the same.
const openingToleranceMm = 0.2;

/// How much a print reaches past the photo opening on each side, under the
/// mat (see [Frame.printSizeMm]).
const printBleedMm = 3.0;

/// One picture frame on the user's wall: its outer size, and - when it's
/// hung in a [FrameSet] - where it sits in that set (millimetres from the
/// set's top-left corner). It may have a photo opening (see
/// [openingWidthMm]) and hold a photo (see [photoAssignedAt]), cropped to
/// the opening (see [photoCrop]).
class Frame {
  const Frame({
    required this.id,
    required this.name,
    required this.widthMm,
    required this.heightMm,
    this.unit = LengthUnit.inch,
    this.setId,
    this.xMm,
    this.yMm,
    this.openingWidthMm,
    this.openingHeightMm,
    this.photoAssignedAt,
    this.photoCrop,
    this.blackAndWhite,
  });

  final int id;
  final String name;
  final double widthMm;
  final double heightMm;
  final LengthUnit unit;
  final int? setId;
  final double? xMm;
  final double? yMm;

  /// The photo opening: the window the photo shows through (inside the mat,
  /// if the frame has one), centred in the frame - what a print has to
  /// cover. Both null when it's not known yet; at most the outer size.
  final double? openingWidthMm;
  final double? openingHeightMm;

  bool get hasOpening => openingWidthMm != null && openingHeightMm != null;

  /// The shape the photo shows in: the opening, else the whole frame.
  double get photoAspectRatio =>
      hasOpening ? openingWidthMm! / openingHeightMm! : widthMm / heightMm;

  /// When the frame's current photo was assigned (an ISO 8601 timestamp
  /// from the backend), or null when it has no photo. A new photo always
  /// gets a new value, so it also tells whether a downloaded photo is still
  /// the current one.
  final String? photoAssignedAt;

  bool get hasPhoto => photoAssignedAt != null;

  /// How the photo is cropped to [photoAspectRatio]'s shape, or null when
  /// it's not been cropped (see [crop]). Cleared with every new photo.
  final PhotoCrop? photoCrop;

  /// The photo's crop: [photoCrop], else centred and not zoomed.
  PhotoCrop get crop => photoCrop ?? PhotoCrop.centred;

  /// This frame's own choice: its photo in black and white (true) or
  /// colour (false), or null to follow its set ([FrameSet.blackAndWhite]).
  final bool? blackAndWhite;

  /// Whether the photo shows (and prints) in black and white, in a set
  /// whose default is [setDefault] (false for a frame in no set).
  bool showsBlackAndWhite({required bool setDefault}) => blackAndWhite ?? setDefault;

  /// The size the photo is printed at, in millimetres: the opening, else
  /// the whole frame.
  Size get photoSizeMm =>
      hasOpening ? Size(openingWidthMm!, openingHeightMm!) : Size(widthMm, heightMm);

  /// The size a print of the photo is cut to, in millimetres: the opening
  /// and [printBleedMm] more on each side, hidden behind the mat, so a cut
  /// a little off never leaves a gap; without a known opening, the whole
  /// frame.
  Size get printSizeMm {
    final visible = photoSizeMm;
    return Size(visible.width + 2 * printBleed, visible.height + 2 * printBleed);
  }

  /// Whether the photo opening is smaller than the frame (a mat around it),
  /// beyond [openingToleranceMm].
  bool get hasMat =>
      hasOpening &&
      (widthMm - openingWidthMm! > openingToleranceMm || heightMm - openingHeightMm! > openingToleranceMm);

  /// How far a print reaches past what shows, on each side: [printBleedMm]
  /// behind a mat, none without a known opening.
  double get printBleed => hasOpening ? printBleedMm : 0;

  factory Frame.fromJson(Map<String, dynamic> json) => Frame(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        widthMm: (json['widthMm'] as num).toDouble(),
        heightMm: (json['heightMm'] as num).toDouble(),
        unit: LengthUnit.fromCode(json['unit'] as String?),
        setId: (json['setId'] as num?)?.toInt(),
        xMm: (json['xMm'] as num?)?.toDouble(),
        yMm: (json['yMm'] as num?)?.toDouble(),
        openingWidthMm: (json['openingWidthMm'] as num?)?.toDouble(),
        openingHeightMm: (json['openingHeightMm'] as num?)?.toDouble(),
        photoAssignedAt: json['photoAssignedAt'] as String?,
        photoCrop: json['photoCrop'] == null
            ? null
            : PhotoCrop.fromJson(json['photoCrop'] as Map<String, dynamic>),
        blackAndWhite: json['blackAndWhite'] as bool?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'widthMm': widthMm,
        'heightMm': heightMm,
        'unit': unit.code,
        'setId': setId,
        'xMm': xMm,
        'yMm': yMm,
        'openingWidthMm': openingWidthMm,
        'openingHeightMm': openingHeightMm,
        'photoAssignedAt': photoAssignedAt,
        'photoCrop': photoCrop?.toJson(),
        'blackAndWhite': blackAndWhite,
      };

  /// This frame holding another photo: the one assigned at
  /// [photoAssignedAt] (null: none), cropped as [photoCrop] says - e.g. a
  /// past one from its history (PhotoHistoryEntry.inFrame).
  Frame showing(String? photoAssignedAt, PhotoCrop? photoCrop) => Frame(
        id: id,
        name: name,
        widthMm: widthMm,
        heightMm: heightMm,
        unit: unit,
        setId: setId,
        xMm: xMm,
        yMm: yMm,
        openingWidthMm: openingWidthMm,
        openingHeightMm: openingHeightMm,
        photoAssignedAt: photoAssignedAt,
        photoCrop: photoCrop,
        blackAndWhite: blackAndWhite,
      );

  /// This frame moved to ([xMm], [yMm]) in its set.
  Frame movedTo(double xMm, double yMm) => Frame(
        id: id,
        name: name,
        widthMm: widthMm,
        heightMm: heightMm,
        unit: unit,
        setId: setId,
        xMm: xMm,
        yMm: yMm,
        openingWidthMm: openingWidthMm,
        openingHeightMm: openingHeightMm,
        photoAssignedAt: photoAssignedAt,
        photoCrop: photoCrop,
        blackAndWhite: blackAndWhite,
      );
}

/// What the frame dialog produces: everything about a frame except its id
/// and position.
class FrameDraft {
  const FrameDraft({
    required this.name,
    required this.widthMm,
    required this.heightMm,
    required this.unit,
    this.setId,
    this.openingWidthMm,
    this.openingHeightMm,
    this.blackAndWhite,
  });

  final String name;
  final double widthMm;
  final double heightMm;
  final LengthUnit unit;
  final int? setId;

  /// Both null: no opening (clears one the frame had).
  final double? openingWidthMm;
  final double? openingHeightMm;

  /// Black and white (true), colour (false), or null: as its set.
  final bool? blackAndWhite;

  Map<String, dynamic> toJson() => {
        'name': name,
        'widthMm': widthMm,
        'heightMm': heightMm,
        'unit': unit.code,
        'setId': setId,
        'openingWidthMm': openingWidthMm,
        'openingHeightMm': openingHeightMm,
        'blackAndWhite': blackAndWhite,
      };
}
