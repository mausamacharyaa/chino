import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../data/media_api_service.dart';
import '../data/media_item.dart';

class MediaViewerPage extends StatefulWidget {
  const MediaViewerPage({
    super.key,
    required this.mediaApiService,
    required this.item,
  });

  final MediaApiService mediaApiService;
  final MediaItem item;

  @override
  State<MediaViewerPage> createState() => _MediaViewerPageState();
}

class _MediaViewerPageState extends State<MediaViewerPage> {
  VideoPlayerController? _videoController;
  Object? _videoError;
  bool _isLoadingVideo = true;
  int _imageLoadAttempt = 0;

  bool get _isVideo => widget.item.mediaType == 'video';

  @override
  void initState() {
    super.initState();
    if (_isVideo) unawaited(_initializeVideo());
  }

  @override
  void dispose() {
    final controller = _videoController;
    if (controller != null) unawaited(controller.dispose());
    super.dispose();
  }

  Future<void> _initializeVideo() async {
    final oldController = _videoController;
    _videoController = null;
    if (oldController != null) await oldController.dispose();
    if (!mounted) return;
    setState(() {
      _isLoadingVideo = true;
      _videoError = null;
    });

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.mediaApiService.streamUrl(widget.item.id)),
      httpHeaders: widget.mediaApiService.requestHeaders,
    );
    _videoController = controller;
    try {
      await controller.initialize();
      if (!mounted) return;
      setState(() => _isLoadingVideo = false);
    } on Object catch (error) {
      if (!mounted) return;
      await controller.dispose();
      _videoController = null;
      setState(() {
        _videoError = error;
        _isLoadingVideo = false;
      });
    }
  }

  Future<void> _toggleVideo(VideoPlayerController controller) async {
    try {
      if (controller.value.isPlaying) {
        await controller.pause();
      } else {
        await controller.play();
      }
    } on PlatformException catch (error) {
      if (mounted) setState(() => _videoError = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.item.filename)),
      body: Center(child: _isVideo ? _buildVideo() : _buildPhoto()),
    );
  }

  Widget _buildPhoto() {
    return InteractiveViewer(
      child: Image.network(
        widget.mediaApiService.downloadUrl(widget.item.id),
        headers: widget.mediaApiService.requestHeaders,
        key: ValueKey(_imageLoadAttempt),
        fit: BoxFit.contain,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          final expected = progress.expectedTotalBytes;
          return Center(
            child: CircularProgressIndicator(
              value: expected == null
                  ? null
                  : progress.cumulativeBytesLoaded / expected,
            ),
          );
        },
        errorBuilder: (context, error, stackTrace) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.broken_image_outlined, size: 48),
            const SizedBox(height: 12),
            const Text('Could not display this photo.'),
            TextButton(
              onPressed: () => setState(() => _imageLoadAttempt++),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideo() {
    if (_isLoadingVideo) return const CircularProgressIndicator();
    final error = _videoError;
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48),
            const SizedBox(height: 12),
            const Text('Could not play this video.'),
            TextButton(
              onPressed: () => unawaited(_initializeVideo()),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) {
      return const CircularProgressIndicator();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          aspectRatio: controller.value.aspectRatio,
          child: VideoPlayer(controller),
        ),
        VideoProgressIndicator(controller, allowScrubbing: true),
        ValueListenableBuilder<VideoPlayerValue>(
          valueListenable: controller,
          builder: (context, value, child) => IconButton(
            tooltip: value.isPlaying ? 'Pause' : 'Play',
            iconSize: 44,
            onPressed: () => unawaited(_toggleVideo(controller)),
            icon: Icon(
              value.isPlaying
                  ? Icons.pause_circle_filled_rounded
                  : Icons.play_circle_fill_rounded,
            ),
          ),
        ),
      ],
    );
  }
}
