class Album {
  const Album({
    required this.id,
    required this.name,
    required this.mediaCount,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final int mediaCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Album.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final mediaCount = json['media_count'];
    final createdAt = json['created_at'];
    final updatedAt = json['updated_at'];
    if (id is! String ||
        name is! String ||
        mediaCount is! int ||
        mediaCount < 0 ||
        createdAt is! String ||
        updatedAt is! String) {
      throw const FormatException('Invalid album response.');
    }

    return Album(
      id: id,
      name: name,
      mediaCount: mediaCount,
      createdAt: DateTime.parse(createdAt),
      updatedAt: DateTime.parse(updatedAt),
    );
  }
}
