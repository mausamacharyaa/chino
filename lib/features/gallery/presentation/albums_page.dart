import 'dart:async';

import 'package:flutter/material.dart';

import '../data/album.dart';
import '../data/media_api_service.dart';
import '../data/media_item.dart';
import 'media_viewer_page.dart';

class AlbumsPage extends StatefulWidget {
  const AlbumsPage({super.key, required this.mediaApiService});

  final MediaApiService mediaApiService;

  @override
  State<AlbumsPage> createState() => AlbumsPageState();
}

class AlbumsPageState extends State<AlbumsPage> {
  List<Album> _albums = [];
  bool _isLoading = true;
  bool _isSavingAlbum = false;
  MediaApiException? _loadError;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAlbums());
  }

  Future<void> _loadAlbums() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final albums = await widget.mediaApiService.getAlbums();
      if (!mounted) return;
      setState(() {
        _albums = albums;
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

  Future<void> _createAlbum() async {
    if (_isSavingAlbum) return;
    final name = await _askForName();
    if (!mounted || name == null) return;
    setState(() => _isSavingAlbum = true);
    try {
      final album = await widget.mediaApiService.createAlbum(name);
      if (!mounted) return;
      setState(() => _albums = [..._albums, album]);
      _showMessage('Created ${album.name}');
    } on MediaApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isSavingAlbum = false);
    }
  }

  void createAlbum() {
    unawaited(_createAlbum());
  }

  Future<void> _renameAlbum(Album album) async {
    if (_isSavingAlbum) return;
    final name = await _askForName(initialName: album.name);
    if (!mounted || name == null) return;
    setState(() => _isSavingAlbum = true);
    try {
      final renamed = await widget.mediaApiService.renameAlbum(album.id, name);
      if (!mounted) return;
      setState(() {
        _albums = _albums
            .map((item) => item.id == renamed.id ? renamed : item)
            .toList();
      });
      _showMessage('Renamed album to ${renamed.name}');
    } on MediaApiException catch (error) {
      if (mounted) _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isSavingAlbum = false);
    }
  }

  Future<String?> _askForName({String initialName = ''}) async {
    return showDialog<String>(
      context: context,
      builder: (context) => _AlbumNameDialog(initialName: initialName),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openAlbum(Album album) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => AlbumDetailPage(
          album: album,
          mediaApiService: widget.mediaApiService,
        ),
      ),
    );
    if (mounted) unawaited(_loadAlbums());
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 12, 20),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Albums',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Organize your shared media',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              _isSavingAlbum
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : IconButton(
                      onPressed: _createAlbum,
                      tooltip: 'Create album',
                      icon: const Icon(Icons.create_new_folder_outlined),
                    ),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _loadError != null
              ? _AlbumsMessage(
                  title: 'Unable to load albums',
                  message: _loadError!.message,
                  action: TextButton.icon(
                    onPressed: _loadAlbums,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Retry'),
                  ),
                )
              : _albums.isEmpty
              ? RefreshIndicator(
                  onRefresh: _loadAlbums,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 100),
                      _AlbumsMessage(
                        title: 'No albums yet',
                        message:
                            'Create an album to organize shared photos and videos.',
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadAlbums,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                    itemCount: _albums.length,
                    separatorBuilder: (context, index) =>
                        const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final album = _albums[index];
                      return ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.collections_bookmark_outlined),
                        ),
                        title: Text(album.name),
                        subtitle: Text(
                          '${album.mediaCount} ${album.mediaCount == 1 ? 'item' : 'items'}',
                        ),
                        onTap: () => unawaited(_openAlbum(album)),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'Album actions',
                          onSelected: (action) {
                            if (action == 'rename') {
                              unawaited(_renameAlbum(album));
                            }
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: 'rename',
                              child: Text('Rename'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

class AlbumDetailPage extends StatefulWidget {
  const AlbumDetailPage({
    super.key,
    required this.album,
    required this.mediaApiService,
  });

  final Album album;
  final MediaApiService mediaApiService;

  @override
  State<AlbumDetailPage> createState() => _AlbumDetailPageState();
}

class _AlbumNameDialog extends StatefulWidget {
  const _AlbumNameDialog({required this.initialName});

  final String initialName;

  @override
  State<_AlbumNameDialog> createState() => _AlbumNameDialogState();
}

class _AlbumNameDialogState extends State<_AlbumNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter an album name.');
      return;
    }
    Navigator.pop(context, name);
  }

  String? _error;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initialName.isEmpty ? 'Create album' : 'Rename album'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 100,
        decoration: InputDecoration(
          labelText: 'Album name',
          errorText: _error,
        ),
        onChanged: (_) => setState(() => _error = null),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _AlbumDetailPageState extends State<AlbumDetailPage> {
  List<MediaItem> _media = [];
  bool _isLoading = true;
  bool _isSaving = false;
  MediaApiException? _loadError;

  @override
  void initState() {
    super.initState();
    unawaited(_loadMedia());
  }

  Future<void> _loadMedia() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final media = await widget.mediaApiService.getAlbumMedia(widget.album.id);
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

  Future<void> _manageMedia() async {
    try {
      final available = await _loadAllMedia();
      if (!mounted) return;
      final currentIds = _media.map((item) => item.id).toSet();
      final selectedIds = await showDialog<Set<String>>(
        context: context,
        builder: (context) =>
            _AlbumMediaPicker(media: available, selectedIds: currentIds),
      );
      if (selectedIds == null) return;
      setState(() => _isSaving = true);
      for (final item in available) {
        if (selectedIds.contains(item.id) && !currentIds.contains(item.id)) {
          await widget.mediaApiService.addMediaToAlbum(
            widget.album.id,
            item.id,
          );
        } else if (!selectedIds.contains(item.id) &&
            currentIds.contains(item.id)) {
          await widget.mediaApiService.removeMediaFromAlbum(
            widget.album.id,
            item.id,
          );
        }
      }
      await _loadMedia();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Album updated.')));
      }
    } on MediaApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
        await _loadMedia();
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<List<MediaItem>> _loadAllMedia() async {
    final items = <MediaItem>[];
    var offset = 0;
    const pageSize = 100;
    while (true) {
      final page = await widget.mediaApiService.getMedia(
        limit: pageSize,
        offset: offset,
      );
      items.addAll(page);
      offset += page.length;
      if (page.length < pageSize) return items;
    }
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    if (_isSaving) return;
    final reordered = List<MediaItem>.of(_media);
    final item = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, item);
    setState(() {
      _isSaving = true;
      _media = reordered;
    });
    try {
      await widget.mediaApiService.reorderAlbumMedia(
        widget.album.id,
        reordered.map((media) => media.id).toList(),
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Album order saved.')));
      }
    } on MediaApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
      await _loadMedia();
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _removeMedia(MediaItem item) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await widget.mediaApiService.removeMediaFromAlbum(
        widget.album.id,
        item.id,
      );
      if (!mounted) return;
      setState(() => _media.removeWhere((media) => media.id == item.id));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Removed ${item.filename}')));
    } on MediaApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.album.name),
        actions: [
          IconButton(
            onPressed: _isSaving ? null : _manageMedia,
            tooltip: 'Add or remove media',
            icon: const Icon(Icons.add_photo_alternate_outlined),
          ),
        ],
      ),
      body: _isSaving
          ? const Center(child: CircularProgressIndicator())
          : _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? _AlbumsMessage(
              title: 'Unable to load album media',
              message: _loadError!.message,
              action: TextButton.icon(
                onPressed: _loadMedia,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            )
          : _media.isEmpty
          ? _AlbumsMessage(
              title: 'This album is empty',
              message: 'Add media from your shared gallery.',
              action: TextButton.icon(
                onPressed: _manageMedia,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: const Text('Add media'),
              ),
            )
          : ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: _media.length,
              onReorderItem: (oldIndex, newIndex) =>
                  unawaited(_reorder(oldIndex, newIndex)),
              itemBuilder: (context, index) {
                final item = _media[index];
                final uploadedAt = MaterialLocalizations.of(
                  context,
                ).formatShortDate(item.createdAt.toLocal());
                return ListTile(
                  key: ValueKey(item.id),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (context) => MediaViewerPage(
                        mediaApiService: widget.mediaApiService,
                        item: item,
                        items: _media,
                      ),
                    ),
                  ),
                  leading: item.mediaType == 'image'
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            widget.mediaApiService.downloadUrl(item.id),
                            headers: widget.mediaApiService.requestHeaders,
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(Icons.image_outlined),
                          ),
                        )
                      : const Icon(Icons.play_circle_fill_rounded),
                  title: Text(
                    item.filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${item.uploaderEmail ?? 'Unknown uploader'} · $uploadedAt',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Remove from album',
                        onPressed: () => unawaited(_removeMedia(item)),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      ReorderableDragStartListener(
                        index: index,
                        child: const Icon(Icons.drag_handle_rounded),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _AlbumMediaPicker extends StatefulWidget {
  const _AlbumMediaPicker({required this.media, required this.selectedIds});

  final List<MediaItem> media;
  final Set<String> selectedIds;

  @override
  State<_AlbumMediaPicker> createState() => _AlbumMediaPickerState();
}

class _AlbumMediaPickerState extends State<_AlbumMediaPicker> {
  late final Set<String> _selectedIds = Set.of(widget.selectedIds);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Organize album media'),
      content: SizedBox(
        width: 420,
        height: 420,
        child: widget.media.isEmpty
            ? const Center(child: Text('Upload media before adding it here.'))
            : ListView.builder(
                itemCount: widget.media.length,
                itemBuilder: (context, index) {
                  final item = widget.media[index];
                  return CheckboxListTile(
                    value: _selectedIds.contains(item.id),
                    title: Text(
                      item.filename,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(item.uploaderEmail ?? 'Unknown uploader'),
                    onChanged: (selected) {
                      setState(() {
                        if (selected == true) {
                          _selectedIds.add(item.id);
                        } else {
                          _selectedIds.remove(item.id);
                        }
                      });
                    },
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _selectedIds),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _AlbumsMessage extends StatelessWidget {
  const _AlbumsMessage({
    required this.title,
    required this.message,
    this.action,
  });

  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.collections_bookmark_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 14),
            Text(title, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center),
            ?action,
          ],
        ),
      ),
    );
  }
}
