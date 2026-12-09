import 'package:chino/features/gallery/data/media_api_service.dart';
import 'package:chino/features/gallery/data/album.dart';
import 'package:chino/features/gallery/data/media_item.dart';
import 'package:chino/features/gallery/presentation/media_viewer_page.dart';
import 'package:chino/features/auth/data/auth_controller.dart';
import 'package:chino/features/home/data/backend_health.dart';
import 'package:chino/features/home/data/home_repository.dart';
import 'package:chino/main.dart';
import 'package:chino/features/upload/presentation/upload_page.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

class _FakeHomeRepository implements HomeRepository {
  const _FakeHomeRepository();

  @override
  Future<BackendHealth> getHealth() async => const BackendHealth(
    availableBytes: 2 * 1024 * 1024 * 1024,
    databaseStatus: 'ok',
    storageStatus: 'ok',
    status: 'ok',
  );
}

void main() {
  testWidgets('Home dashboard renders live storage and empty recent media', (WidgetTester tester) async {
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    expect(find.text('TogetherCloud'), findsOneWidget);
    expect(find.text('Good morning'), findsOneWidget);
    expect(find.text('Cloud storage'), findsOneWidget);
    expect(find.text('2.0 GB'), findsOneWidget);
    expect(find.text('12.8 GB'), findsNothing);
    expect(find.text('Quick actions'), findsOneWidget);
    expect(find.text('Recent'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('No recent media'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('No recent media'), findsOneWidget);
  });

  testWidgets('Recent media cards fit without a layout overflow', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final mediaApi = _FakeMediaApiService()
      ..items.add(_mediaItem(id: '1'.padLeft(32, '0'), filename: 'a-long-photo-filename.jpg'));

    await tester.pumpWidget(_testApp(mediaApiService: mediaApi));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('a-long-photo-filename.jpg'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('The sign-in screen does not expose public account registration', (WidgetTester tester) async {
    await tester.pumpWidget(_testApp(authController: _FakeAuthController(isAuthenticated: false)));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to TogetherCloud'), findsOneWidget);
    expect(find.textContaining('Create an account'), findsNothing);
    await tester.enterText(find.byType(TextFormField).first, 'new@example.com');
    await tester.enterText(find.byType(TextFormField).last, 'a-strong-password-123');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Good morning'), findsOneWidget);
  });

  testWidgets('Gallery, Albums, and Profile open without a popup', (WidgetTester tester) async {
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.grid_view_outlined));
    await tester.pumpAndSettle();
    expect(find.text('No media yet'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);

    await tester.tap(find.byIcon(Icons.collections_bookmark_outlined));
    await tester.pumpAndSettle();
    expect(find.text('No albums yet'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);

    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Manage your account'), findsOneWidget);
    expect(find.text('first@example.com'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Profile actions load real account and settings information', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? copiedAddress;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData' && call.arguments is Map) {
        copiedAddress = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Profile')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Account details'));
    await tester.pumpAndSettle();
    expect(find.text('account-id'), findsOneWidget);
    expect(find.text('first@example.com'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Server storage'));
    await tester.pumpAndSettle();
    expect(find.text('Database'), findsOneWidget);
    expect(find.text('Local media storage'), findsOneWidget);
    expect(find.text('ok'), findsNWidgets(2));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('No notifications yet'), findsOneWidget);
    expect(find.text('TogetherCloud notifications are not available yet.'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Settings'), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Server address'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy server address'));
    await tester.pumpAndSettle();
    expect(find.text('Server address copied.'), findsOneWidget);
    expect(copiedAddress, isNotNull);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Help and support'), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Help and support'));
    await tester.pumpAndSettle();
    expect(find.text('Help and support'), findsOneWidget);
    expect(
      find.text(
        'TogetherCloud access is limited to the two locally '
        'provisioned accounts. If the server is unavailable, start the FastAPI '
        'backend and check the configured server address in Settings.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Profile sign out requires confirmation and returns to sign in', (WidgetTester tester) async {
    final authController = _FakeAuthController();
    await tester.pumpWidget(_testApp(authController: authController));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Profile')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Sign out'), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();

    expect(authController.isAuthenticated, isFalse);
    expect(find.text('Sign in to TogetherCloud'), findsOneWidget);
  });

  testWidgets('Home notification bell opens the truthful empty state', (WidgetTester tester) async {
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('No notifications yet'), findsOneWidget);
    expect(find.textContaining('not available yet'), findsOneWidget);
  });

  testWidgets('Albums can be created, renamed, and filled with shared media', (WidgetTester tester) async {
    final mediaApi = _FakeMediaApiService()
      ..items.addAll([
        _mediaItem(id: '4'.padLeft(32, '0'), filename: 'photo-one.jpg'),
        _mediaItem(id: '5'.padLeft(32, '0'), filename: 'photo-two.jpg'),
      ]);
    await tester.pumpWidget(_testApp(mediaApiService: mediaApi));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.collections_bookmark_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Create album'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Weekend');
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.pumpAndSettle();
    expect(find.text('Create album'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Weekend'), findsOneWidget);

    await tester.tap(find.text('Weekend'));
    await tester.pumpAndSettle();
    expect(find.text('This album is empty'), findsOneWidget);
    await tester.tap(find.byTooltip('Add or remove media'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('photo-one.jpg'));
    await tester.tap(find.text('photo-two.jpg'));
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.pumpAndSettle();
    expect(find.text('photo-one.jpg'), findsOneWidget);
    expect(find.text('photo-two.jpg'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Album actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Trip');
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.pumpAndSettle();
    expect(mediaApi.albums.single.name, 'Trip');
  });

  testWidgets('Home New album action opens the create form and saves an album', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final mediaApi = _FakeMediaApiService();
    await tester.pumpWidget(_testApp(mediaApiService: mediaApi));
    await tester.pumpAndSettle();

    await tester.tap(find.text('New album'));
    await tester.pumpAndSettle();
    expect(find.text('Create album'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'From Home');
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.pumpAndSettle();

    expect(mediaApi.albums.single.name, 'From Home');
    expect(find.byTooltip('Album actions'), findsOneWidget);
  });

  testWidgets('Central upload button opens the upload screen and returns', (WidgetTester tester) async {
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Upload'), findsOneWidget);

    await tester.tap(find.byTooltip('Upload'));
    await tester.pumpAndSettle();
    expect(find.text('Upload to your shared gallery'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('Manage your account'), findsOneWidget);
  });

  testWidgets('App uses the requested navy, white, and hot pink palette', (WidgetTester tester) async {
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    final theme = Theme.of(tester.element(find.byType(HomeDashboard)));
    expect(theme.colorScheme.primary, const Color(0xFFFF2D7A));
    expect(theme.colorScheme.secondary, const Color(0xFF14213D));
    expect(theme.scaffoldBackgroundColor, Colors.white);
  });

  testWidgets('Upload selects multiple files, retries failures, and refreshes Gallery', (WidgetTester tester) async {
    final mediaApi = _FakeMediaApiService(failuresRemaining: 1);
    await tester.pumpWidget(
      _testApp(
        mediaApiService: mediaApi,
        mediaPicker: () async => [_TestPlatformFile('first.mp4'), _TestPlatformFile('second.mp4')],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Upload'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select photos and videos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upload selected files'));
    await tester.pumpAndSettle();

    expect(find.text('Server unavailable for this test.'), findsOneWidget);
    expect(mediaApi.uploadedFilenames, ['second.mp4']);
    await tester.tap(find.byTooltip('Retry upload'));
    await tester.pumpAndSettle();
    expect(mediaApi.uploadedFilenames, ['second.mp4', 'first.mp4']);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.grid_view_outlined));
    await tester.pumpAndSettle();
    expect(find.text('first.mp4'), findsOneWidget);
    expect(find.text('second.mp4'), findsOneWidget);
  });

  testWidgets('Camera action captures and uploads a photo directly', (WidgetTester tester) async {
    final mediaApi = _FakeMediaApiService();
    await tester.pumpWidget(_testApp(mediaApiService: mediaApi, cameraImagePicker: () async => XFile('camera.jpg')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Camera'));
    await tester.pumpAndSettle();

    expect(mediaApi.capturedPhotoNames, ['camera.jpg']);
    expect(find.text('Captured photo uploaded.'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.grid_view_outlined));
    await tester.pumpAndSettle();
    expect(find.text('camera.jpg'), findsOneWidget);
  });

  testWidgets('Camera permission errors are explained to the user', (WidgetTester tester) async {
    await tester.pumpWidget(
      _testApp(
        cameraImagePicker: () async =>
            throw PlatformException(code: 'camera_access_denied', message: 'Camera permission denied'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Camera'));
    await tester.pumpAndSettle();
    expect(find.text('Camera permission was denied. Allow camera access and try again.'), findsOneWidget);
  });

  testWidgets('Gallery lazily loads another media page', (WidgetTester tester) async {
    final mediaApi = _FakeMediaApiService();
    mediaApi.items.addAll(
      List.generate(31, (index) => _mediaItem(id: index.toString().padLeft(32, '0'), filename: 'photo-$index.jpg')),
    );
    await tester.pumpWidget(_testApp(mediaApiService: mediaApi));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.grid_view_outlined));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).last, const Offset(0, -1800));
    await tester.pumpAndSettle();

    expect(mediaApi.requestedOffsets, contains(30));
    await tester.scrollUntilVisible(find.text('photo-30.jpg'), 300, scrollable: find.byType(Scrollable).last);
    expect(find.text('photo-30.jpg'), findsOneWidget);
  });

  testWidgets('Gallery requires confirmation before deleting media', (WidgetTester tester) async {
    final mediaApi = _FakeMediaApiService()
      ..items.add(_mediaItem(id: '1'.padLeft(32, '0'), filename: 'keep-or-delete.png'));
    await tester.pumpWidget(_testApp(mediaApiService: mediaApi));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.grid_view_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Media actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(find.text('Delete media?'), findsOneWidget);
    expect(find.text('keep-or-delete.png'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(mediaApi.deletedIds, ['1'.padLeft(32, '0')]);
    expect(find.text('No media yet'), findsOneWidget);
  });

  testWidgets('Gallery can download the original file', (WidgetTester tester) async {
    final mediaApi = _FakeMediaApiService()..items.add(_mediaItem(id: '3'.padLeft(32, '0'), filename: 'original.png'));
    await tester.pumpWidget(_testApp(mediaApiService: mediaApi));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.grid_view_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Media actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Download original'));
    await tester.pumpAndSettle();

    expect(mediaApi.downloadedIds, ['3'.padLeft(32, '0')]);
    expect(find.text('Saved original.png'), findsOneWidget);
  });

  testWidgets('Tapping a photo opens the authenticated full-screen viewer', (WidgetTester tester) async {
    final mediaApi = _FakeMediaApiService()
      ..dio.options.headers['Authorization'] = 'Bearer test-token'
      ..items.addAll([
        _mediaItem(id: '2'.padLeft(32, '0'), filename: 'photo.jpg'),
        _mediaItem(id: '3'.padLeft(32, '0'), filename: 'next-photo.jpg'),
      ]);
    await tester.pumpWidget(_testApp(mediaApiService: mediaApi));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.grid_view_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('photo.jpg'));
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.text('1/2'), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image).last);
    final networkImage = image.image as NetworkImage;
    expect(networkImage.headers?['Authorization'], 'Bearer test-token');

    await tester.drag(
      find.descendant(of: find.byType(MediaViewerPage), matching: find.byType(PageView)),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('next-photo.jpg'), findsOneWidget);
    expect(find.text('2/2'), findsOneWidget);

    final viewerFinder = find.byType(InteractiveViewer).first;
    final center = tester.getCenter(viewerFinder);
    final firstTouch = await tester.startGesture(center - const Offset(24, 0), pointer: 1);
    final secondTouch = await tester.startGesture(center + const Offset(24, 0), pointer: 2);
    await firstTouch.moveTo(center - const Offset(72, 0));
    await secondTouch.moveTo(center + const Offset(72, 0));
    await tester.pump();
    final viewer = tester.widget<InteractiveViewer>(viewerFinder);
    expect(viewer.transformationController!.value.getMaxScaleOnAxis(), greaterThan(1));
    await firstTouch.up();
    await secondTouch.up();
  });
}

MediaItem _mediaItem({required String id, required String filename}) => MediaItem(
  id: id,
  filename: filename,
  mediaType: 'image',
  contentType: 'image/jpeg',
  sizeBytes: 120,
  createdAt: DateTime.utc(2025),
);

Widget _testApp({
  MediaApiService? mediaApiService,
  MediaPicker? mediaPicker,
  CameraImagePicker? cameraImagePicker,
  AuthController? authController,
}) {
  return MyApp(
    healthRepository: const _FakeHomeRepository(),
    mediaApiService: mediaApiService ?? _FakeMediaApiService(),
    mediaPicker: mediaPicker,
    cameraImagePicker: cameraImagePicker,
    authController: authController ?? _FakeAuthController(),
  );
}

class _FakeAuthController extends ChangeNotifier implements AuthController {
  _FakeAuthController({this.isAuthenticated = true}) {
    dio.httpClientAdapter = _AuthAdapter();
    if (isAuthenticated) {
      email = 'cached@example.com';
      dio.options.headers['Authorization'] = 'Bearer test-token';
    }
  }

  @override
  final Dio dio = Dio(BaseOptions(baseUrl: 'http://test.local'));

  @override
  bool isAuthenticated;

  @override
  String? email;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> login(String email, String password) async {
    this.email = email;
    isAuthenticated = true;
    dio.options.headers['Authorization'] = 'Bearer test-token';
    notifyListeners();
  }

  @override
  Future<void> logout() async {
    isAuthenticated = false;
    notifyListeners();
  }
}

class _AuthAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    expect(options.method, 'GET');
    expect(options.path, '/auth/me');
    expect(options.headers['Authorization'], 'Bearer test-token');
    return ResponseBody.fromString(
      '{"id":"account-id","email":"first@example.com"}',
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FakeMediaApiService extends MediaApiService {
  factory _FakeMediaApiService({int failuresRemaining = 0}) {
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local'));
    return _FakeMediaApiService._(dio, failuresRemaining);
  }

  _FakeMediaApiService._(this.dio, this.failuresRemaining) : super(dio: dio);

  final Dio dio;
  int failuresRemaining;
  final List<String> uploadedFilenames = [];
  final List<int> requestedOffsets = [];
  final List<String> deletedIds = [];
  final List<String> downloadedIds = [];
  final List<String> capturedPhotoNames = [];
  final List<MediaItem> items = [];
  final List<Album> albums = [];
  final Map<String, List<MediaItem>> albumMedia = {};

  @override
  Future<List<MediaItem>> getMedia({int limit = 30, int offset = 0}) async {
    requestedOffsets.add(offset);
    return List.of(items.skip(offset).take(limit));
  }

  @override
  Future<List<Album>> getAlbums() async => List.of(albums);

  @override
  Future<Album> createAlbum(String name) async {
    final now = DateTime.utc(2025);
    final album = Album(
      id: (albums.length + 1).toString().padLeft(32, '0'),
      name: name,
      mediaCount: 0,
      createdAt: now,
      updatedAt: now,
    );
    albums.add(album);
    return album;
  }

  @override
  Future<Album> renameAlbum(String albumId, String name) async {
    final index = albums.indexWhere((album) => album.id == albumId);
    final album = albums[index];
    final renamed = Album(
      id: album.id,
      name: name,
      mediaCount: album.mediaCount,
      createdAt: album.createdAt,
      updatedAt: DateTime.utc(2025, 1, 2),
    );
    albums[index] = renamed;
    return renamed;
  }

  @override
  Future<List<MediaItem>> getAlbumMedia(String albumId) async => List.of(albumMedia[albumId] ?? const []);

  @override
  Future<void> addMediaToAlbum(String albumId, String mediaId) async {
    final item = items.firstWhere((media) => media.id == mediaId);
    albumMedia.putIfAbsent(albumId, () => []).add(item);
  }

  @override
  Future<void> removeMediaFromAlbum(String albumId, String mediaId) async {
    albumMedia[albumId]?.removeWhere((item) => item.id == mediaId);
  }

  @override
  Future<void> reorderAlbumMedia(String albumId, List<String> mediaIds) async {
    final mediaById = {for (final item in albumMedia[albumId] ?? const <MediaItem>[]) item.id: item};
    albumMedia[albumId] = mediaIds.map((id) => mediaById[id]!).toList();
  }

  @override
  Future<void> deleteMedia(String mediaId) async {
    deletedIds.add(mediaId);
    items.removeWhere((item) => item.id == mediaId);
  }

  @override
  Future<Uri?> downloadMedia(MediaItem item) async {
    downloadedIds.add(item.id);
    return Uri.file(item.filename);
  }

  @override
  Future<MediaItem> uploadFile(PlatformFile file, {ProgressCallback? onSendProgress}) async {
    if (failuresRemaining > 0) {
      failuresRemaining--;
      throw const MediaApiException('Server unavailable for this test.');
    }

    onSendProgress?.call(12, 12);
    final filename = file.name;
    uploadedFilenames.add(filename);
    final item = MediaItem(
      id: uploadedFilenames.length.toString().padLeft(32, '0'),
      filename: filename,
      mediaType: 'video',
      contentType: 'video/mp4',
      sizeBytes: 12,
      createdAt: DateTime.utc(2025),
    );
    items.add(item);
    return item;
  }

  @override
  Future<MediaItem> uploadCapturedPhoto(XFile file, {ProgressCallback? onSendProgress}) async {
    capturedPhotoNames.add(file.name);
    onSendProgress?.call(12, 12);
    final item = MediaItem(
      id: capturedPhotoNames.length.toString().padLeft(32, '0'),
      filename: file.name,
      mediaType: 'image',
      contentType: 'image/jpeg',
      sizeBytes: 12,
      createdAt: DateTime.utc(2025),
    );
    items.add(item);
    return item;
  }
}

base class _TestPlatformFile extends PlatformFile {
  _TestPlatformFile(String name) : _name = name;

  final String _name;

  @override
  String get name => _name;

  @override
  Uri get uri => Uri.file(_name);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
