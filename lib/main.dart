import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'features/auth/data/auth_api_service.dart';
import 'features/auth/data/auth_controller.dart';
import 'features/auth/presentation/sign_in_page.dart';
import 'features/gallery/presentation/albums_page.dart';
import 'features/gallery/data/media_api_service.dart';
import 'features/gallery/presentation/gallery_page.dart';
import 'features/home/data/backend_health.dart';
import 'features/home/data/home_api_service.dart';
import 'features/home/data/home_repository.dart';
import 'features/home/presentation/recent_media.dart';
import 'features/home/presentation/notifications_page.dart';
import 'features/home/presentation/settings_page.dart';
import 'features/upload/presentation/upload_page.dart';

typedef CameraImagePicker = Future<XFile?> Function();

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    this.healthRepository,
    this.mediaApiService,
    this.mediaPicker,
    this.cameraImagePicker,
    this.authController,
  });

  final HomeRepository? healthRepository;
  final MediaApiService? mediaApiService;
  final MediaPicker? mediaPicker;
  final CameraImagePicker? cameraImagePicker;
  final AuthController? authController;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final AuthController _authController =
      widget.authController ?? AuthSessionController();
  late Future<void> _initialization = _authController.initialize();

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF14213D);
    const hotPink = Color(0xFFFF2D7A);

    return MaterialApp(
      title: 'TogetherCloud',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: const ColorScheme.light(
          primary: hotPink,
          onPrimary: Colors.white,
          secondary: navy,
          onSecondary: Colors.white,
          surface: Colors.white,
          onSurface: navy,
          outline: Color(0xFFCBD1DC),
          outlineVariant: Color(0xFFE5E8EF),
        ),
        scaffoldBackgroundColor: Colors.white,
        textTheme: const TextTheme(
          headlineMedium: TextStyle(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
      ),
      home: FutureBuilder<void>(
        future: _initialization,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _AuthInitializationError(
              message: snapshot.error is AuthApiException
                  ? snapshot.error.toString()
                  : 'Could not load saved sign-in information.',
              onRetry: () => setState(
                () => _initialization = _authController.initialize(),
              ),
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return AnimatedBuilder(
            animation: _authController,
            builder: (context, _) {
              if (!_authController.isAuthenticated) {
                return SignInPage(authController: _authController);
              }
              return HomeDashboard(
                healthRepository: widget.healthRepository,
                mediaApiService: widget.mediaApiService,
                mediaPicker: widget.mediaPicker,
                cameraImagePicker: widget.cameraImagePicker,
                authController: _authController,
              );
            },
          );
        },
      ),
    );
  }
}

class _AuthInitializationError extends StatelessWidget {
  const _AuthInitializationError({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline_rounded, size: 44),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        ),
      ),
    );
  }
}

class HomeDashboard extends StatefulWidget {
  const HomeDashboard({
    super.key,
    this.healthRepository,
    this.mediaApiService,
    this.mediaPicker,
    this.cameraImagePicker,
    this.authController,
  });

  final HomeRepository? healthRepository;
  final MediaApiService? mediaApiService;
  final MediaPicker? mediaPicker;
  final CameraImagePicker? cameraImagePicker;
  final AuthController? authController;

