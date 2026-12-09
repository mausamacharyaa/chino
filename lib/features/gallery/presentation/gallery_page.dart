import 'dart:async';

import 'package:flutter/material.dart';

import '../data/media_api_service.dart';
import '../data/media_item.dart';

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key, required this.mediaApiService});

  final MediaApiService mediaApiService;

  @override
  State<GalleryPage> createState() => GalleryPageState();
}

class GalleryPageState extends State<GalleryPage> {
  static const _pageSize = 30;

  final _scrollController = ScrollController();
  final List<MediaItem> _media = [];
  int _offset = 0;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  MediaApiException? _loadError;
  MediaApiException? _loadMoreError;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    unawaited(_loadFirstPage());
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void refresh() {
    unawaited(_loadFirstPage());
  }

  void _onScroll() {
    if (_scrollController.position.extentAfter < 300) {
      unawaited(_loadNextPage());
    }
  }

  Future<void> _loadFirstPage() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
      _loadMoreError = null;
      _offset = 0;
      _hasMore = true;
    });
    try {
      final page = await widget.mediaApiService.getMedia(
        limit: _pageSize,
        offset: 0,
      );
      if (!mounted) return;
      setState(() {
        _media
          ..clear()
          ..addAll(page);
        _offset = page.length;
        _hasMore = page.length == _pageSize;
        _isLoading = false;
      });
    } on MediaApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadNextPage() async {
    if (_isLoading || _isLoadingMore || !_hasMore || _loadError != null) {
      return;
    }
    setState(() {
      _isLoadingMore = true;
      _loadMoreError = null;
    });
    try {
      final page = await widget.mediaApiService.getMedia(
        limit: _pageSize,
        offset: _offset,
      );
      if (!mounted) return;
      setState(() {
        _media.addAll(page);
        _offset += page.length;
        _hasMore = page.length == _pageSize;
        _isLoadingMore = false;
      });
    } on MediaApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadMoreError = error;
        _isLoadingMore = false;
      });
    }
  }

  Future<void> _download(MediaItem item) async {
    try {
      final destination = await widget.mediaApiService.downloadMedia(item);
      if (!mounted || destination == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved ${item.filename}')),
      );
    } on MediaApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  Future<void> _delete(MediaItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete media?'),
        content: Text(
          'Delete "${item.filename}" from your storage? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.mediaApiService.deleteMedia(item.id);
      if (!mounted) return;
      setState(() => _media.removeWhere((media) => media.id == item.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Deleted ${item.filename}')),
      );
    } on MediaApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Gallery',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Your stored media',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _loadError != null
              ? _GalleryMessage(
                  title: 'Unable to load media',
                  message: _loadError!.message,
                  action: TextButton.icon(
                    onPressed: refresh,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Retry'),
                  ),
                )
              : _media.isEmpty
              ? RefreshIndicator(
                  onRefresh: _loadFirstPage,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 120),
                      _GalleryMessage(
                        title: 'No media yet',
                        message: 'Files stored on your server will appear here.',
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadFirstPage,
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    itemCount:
                        _media.length +
                        (_hasMore || _loadMoreError != null ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == _media.length) {
                        if (_loadMoreError != null) {
                          return Center(
                            child: TextButton.icon(
                              onPressed: _loadNextPage,
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Could not load more. Retry'),
                            ),
                          );
                        }
                        return const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      final item = _media[index];
                      return Column(
                        children: [
                          ListTile(
                            onTap: item.mediaType == 'image'
                                ? () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (context) => _PhotoViewerPage(
                                          mediaApiService:
                                              widget.mediaApiService,
                                          item: item,
                                        ),
                                      ),
                                    );
                                  }
                                : null,
                            leading: item.mediaType == 'image'
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.network(
                                      widget.mediaApiService.downloadUrl(
                                        item.id,
                                      ),
                                      headers: widget
                                          .mediaApiService
                                          .requestHeaders,
                                      width: 52,
                                      height: 52,
                                      fit: BoxFit.cover,
                                      errorBuilder:
                                          (context, error, stackTrace) =>
                                              const _MediaIcon(isVideo: false),
                                    ),
                                  )
                                : const _MediaIcon(isVideo: true),
                            title: Text(
                              item.filename,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(_formatSize(item.sizeBytes)),
                            trailing: PopupMenuButton<String>(
                              tooltip: 'Media actions',
                              onSelected: (action) {
                                if (action == 'download') {
                                  unawaited(_download(item));
                                } else {
                                  unawaited(_delete(item));
                                }
                              },
                              itemBuilder: (context) => const [
                                PopupMenuItem(
                                  value: 'download',
                                  child: Text('Download original'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete'),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                        ],
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _PhotoViewerPage extends StatefulWidget {
  const _PhotoViewerPage({
    required this.mediaApiService,
    required this.item,
  });

  final MediaApiService mediaApiService;
  final MediaItem item;

  @override
  State<_PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<_PhotoViewerPage> {
  int _loadAttempt = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.item.filename)),
      body: Center(
        child: InteractiveViewer(
          child: Image.network(
            widget.mediaApiService.downloadUrl(widget.item.id),
            headers: widget.mediaApiService.requestHeaders,
            key: ValueKey(_loadAttempt),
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
                  onPressed: () => setState(() => _loadAttempt++),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MediaIcon extends StatelessWidget {
  const _MediaIcon({required this.isVideo});

  final bool isVideo;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      height: 52,
      child: Icon(
        isVideo ? Icons.play_circle_fill_rounded : Icons.image_outlined,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

class _GalleryMessage extends StatelessWidget {
  const _GalleryMessage({
    required this.title,
    required this.message,
    this.action,
  });

  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.photo_library_outlined,
              size: 48,
              color: colorScheme.primary,
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}
