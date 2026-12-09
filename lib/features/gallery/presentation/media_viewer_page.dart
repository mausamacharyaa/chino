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
    this.items,
  });

  final MediaApiService mediaApiService;
  final MediaItem item;
  final List<MediaItem>? items;

  @override
  State<MediaViewerPage> createState() => _MediaViewerPageState();
}

class _MediaViewerPageState extends State<MediaViewerPage> {
  late final List<MediaItem> _items;
  late final PageController _pageController;
  late int _currentIndex;

  MediaItem get _currentItem => _items[_currentIndex];

  @override
  void initState() {
    super.initState();
    final suppliedItems = widget.items;
    if (suppliedItems == null || suppliedItems.isEmpty) {
      _items = [widget.item];
      _currentIndex = 0;
    } else {
      final itemIndex = suppliedItems.indexWhere(
        (item) => item.id == widget.item.id,
      );
      if (itemIndex == -1) {
        _items = List.unmodifiable([widget.item, ...suppliedItems]);
        _currentIndex = 0;
      } else {
        _items = List.unmodifiable(suppliedItems);
        _currentIndex = itemIndex;
      }
    }
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_currentItem.filename),
        actions: [
          if (_items.length > 1)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text('${_currentIndex + 1}/${_items.length}'),
              ),
            ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: _items.length,
        onPageChanged: (index) => setState(() => _currentIndex = index),
        itemBuilder: (context, index) {
          final item = _items[index];
          return _MediaViewerContent(
            key: ValueKey(item.id),
            item: item,
            mediaApiService: widget.mediaApiService,
            isActive: index == _currentIndex,
          );
        },
      ),
    );
  }
}

class _MediaViewerContent extends StatefulWidget {
  const _MediaViewerContent({
    super.key,
    required this.item,
    required this.mediaApiService,
    required this.isActive,
  });

  final MediaItem item;
  final MediaApiService mediaApiService;
  final bool isActive;

  @override
  State<_MediaViewerContent> createState() => _MediaViewerContentState();
}

class _MediaViewerContentState extends State<_MediaViewerContent> {
  final TransformationController _transformationController =
      TransformationController();
  VideoPlayerController? _videoController;
  Object? _videoError;
  bool _isLoadingVideo = true;
  bool _isPhotoZoomed = false;
  int _imageLoadAttempt = 0;
  int _videoRequest = 0;

  bool get _isVideo => widget.item.mediaType == 'video';

  @override
  void initState() {
    super.initState();
    _transformationController.addListener(_onTransformationChanged);
    if (widget.isActive && _isVideo) unawaited(_initializeVideo());
  }

  @override
  void didUpdateWidget(covariant _MediaViewerContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive == widget.isActive || !_isVideo) return;
    if (widget.isActive) {
      unawaited(_initializeVideo());
    } else {
      _releaseVideo();
    }
  }

  @override
  void dispose() {
    _transformationController
      ..removeListener(_onTransformationChanged)
      ..dispose();
    _releaseVideo();
    super.dispose();
  }

  void _onTransformationChanged() {
    final isZoomed =
        _transformationController.value.getMaxScaleOnAxis() > 1.01;
    if (isZoomed != _isPhotoZoomed && mounted) {
      setState(() => _isPhotoZoomed = isZoomed);
    }
  }

  Future<void> _initializeVideo() async {
    final request = ++_videoRequest;
    final previousController = _videoController;
    _videoController = null;
    if (previousController != null) await previousController.dispose();
    if (!mounted || request != _videoRequest || !widget.isActive) return;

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
      if (!mounted || request != _videoRequest) {
        await controller.dispose();
        return;
      }
      setState(() => _isLoadingVideo = false);
    } on Object catch (error) {
      await controller.dispose();
      if (!mounted || request != _videoRequest) return;
      _videoController = null;
      setState(() {
        _videoError = error;
        _isLoadingVideo = false;
      });
    }
  }

  void _releaseVideo() {
    _videoRequest++;
    final controller = _videoController;
    _videoController = null;
    if (controller != null) unawaited(controller.dispose());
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
    return Center(child: _isVideo ? _buildVideo() : _buildPhoto());
  }

  Widget _buildPhoto() {
    return LayoutBuilder(
      builder: (context, constraints) => InteractiveViewer(
        transformationController: _transformationController,
        panEnabled: _isPhotoZoomed,
        minScale: 1,
        maxScale: 5,
        child: SizedBox(
          width: constraints.maxWidth,
          height: constraints.maxHeight,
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
        ),
      ),
    );
  }

  Widget _buildVideo() {
    if (!widget.isActive) {
      return const Icon(Icons.play_circle_outline_rounded, size: 56);
    }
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