  @override
  State<HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends State<HomeDashboard> {
  final _galleryKey = GlobalKey<GalleryPageState>();
  final _recentMediaKey = GlobalKey<RecentMediaState>();
  final _profileKey = GlobalKey<_ProfilePageState>();
  int _selectedIndex = 0;
  bool _isCapturingPhoto = false;
  double _cameraUploadProgress = 0;
  late final HomeRepository _healthRepository;
  late final MediaApiService _mediaApiService;
  late Future<BackendHealth> _healthFuture;

  @override
  void initState() {
    super.initState();
    _healthRepository =
        widget.healthRepository ??
        ApiHomeRepository(HomeApiService(dio: widget.authController?.dio));
    _mediaApiService =
        widget.mediaApiService ??
        MediaApiService(dio: widget.authController?.dio);
    _healthFuture = _healthRepository.getHealth();
  }

  void _showMessage(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        action: action,
      ),
    );
  }

  Future<XFile?> _pickCameraImage() =>
      ImagePicker().pickImage(source: ImageSource.camera);

  Future<void> _captureAndUploadPhoto() async {
    if (_isCapturingPhoto) return;
    setState(() {
      _isCapturingPhoto = true;
      _cameraUploadProgress = 0;
    });
    try {
      final photo = await (widget.cameraImagePicker ?? _pickCameraImage)();
      if (!mounted) return;
      if (photo == null) {
        _showMessage('Camera capture cancelled.');
        return;
      }
      await _uploadCapturedPhoto(photo);
    } on PlatformException catch (error) {
      if (!mounted) return;
      _showMessage(_cameraErrorMessage(error));
    } on UnsupportedError {
      if (!mounted) return;
      _showMessage('Camera capture is not supported on this device.');
    } finally {
      if (mounted) setState(() => _isCapturingPhoto = false);
    }
  }

  Future<void> _uploadCapturedPhoto(XFile photo) async {
    setState(() {
      _isCapturingPhoto = true;
      _cameraUploadProgress = 0;
    });
    try {
      await _mediaApiService.uploadCapturedPhoto(
        photo,
        onSendProgress: (sent, total) {
          if (!mounted) return;
          setState(() {
            _cameraUploadProgress = total > 0
                ? (sent / total).clamp(0, 1).toDouble()
                : 0;
          });
        },
      );
      if (!mounted) return;
      _refreshAfterUpload();
      _showMessage('Captured photo uploaded.');
    } on MediaApiException catch (error) {
      if (!mounted) return;
      _showMessage(
        'Photo captured, but upload failed: ${error.message}',
        action: SnackBarAction(
          label: 'Retry',
          onPressed: () => _uploadCapturedPhoto(photo),
        ),
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      _showMessage('Could not read the captured photo: ${error.message}');
    } finally {
      if (mounted) setState(() => _isCapturingPhoto = false);
    }
  }

  String _cameraErrorMessage(PlatformException error) {
    final code = error.code.toLowerCase();
    if (code.contains('permission') || code.contains('denied')) {
      return 'Camera permission was denied. Allow camera access and try again.';
    }
    return 'Could not open the camera: ${error.message ?? error.code}';
  }

  void _openNotifications() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => const NotificationsPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _selectedIndex,
          children: [
            FutureBuilder<BackendHealth>(
              future: _healthFuture,
              builder: (context, snapshot) => _buildHomePage(
                context,
                health: snapshot.data,
                isLoading: snapshot.connectionState == ConnectionState.waiting,
                error: snapshot.error,
              ),
            ),
            GalleryPage(key: _galleryKey, mediaApiService: _mediaApiService),
            AlbumsPage(mediaApiService: _mediaApiService),
            _ProfilePage(
              key: _profileKey,
              authController: widget.authController,
              healthRepository: _healthRepository,
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openUpload,
        tooltip: 'Upload',
        child: const Icon(Icons.add_rounded),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
          if (index == 3) _profileKey.currentState?.refreshAccount();
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'Gallery',
          ),
          NavigationDestination(
            icon: Icon(Icons.collections_bookmark_outlined),
            selectedIcon: Icon(Icons.collections_bookmark_rounded),
            label: 'Albums',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  void _openUpload() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => UploadPage(
          mediaApiService: _mediaApiService,
          healthRepository: _healthRepository,
          mediaPicker: widget.mediaPicker,
          onUploadComplete: _refreshAfterUpload,
        ),
      ),
    );
  }

  void _refreshAfterUpload() {
    _galleryKey.currentState?.refresh();
    _recentMediaKey.currentState?.refresh();
  }

  void _retryHealth() {
    setState(() {
      _healthFuture = _healthRepository.getHealth();
    });
  }

  Widget _buildHomePage(
    BuildContext context, {
    required BackendHealth? health,
    required bool isLoading,
    required Object? error,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TogetherCloud',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Your shared cloud storage',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _openNotifications,
                  icon: const Icon(Icons.notifications_none_rounded),
                  tooltip: 'Notifications',
                ),
                const SizedBox(width: 4),
                CircleAvatar(
                  radius: 19,
                  backgroundColor: colorScheme.secondary,
                  child: const Icon(
                    Icons.person_outline_rounded,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Good morning',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 18),
                _StorageCard(
                  health: health,
                  isLoading: isLoading,
                  error: error,
                  onRetry: _retryHealth,
                ),
                const SizedBox(height: 24),
                Text(
                  'Quick actions',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.upload_rounded,
                        label: 'Upload',
                        onTap: _openUpload,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.photo_camera_outlined,
                        label: 'Camera',
                        isLoading: _isCapturingPhoto,
                        progress: _cameraUploadProgress,
                        onTap: _captureAndUploadPhoto,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.create_new_folder_outlined,
                        label: 'New album',
                        onTap: () => setState(() => _selectedIndex = 2),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Recent',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _selectedIndex = 1),
                      child: const Text('View all'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: RecentMedia(
            key: _recentMediaKey,
            mediaApiService: _mediaApiService,
          ),
        ),
      ],
    );
  }
}

