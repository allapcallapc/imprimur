/// A named group of frames hung together on one wall (e.g. the living room
/// gallery wall). Its frames point back at it through [Frame.setId].
class FrameSet {
  const FrameSet({required this.id, required this.name, this.blackAndWhite = false});

  final int id;
  final String name;

  /// Its frames' photos show (and print) in black and white, unless a
  /// frame says otherwise ([Frame.blackAndWhite]).
  final bool blackAndWhite;

  factory FrameSet.fromJson(Map<String, dynamic> json) => FrameSet(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        blackAndWhite: json['blackAndWhite'] == true,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'blackAndWhite': blackAndWhite};
}
