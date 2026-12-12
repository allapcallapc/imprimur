import 'dart:typed_data';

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

/// One picture frame on the user's wall: its outer size, and - when it's
/// hung in a [FrameSet] - where it sits in that set (millimetres from the
/// set's top-left corner). It may have a photo opening (see
/// [openingWidthMm]) and hold a photo (see [photoAssignedAt]).
/// How far over the frame's size a photo opening may be typed and still
/// count as the whole frame: sizes are shown rounded to 2 decimals, up to
/// 0.005 in (0.127 mm) off. The backend allows the same.
const openingToleranceMm = 0.2;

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
      };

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
  });

  final String name;
  final double widthMm;
  final double heightMm;
  final LengthUnit unit;
  final int? setId;

  /// Both null: no opening (clears one the frame had).
  final double? openingWidthMm;
  final double? openingHeightMm;

  Map<String, dynamic> toJson() => {
        'name': name,
        'widthMm': widthMm,
        'heightMm': heightMm,
        'unit': unit.code,
        'setId': setId,
        'openingWidthMm': openingWidthMm,
        'openingHeightMm': openingHeightMm,
      };
}
