class MediaItem {
  const MediaItem({
    required this.id,
    required this.filename,
    required this.mediaType,
    required this.contentType,
    required this.sizeBytes,
    required this.createdAt,
    this.uploaderEmail,
  });

  final String id;
  final String filename;
  final String mediaType;
  final String contentType;
  final int sizeBytes;
  final DateTime createdAt;
  final String? uploaderEmail;

  factory MediaItem.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final filename = json['filename'];
    final mediaType = json['media_type'];
    final contentType = json['content_type'];
    final sizeBytes = json['size_bytes'];
    final createdAt = json['created_at'];
    final uploaderEmail = json['uploader_email'];
    if (id is! String ||
        filename is! String ||
        (mediaType != 'image' && mediaType != 'video') ||
        contentType is! String ||
        sizeBytes is! int ||
        sizeBytes < 0 ||
        createdAt is! String ||
        (uploaderEmail != null && uploaderEmail is! String)) {
      throw const FormatException('Invalid media response.');
    }

    return MediaItem(
      id: id,
      filename: filename,
      mediaType: mediaType,
      contentType: contentType,
      sizeBytes: sizeBytes,
      createdAt: DateTime.parse(createdAt),
      uploaderEmail: uploaderEmail as String?,
    );
  }
}
