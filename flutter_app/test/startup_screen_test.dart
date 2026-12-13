import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/main.dart';
import 'package:flutter_app/models/article_draft.dart';
import 'package:flutter_app/models/article_template.dart';
import 'package:flutter_app/models/trash_retention.dart';
import 'package:flutter_app/screens/startup_screen.dart';
import 'package:flutter_app/storage/app_preferences.dart';
import 'package:flutter_app/storage/appearance_preferences.dart';
import 'package:flutter_app/storage/article_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _migrationChannel = MethodChannel('kijisekkei/legacy_ios_migration');

class _StartupDatabase extends ArticleDatabase {
  _StartupDatabase() : super(NativeDatabase.memory());

  var draftLoad = Completer<List<ArticleDraft>>();
  Completer<TrashCleanupResult>? pendingCleanup;
  int cleanupCalls = 0;
  int trashCleanupCalls = 0;
  bool migrated = false;

  @override
  Future<TrashCleanupResult> removeExpiredTrash({
    DateTime? now,
    bool refreshIfNewer = false,
  }) {
    if (refreshIfNewer) {
      trashCleanupCalls++;
    } else {
      cleanupCalls++;
    }
    return pendingCleanup?.future ??
        Future.value((
          deletedCount: 0,
          retention: TrashRetention(now ?? trashClock.now()),
        ));
  }

  @override
  Future<List<ArticleDraft>> listDrafts(DraftStatus status) =>
      status == DraftStatus.active ? draftLoad.future : Future.value([]);

  @override
  Future<bool> hasCompletedLegacyIosMigration() async => migrated;