class _ProfilePage extends StatefulWidget {
  const _ProfilePage({
    super.key,
    required this.authController,
    required this.healthRepository,
  });

  final AuthController? authController;
  final HomeRepository healthRepository;

  @override
  State<_ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<_ProfilePage> {
  AuthUser? _account;
  String? _accountError;
  bool _isLoadingAccount = false;
  bool _isLoggingOut = false;

  Future<AuthUser?> refreshAccount() async {
    final controller = widget.authController;
    if (controller == null) {
      setState(() {
        _account = null;
        _accountError = 'No authenticated account is available.';
      });
      return null;
    }

    setState(() {
      _account = null;
      _accountError = null;
      _isLoadingAccount = true;
    });
    try {
      final account = await AuthApiService(
        dio: controller.dio,
      ).getCurrentUser();
      if (!mounted) return null;
      setState(() => _account = account);
      return account;
    } on AuthApiException catch (error) {
      if (!mounted) return null;
      setState(() => _accountError = error.message);
      return null;
    } finally {
      if (mounted) setState(() => _isLoadingAccount = false);
    }
  }

  Future<void> _showAccountDetails() async {
    final account = await refreshAccount();
    if (!mounted) return;
    if (account == null) {
      final message = _accountError ?? 'Could not load account information.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Account details'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Email'),
            SelectableText(account.email),
            const SizedBox(height: 12),
            const Text('Account ID'),
            SelectableText(account.id),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _showStorageDetails() async {
    var statusFuture = widget.healthRepository.getHealth();
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Server storage'),
          content: FutureBuilder<BackendHealth>(
            future: statusFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox(
                  height: 64,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return Text(
                  snapshot.error is HomeApiException
                      ? snapshot.error.toString()
                      : 'Unable to load server storage information.',
                );
              }
              final health = snapshot.data;
              if (health == null) {
                return const Text('The server returned no storage information.');
              }
              return Text(
                '${_formatAvailableBytes(health.availableBytes)} available\n'
                'Database: ${health.databaseStatus}\n'
                'Storage: ${health.storageStatus}',
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => setDialogState(
                () => statusFuture = widget.healthRepository.getHealth(),
              ),
              child: const Text('Retry'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatAvailableBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    const units = ['KB', 'MB', 'GB', 'TB', 'PB'];
    var value = bytes.toDouble();
    var unitIndex = -1;
    while (value >= 1024 && unitIndex < units.length - 1) {
      value /= 1024;
      unitIndex++;
    }
    return '${value.toStringAsFixed(1)} ${units[unitIndex]}';
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You will need your account password to sign in again.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || widget.authController == null) return;

    setState(() => _isLoggingOut = true);
    try {
      await widget.authController!.logout();
    } on AuthApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _isLoggingOut = false);
    }
  }

  void _openNotifications() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => const NotificationsPage(),
      ),
    );
  }

