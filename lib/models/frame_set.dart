/// A named group of frames hung together on one wall (e.g. the living room
/// gallery wall). Its frames point back at it through [Frame.setId].
class FrameSet {
  const FrameSet({required this.id, required this.name});

  final int id;
  final String name;

  factory FrameSet.fromJson(Map<String, dynamic> json) => FrameSet(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}