  @override
  Future<bool> importLegacyIosData(
    List<ArticleDraft> sourceDrafts,
    List<ArticleTemplate> sourceTemplates,
  ) async {
    migrated = true;
    return true;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final previous = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
  });

  for (final brightness in Brightness.values) {
    testWidgets('shows the startup design in $brightness', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue =
          brightness == Brightness.dark ? Brightness.light : Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.binding.setSurfaceSize(const Size(560, 240));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = _StartupDatabase();
      addTearDown(database.close);
      final store = AppPreferences();
      final saved = brightness == Brightness.dark
          ? AppearanceMode.dark
          : AppearanceMode.light;
      await AppearancePreferences(preferences: store).save(saved);
      await tester.pumpWidget(
        await MyApp.restore(database: database, preferences: store),
      );
      expect(
        Theme.of(tester.element(find.byType(StartupScreen))).brightness,
        brightness,
      );

      final expectedColor = brightness == Brightness.dark
          ? const Color(0xFF30D158)
          : const Color(0xFF34C759);
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        expectedColor,
      );
      final logo = find.byType(Image);
      expect(tester.getSize(logo), const Size(120, 120));
      expect(
        tester.widget<Image>(logo).image,
        isA<AssetImage>().having(
          (image) => image.assetName,
          'assetName',
          'assets/startup_logo.png',
        ),
      );
      expect(
        tester.widget<ClipRRect>(find.byType(ClipRRect)).borderRadius,
        BorderRadius.circular(24),
      );
      final title = find.text('記事設計');
      final titleStyle = tester.widget<Text>(title).style!;
      expect(titleStyle.fontSize, 34);
      expect(titleStyle.fontWeight, FontWeight.bold);
      expect(titleStyle.color, const Color(0xFF103D20));
      final contrast =
          (expectedColor.computeLuminance() + 0.05) /
          (titleStyle.color!.computeLuminance() + 0.05);
      expect(contrast, greaterThanOrEqualTo(4.5));
      expect(tester.getTopLeft(title).dy - tester.getBottomLeft(logo).dy, 24);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'measures 500 ms from first rasterization even when data is ready',
    (tester) async {
      final database = _StartupDatabase();
      addTearDown(database.close);
      final firstFrame = Completer<void>();
      database.draftLoad.complete([]);
      await tester.pumpWidget(
        MyApp(database: database, firstFrameRasterized: firstFrame.future),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(StartupScreen), findsOneWidget);

      firstFrame.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 499));
      expect(find.byType(StartupScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byType(StartupScreen), findsNothing);
      expect(find.text('まだ記事がありません'), findsOneWidget);
    },
  );

  testWidgets('does not wait again when the initial read takes over 500 ms', (
    tester,
  ) async {
    final database = _StartupDatabase();
    addTearDown(database.close);
    await tester.pumpWidget(MyApp(database: database));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byType(StartupScreen), findsOneWidget);
    database.draftLoad.complete([]);
    await tester.idle();
    await tester.pump();
    expect(find.byType(StartupScreen), findsNothing);
    expect(find.text('まだ記事がありません'), findsOneWidget);
  });

  testWidgets(
    'shows a first read error after 500 ms and retries without startup',
    (tester) async {
      final database = _StartupDatabase();
      addTearDown(database.close);
      await tester.pumpWidget(MyApp(database: database));
      database.draftLoad.completeError(StateError('test read failure'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 499));
      expect(find.byType(StartupScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byType(StartupScreen), findsNothing);
      expect(find.text('記事を読み込めませんでした。'), findsOneWidget);
      expect(database.cleanupCalls, 0);

      database.draftLoad = Completer<List<ArticleDraft>>();
      await tester.tap(find.text('再読み込み'));
      await tester.pump();
      expect(find.byType(StartupScreen), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      database.draftLoad.complete([]);
      await tester.pump();
      expect(find.text('まだ記事がありません'), findsOneWidget);
      expect(database.cleanupCalls, 1);

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpAndSettle();
      expect(database.cleanupCalls, 1);

      await tester.tap(find.byTooltip('メニュー'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ゴミ箱'));
      await tester.pumpAndSettle();
      expect(database.trashCleanupCalls, 1);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('まだ記事がありません'), findsOneWidget);
      expect(database.cleanupCalls, 1);
    },
  );

  testWidgets('disposes cleanly during the minimum display time', (
    tester,
  ) async {
    final database = _StartupDatabase();
    addTearDown(database.close);
    await tester.pumpWidget(MyApp(database: database));
    expect(find.byType(StartupScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    database.draftLoad.complete([]);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('starts cleanup after first display without waiting for it', (
    tester,
  ) async {
    final database = _StartupDatabase()
      ..pendingCleanup = Completer<TrashCleanupResult>();
    addTearDown(database.close);
    await tester.pumpWidget(MyApp(database: database));
    await tester.pump(const Duration(milliseconds: 500));
    expect(database.cleanupCalls, 0);
    database.draftLoad.complete([]);
    await tester.pump();
    await tester.pump();
    expect(find.text('まだ記事がありません'), findsOneWidget);
    expect(database.cleanupCalls, 1);

    database.pendingCleanup!.completeError(StateError('cleanup failed'));
    await tester.pump();
    expect(find.text('まだ記事がありません'), findsOneWidget);
    expect(database.cleanupCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('iOS never requests cleanup after migration or on next start', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final database = _StartupDatabase();
    addTearDown(database.close);
    var reads = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_migrationChannel, (call) async {
      reads++;
      return {
        'applicable': true,
        'version': 1,
        'outcome': 'empty',
        'drafts': [],
        'templates': [],
      };
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(_migrationChannel, null),
    );

    database.draftLoad.complete([]);
    for (var launch = 0; launch < 2; launch++) {
      await tester.pumpWidget(MyApp(database: database));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('まだ記事がありません'), findsOneWidget);
      expect(database.migrated, isTrue);
      expect(reads, 1);
      expect(database.cleanupCalls, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  for (final retry in [false, true]) {
    testWidgets('blocks normal use after migration failure (retry: $retry)', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final database = _StartupDatabase();
      addTearDown(database.close);

      final migration = Completer<Map<String, Object?>>();
      final secondAttempt = Completer<Map<String, Object?>>();
      final messenger = tester.binding.defaultBinaryMessenger;
      var attempts = 0;
      messenger.setMockMethodCallHandler(_migrationChannel, (call) {
        expect(call.method, 'read');
        attempts++;
        return attempts == 1 ? migration.future : secondAttempt.future;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(_migrationChannel, null),
      );

      await tester.pumpWidget(MyApp(database: database));
      expect(find.byType(StartupScreen), findsOneWidget);
      expect(find.bySemanticsLabel('旧版のデータを移行しています'), findsOneWidget);

      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .color,
        const Color(0xFF103D20),
      );
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pump();
      expect(attempts, 1);
      expect(database.cleanupCalls, 0);

      migration.completeError(PlatformException(code: 'test_failure'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(StartupScreen), findsNothing);
      expect(find.text('再試行'), findsOneWidget);
      expect(find.text('現在のデータで開く'), findsNothing);
      expect(find.text('データを引き継げませんでした'), findsOneWidget);
      expect(find.text('現在のデータを確認する'), findsOneWidget);
      expect(find.text('エラーの詳細を確認する'), findsOneWidget);
      expect(find.byTooltip('メニュー'), findsNothing);
      expect(find.text('まだ記事がありません'), findsNothing);
      expect(database.cleanupCalls, 0);

      if (!retry) {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(MyApp(database: database));
      } else {
        await tester.tap(find.text('再試行'));
      }
      await tester.pump();
      expect(attempts, 2);
      expect(find.byType(StartupScreen), findsOneWidget);
      expect(find.bySemanticsLabel('旧版のデータを移行しています'), findsOneWidget);
      expect(database.migrated, isFalse);
      secondAttempt.complete({
        'applicable': true,
        'version': 1,
        'outcome': 'empty',
        'drafts': [],
        'templates': [],
      });
      await tester.pump(const Duration(milliseconds: 500));
      expect(database.migrated, isTrue);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      database.draftLoad.complete([]);
      await tester.pump();
      expect(database.cleanupCalls, 0);
      expect(find.byType(StartupScreen), findsNothing);
      expect(find.text('まだ記事がありません'), findsOneWidget);
    });
  }
}
