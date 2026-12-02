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
  inch('in', 25.4, 'in', 2),
  cm('cm', 10, 'cm', 1);

  const LengthUnit(this.code, this.mmPerUnit, this.label, this.decimals);

  /// The value the backend stores ("in" / "cm").
  final String code;
  final double mmPerUnit;
  final String label;

  /// Decimals kept when showing a length in this unit.
  final int decimals;

  static LengthUnit fromCode(String? code) =>
      code == 'cm' ? LengthUnit.cm : LengthUnit.inch;

  double toMm(double value) => value * mmPerUnit;

  double fromMm(double mm) => mm / mmPerUnit;

  /// A length in this unit as a short number, e.g. 203.2 mm -> "8" (in),
  /// 127 mm -> "12.7" (cm). Trailing zeros are dropped.
  String formatNumber(double mm) {
    final text = fromMm(mm).toStringAsFixed(decimals);
    if (!text.contains('.')) return text;
    return text.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  /// "8 × 10 in"
  String formatSize(double widthMm, double heightMm) =>
      '${formatNumber(widthMm)} × ${formatNumber(heightMm)} $label';
}

/// One picture frame on the user's wall: its outer size, and - when it's
/// hung in a [FrameSet] - where it sits in that set (millimetres from the
/// set's top-left corner). It may hold a photo (see [photoAssignedAt]).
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

  /// When the frame's current photo was assigned (an ISO 8601 timestamp
  /// from the backend), or null when it has no photo. A new photo always
  /// gets a new value, so it also tells whether a downloaded photo is still
  /// the current one.
  final String? photoAssignedAt;

  bool get hasPhoto => photoAssignedAt != null;

  String get sizeLabel => unit.formatSize(widthMm, heightMm);

  factory Frame.fromJson(Map<String, dynamic> json) => Frame(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        widthMm: (json['widthMm'] as num).toDouble(),
        heightMm: (json['heightMm'] as num).toDouble(),
        unit: LengthUnit.fromCode(json['unit'] as String?),
        setId: (json['setId'] as num?)?.toInt(),
        xMm: (json['xMm'] as num?)?.toDouble(),
        yMm: (json['yMm'] as num?)?.toDouble(),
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
  });

  final String name;
  final double widthMm;
  final double heightMm;
  final LengthUnit unit;
  final int? setId;

  Map<String, dynamic> toJson() => {
        'name': name,
        'widthMm': widthMm,
        'heightMm': heightMm,
        'unit': unit.code,
        'setId': setId,
      };
}
