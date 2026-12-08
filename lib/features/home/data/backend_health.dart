class BackendHealth {
  const BackendHealth({
    required this.availableBytes,
    required this.databaseStatus,
    required this.storageStatus,
    required this.status,
  });

  final int availableBytes;
  final String databaseStatus;
  final String storageStatus;
  final String status;

  factory BackendHealth.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final databaseStatus = json['database'];
    final storageStatus = json['storage'];
    final availableBytes = json['available_bytes'];

    if (status != 'ok' ||
        databaseStatus != 'ok' ||
        storageStatus != 'ok' ||
        availableBytes is! int ||
        availableBytes < 0) {
      throw const FormatException('Invalid backend health response.');
    }

    return BackendHealth(
      availableBytes: availableBytes,
      databaseStatus: databaseStatus,
      storageStatus: storageStatus,
      status: status,
    );
  }
}