  void _openSettings() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (context) => const SettingsPage()),
    );
  }

  Future<void> _showHelp() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Help and support'),
        content: const Text(
          'TogetherCloud access is limited to the two locally provisioned '
          'accounts. If the server is unavailable, start the FastAPI backend '
          'and check the configured server address in Settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return _PageScaffold(
      title: 'Profile',
      subtitle: 'Manage your account',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          const SizedBox(height: 12),
          CircleAvatar(
            radius: 42,
            backgroundColor: colorScheme.secondary,
            child: const Icon(
              Icons.person_outline_rounded,
              color: Colors.white,
              size: 38,
            ),
          ),
          const SizedBox(height: 14),
          if (_isLoadingAccount)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(8),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_account != null)
            Text(
              _account!.email,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            )
          else
            Column(
              children: [
                Text(
                  _accountError ?? 'Account information has not been loaded.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                TextButton(
                  onPressed: refreshAccount,
                  child: const Text('Load account information'),
                ),
              ],
            ),
          const SizedBox(height: 4),
          Text(
            'You both share this gallery and its albums.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 28),
          _ProfileOption(
            icon: Icons.person_outline_rounded,
            title: 'Account details',
            isLoading: _isLoadingAccount,
            onTap: _isLoadingAccount ? null : _showAccountDetails,
          ),
          _ProfileOption(
            icon: Icons.cloud_outlined,
            title: 'Server storage',
            onTap: _showStorageDetails,
          ),
          _ProfileOption(
            icon: Icons.notifications_none_rounded,
            title: 'Notifications',
            onTap: _openNotifications,
          ),
          _ProfileOption(
            icon: Icons.settings_outlined,
            title: 'Settings',
            onTap: _openSettings,
          ),
          _ProfileOption(
            icon: Icons.help_outline_rounded,
            title: 'Help and support',
            onTap: _showHelp,
          ),
          if (widget.authController != null) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _isLoggingOut ? null : _confirmSignOut,
              icon: _isLoggingOut
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout_rounded),
              label: Text(_isLoggingOut ? 'Signing out…' : 'Sign out'),
            ),
          ],
        ],
      ),
    );
  }
}

class _PageScaffold extends StatelessWidget {
  const _PageScaffold({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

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
              Text(title, style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

class _ProfileOption extends StatelessWidget {
  const _ProfileOption({
    required this.icon,
    required this.title,
    required this.onTap,
    this.isLoading = false,
  });

  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(title),
      trailing: isLoading
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}

class _StorageCard extends StatelessWidget {
  const _StorageCard({
    required this.health,
    required this.isLoading,
    required this.error,
    required this.onRetry,
  });

  final BackendHealth? health;
  final bool isLoading;
  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.primary,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Cloud storage',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: colorScheme.onPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(Icons.cloud_outlined, color: colorScheme.onPrimary),
            ],
          ),
          const SizedBox(height: 14),
          if (isLoading) ...[
            Text(
              'Checking server storage…',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: colorScheme.onPrimary),
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              minHeight: 6,
              backgroundColor: colorScheme.onPrimary.withValues(alpha: 0.2),
              valueColor: AlwaysStoppedAnimation<Color>(colorScheme.onPrimary),
            ),
          ] else if (error != null) ...[
            Text(
              'Storage information unavailable',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: colorScheme.onPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              error is HomeApiException
                  ? error.toString()
                  : 'Unable to load server storage information.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colorScheme.onPrimary),
            ),
            TextButton.icon(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: colorScheme.onPrimary,
              ),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ] else if (health != null) ...[
            Text(
              _formatAvailableBytes(health!.availableBytes),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: colorScheme.onPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'available on your server',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colorScheme.onPrimary),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 16,
                  color: colorScheme.onPrimary,
                ),
                const SizedBox(width: 6),
                Text(
                  'Server, database and storage connected',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onPrimary,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _formatAvailableBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';

    const units = ['KB', 'MB', 'GB', 'TB', 'PB'];
    var value = bytes.toDouble();
    var unitIndex = -1;
    while (value >= 1024 && unitIndex < units.length - 1) {
      value /= 1024;
      unitIndex++;
    }
    return '${value.toStringAsFixed(1)} ${units[unitIndex]}';
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isLoading = false,
    this.progress = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isLoading;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: isLoading ? null : onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          height: 96,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading)
                SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    value: progress > 0 ? progress : null,
                  ),
                )
              else
                Icon(icon, color: colorScheme.primary),
              const SizedBox(height: 8),
              Text(
                isLoading
                    ? progress > 0
                        ? 'Uploading ${(progress * 100).round()}%'
                        : 'Opening camera…'
                    : label,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
