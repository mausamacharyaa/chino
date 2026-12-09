import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../gallery/data/media_api_service.dart';
import '../../gallery/data/media_item.dart';
import '../../home/data/backend_health.dart';
import '../../home/data/home_repository.dart';

typedef MediaPicker = Future<List<PlatformFile>> Function();

class UploadPage extends StatefulWidget {
  const UploadPage({
    super.key,
    required this.mediaApiService,
    required this.healthRepository,
    this.mediaPicker,
    this.onUploadComplete,
  });

  final MediaApiService mediaApiService;
  final HomeRepository healthRepository;
  final MediaPicker? mediaPicker;
  final VoidCallback? onUploadComplete;

  @override
  State<UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends State<UploadPage> {
  final List<_SelectedMedia> _files = [];
  late Future<BackendHealth> _healthFuture;
  bool _isPicking = false;

  @override
  void initState() {
    super.initState();
    _healthFuture = widget.healthRepository.getHealth();
  }

  Future<void> _pickFiles() async {
    setState(() => _isPicking = true);
    try {
      final result =
          await (widget.mediaPicker ??
              () => FilePicker.pickFiles(type: FileType.media))();
      if (!mounted || result.isEmpty) return;
      final selected = result.where((file) => file.path != null).toList();
      setState(() {
        _files.addAll(selected.map(_SelectedMedia.new));
      });
      if (selected.length != result.length) {
        _showMessage('Some selected files are not available to upload.');
      }
    } on PlatformException catch (error) {
      _showMessage(
        'Could not open the media picker: ${error.message ?? 'unknown error'}',
      );
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  Future<void> _uploadPending() async {
    final pending = _files
        .where(
          (file) =>
              file.status == _UploadStatus.pending ||
              file.status == _UploadStatus.failed,
        )
        .toList();
    for (final file in pending) {
      await _upload(file);
    }
  }

  Future<void> _upload(_SelectedMedia file) async {
    setState(() {
      file.status = _UploadStatus.uploading;
      file.progress = 0;
      file.error = null;
    });
    try {
      final uploaded = await widget.mediaApiService.uploadFile(
        file.file.path!,
        filename: file.file.name,
        onSendProgress: (sent, total) {
          if (mounted) {
            setState(() {
              file.progress = total > 0
                  ? (sent / total).clamp(0, 1).toDouble()
                  : 0;
            });
          }
        },
      );
      if (!mounted) return;
      setState(() {
        file.status = _UploadStatus.completed;
        file.progress = 1;
        file.uploaded = uploaded;
      });
      widget.onUploadComplete?.call();
      _showMessage('Uploaded ${file.file.name}.');
    } on MediaApiException catch (error) {
      _markFailed(file, error.message);
    } on FileSystemException catch (error) {
      _markFailed(file, 'Could not read the selected file: ${error.message}');
    }
  }

  void _markFailed(_SelectedMedia file, String message) {
    if (!mounted) return;
    setState(() {
      file.status = _UploadStatus.failed;
      file.error = message;
    });
    _showMessage('Upload failed for ${file.file.name}: $message');
  }

  void _retryHealth() {
    setState(() {
      _healthFuture = widget.healthRepository.getHealth();
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPending = _files.any(
      (file) =>
          file.status == _UploadStatus.pending ||
          file.status == _UploadStatus.failed,
    );
    final isUploading = _files.any(
      (file) => file.status == _UploadStatus.uploading,
    );
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Upload')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Icon(
            Icons.cloud_upload_outlined,
            size: 64,
            color: colorScheme.primary,
          ),
          const SizedBox(height: 20),
          Text(
            'Upload to your own storage',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'Choose images and videos to save on your TogetherCloud server.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          _ServerConnectionIndicator(
            future: _healthFuture,
            onRetry: _retryHealth,
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: _isPicking ? null : _pickFiles,
            icon: _isPicking
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('Select photos and videos'),
          ),
          if (_files.isNotEmpty) ...[
            const SizedBox(height: 16),
            for (final file in _files)
              _UploadFileTile(
                file: file,
                onRetry: () => unawaited(_upload(file)),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: hasPending && !isUploading ? _uploadPending : null,
              icon: isUploading
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_upload_outlined),
              label: Text(isUploading ? 'Uploading…' : 'Upload selected files'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ServerConnectionIndicator extends StatelessWidget {
  const _ServerConnectionIndicator({
    required this.future,
    required this.onRetry,
  });

  final Future<BackendHealth> future;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<BackendHealth>(
      future: future,
      builder: (context, snapshot) {
        final connected = snapshot.hasData;
        final isLoading = snapshot.connectionState == ConnectionState.waiting;
        final color = connected
            ? Colors.green
            : Theme.of(context).colorScheme.error;
        final label = isLoading
            ? 'Checking server connection…'
            : connected
            ? 'Server connected'
            : 'Server disconnected';
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isLoading
                  ? Icons.sync_rounded
                  : connected
                  ? Icons.check_circle_outline
                  : Icons.cloud_off_outlined,
              size: 18,
              color: color,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: color),
            ),
            if (!connected && !isLoading)
              IconButton(
                onPressed: onRetry,
                tooltip: 'Retry connection',
                icon: Icon(Icons.refresh_rounded, size: 18, color: color),
                visualDensity: VisualDensity.compact,
              ),
          ],
        );
      },
    );
  }
}

class _UploadFileTile extends StatelessWidget {
  const _UploadFileTile({required this.file, required this.onRetry});

  final _SelectedMedia file;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final statusText = switch (file.status) {
      _UploadStatus.pending => 'Ready to upload',
      _UploadStatus.uploading => 'Uploading ${(file.progress * 100).round()}%',
      _UploadStatus.completed => 'Uploaded',
      _UploadStatus.failed => file.error ?? 'Upload failed',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  file.file.extension?.toLowerCase() == 'mp4'
                      ? Icons.videocam_outlined
                      : Icons.image_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    file.file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (file.status == _UploadStatus.failed)
                  IconButton(
                    onPressed: onRetry,
                    tooltip: 'Retry upload',
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                if (file.status == _UploadStatus.completed)
                  const Icon(Icons.check_circle_outline, color: Colors.green),
              ],
            ),
            Text(
              statusText,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: file.status == _UploadStatus.failed
                    ? Theme.of(context).colorScheme.error
                    : null,
              ),
            ),
            if (file.status == _UploadStatus.uploading) ...[
              const SizedBox(height: 6),
              LinearProgressIndicator(value: file.progress),
            ],
          ],
        ),
      ),
    );
  }
}

enum _UploadStatus { pending, uploading, completed, failed }

class _SelectedMedia {
  _SelectedMedia(this.file);

  final PlatformFile file;
  _UploadStatus status = _UploadStatus.pending;
  double progress = 0;
  String? error;
  MediaItem? uploaded;
}
