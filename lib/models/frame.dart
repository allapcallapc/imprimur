/// One picture frame on the user's wall (e.g. "Living room"). Deliberately
/// minimal for the initial scaffold - its size and assigned photo come
/// later.
class Frame {
  const Frame({required this.id, required this.name});

  final int id;
  final String name;

  factory Frame.fromJson(Map<String, dynamic> json) => Frame(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}
