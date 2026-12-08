import 'package:chino/features/home/data/backend_health.dart';
import 'package:chino/features/home/data/home_repository.dart';
import 'package:chino/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
  testWidgets('Home dashboard renders live storage and empty recent media', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MyApp(healthRepository: _FakeHomeRepository()),
    );
    await tester.pumpAndSettle();

    expect(find.text('TogetherCloud'), findsOneWidget);
    expect(find.text('Good morning'), findsOneWidget);
    expect(find.text('Cloud storage'), findsOneWidget);
    expect(find.text('2.0 GB'), findsOneWidget);
    expect(find.text('12.8 GB'), findsNothing);
    expect(find.text('Quick actions'), findsOneWidget);
    expect(find.text('Recent'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('No recent media'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('No recent media'), findsOneWidget);
  });

  testWidgets('Gallery, Albums, and Profile open without a popup', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MyApp(healthRepository: _FakeHomeRepository()),
    );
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
    expect(find.text('Your account'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Central upload button opens the upload screen and returns', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MyApp(healthRepository: _FakeHomeRepository()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Upload'), findsOneWidget);

    await tester.tap(find.byTooltip('Upload'));
    await tester.pumpAndSettle();
    expect(find.text('Upload to your own storage'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('Manage your account'), findsOneWidget);
  });

  testWidgets('App uses the requested navy, white, and hot pink palette', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MyApp(healthRepository: _FakeHomeRepository()),
    );
    await tester.pumpAndSettle();

    final theme = Theme.of(tester.element(find.byType(HomeDashboard)));
    expect(theme.colorScheme.primary, const Color(0xFFFF2D7A));
    expect(theme.colorScheme.secondary, const Color(0xFF14213D));
    expect(theme.scaffoldBackgroundColor, Colors.white);
  });
}
