import 'dart:async';

import 'package:flutter/material.dart';

import '../../gallery/data/media_api_service.dart';
import '../../gallery/data/media_item.dart';
import '../../gallery/presentation/media_viewer_page.dart';

class RecentMedia extends StatefulWidget {
  const RecentMedia({super.key, required this.mediaApiService});

  final MediaApiService mediaApiService;

  @override
  State<RecentMedia> createState() => RecentMediaState();
}

class RecentMediaState extends State<RecentMedia> {
  List<MediaItem> _media = [];
  bool _isLoading = true;
  MediaApiException? _loadError;

  @override
  void initState() {
    super.initState();
    unawaited(refresh());
  }

  Future<void> refresh() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final media = await widget.mediaApiService.getMedia(limit: 4);
      if (!mounted) return;
      setState(() {
        _media = media;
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

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final error = _loadError;
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            Expanded(child: Text(error.message)),
            TextButton(onPressed: refresh, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_media.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 100),
        child: _RecentEmptyState(),
      );
    }

    return SizedBox(
      height: 174,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        scrollDirection: Axis.horizontal,
        itemCount: _media.length,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final item = _media[index];
          final uploadedAt = MaterialLocalizations.of(
            context,
          ).formatShortDate(item.createdAt.toLocal());
          return SizedBox(
            width: 144,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (context) => MediaViewerPage(
                    mediaApiService: widget.mediaApiService,
                    item: item,
                    items: _media,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 144,
                      height: 108,
                      child: item.mediaType == 'image'
                          ? Image.network(
                              widget.mediaApiService.downloadUrl(item.id),
                              headers: widget.mediaApiService.requestHeaders,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  const _RecentMediaIcon(),
                            )
                          : const _RecentMediaIcon(isVideo: true),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  Text(
                    '${item.uploaderEmail ?? 'Unknown uploader'} · $uploadedAt',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RecentEmptyState extends StatelessWidget {
  const _RecentEmptyState();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.photo_library_outlined,
              size: 44,
              color: colorScheme.primary,
            ),
            const SizedBox(height: 10),
            Text(
              'No recent media',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Uploaded files will appear here.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentMediaIcon extends StatelessWidget {
  const _RecentMediaIcon({this.isVideo = false});

  final bool isVideo;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          isVideo
              ? Icons.play_circle_fill_rounded
              : Icons.broken_image_outlined,
          size: 40,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}
