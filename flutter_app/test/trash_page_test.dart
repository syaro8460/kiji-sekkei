import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_app/models/article_draft.dart';
import 'package:flutter_app/models/trash_retention.dart';
import 'package:flutter_app/screens/content_page_frame.dart';
import 'package:flutter_app/screens/trash_page.dart';
import 'package:flutter_app/storage/article_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _now = DateTime.utc(2026, 11, 29);
const _policy = 'ゴミ箱に移してから30日が経過した記事は、アプリの起動時またはゴミ箱を開いたときに完全に削除されます。';
const _disabled = 'ゴミ箱の記事の自動削除は停止中です。';

class _TrashDatabase extends ArticleDatabase {
  _TrashDatabase({TrashClock? clock})
    : super(
        NativeDatabase.memory(),
        trashClock: clock ?? TrashClock(wallNow: () => _now),
      );

  final articles = <ArticleDraft>[];
  int cleanupCalls = 0;
  bool failCleanup = false;
  bool failRead = false;
  bool loseRestore = false;
  DateTime? executedAt;

  @override
  Future<TrashCleanupResult> removeExpiredTrash({
    DateTime? now,
    bool refreshIfNewer = false,
  }) async {
    cleanupCalls++;
    if (trashClock.isHeld) throw const TrashClockChanged();
    if (failCleanup) throw StateError('cleanup failure');
    final retention = TrashRetention(executedAt ?? now ?? trashClock.now());
    final count = articles.length;
    articles.removeWhere(
      (article) => retention.remaining(article.deletedAt) == Duration.zero,
    );
    return (deletedCount: count - articles.length, retention: retention);
  }

  @override
  Future<List<ArticleDraft>> listDrafts(DraftStatus status) async {
    if (failRead) throw StateError('read failure');
    return articles.toList();
  }

  @override
  Future<int> restoreDraft(
    String id, {
    DateTime? now,
    ArticleDraft? expected,
  }) async {
    articles.removeWhere((article) => article.id == id);
    return loseRestore ? 0 : 1;
  }

  @override
  Future<bool> prepareTrashDeletion(
    TrashDeletionConfirmation confirmation,
  ) async => true;

  @override
  Future<int> deleteConfirmedTrash(
    TrashDeletionConfirmation confirmation,
  ) async {
    articles.removeWhere((article) => article.id == confirmation.draft.id);
    return 1;
  }
}

ArticleDraft _draft(int number, DateTime? deletedAt) => ArticleDraft(
  id: '00000000-0000-4000-8000-${number.toString().padLeft(12, '0')}',
  title: '記事 $number',
  articleType: 'ロングタイトルのカテゴリ',
  questions: [],
  status: DraftStatus.trashed,
  deletedAt: deletedAt,
);

Future<void> _open(
  WidgetTester tester,
  _TrashDatabase database, {
  Brightness brightness = Brightness.light,
  Size size = const Size(800, 600),
}) async {
  addTearDown(database.close);
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF365C51),
        brightness: brightness,
      ),
      home: TrashPage(database: database),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _select(WidgetTester tester, String option) async {
  await tester.tap(find.byTooltip('ゴミ箱の記事の操作').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(option));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('uses the executed cleanup timestamp for displayed deadlines', (
    tester,
  ) async {
    final database = _TrashDatabase()
      ..executedAt = _now.add(const Duration(microseconds: 1))
      ..articles.add(_draft(1, _now.subtract(const Duration(days: 29))));
    await _open(tester, database);
    expect(find.text('完全削除まで24時間未満'), findsOneWidget);
    expect(find.text('完全削除まであと1日'), findsNothing);
  });

  testWidgets(
    'cleanup removes expired articles and empty state explains policy',
    (tester) async {
      final database = _TrashDatabase()
        ..articles.add(_draft(1, _now.subtract(TrashRetention.duration)));
      await _open(tester, database);
      expect(database.cleanupCalls, 1);
      expect(find.text('記事 1'), findsNothing);
      expect(find.text('ゴミ箱は空です'), findsOneWidget);
      expect(find.text(_policy), findsOneWidget);
    },
  );

  testWidgets(
    'cleanup failure permits reading and retry, including read failure',
    (tester) async {
      final database = _TrashDatabase()
        ..failCleanup = true
        ..articles.add(_draft(1, _now.subtract(TrashRetention.duration)));
      await _open(tester, database);
      expect(find.text('期限切れの記事を削除できませんでした。'), findsOneWidget);
      expect(find.text('削除期限を過ぎています'), findsOneWidget);
      expect(find.text('記事 1'), findsOneWidget);

      database.failRead = true;
      await tester.tap(find.text('再読み込み'));
      await tester.pumpAndSettle();
      expect(find.text('ゴミ箱を読み込めませんでした。'), findsOneWidget);

      database.failCleanup = false;
      database.failRead = false;
      await tester.tap(find.text('再読み込み'));
      await tester.pumpAndSettle();
      expect(database.cleanupCalls, 3);
      expect(find.text('ゴミ箱は空です'), findsOneWidget);
    },
  );

  testWidgets(
    'ordinary restores and confirmed deletes refresh without a cleanup',
    (tester) async {
      final database = _TrashDatabase()
        ..loseRestore = true
        ..articles.addAll([_draft(1, _now), _draft(2, _now)]);
      await _open(tester, database);
      await _select(tester, '復元');
      expect(find.text('記事の状態が変わったため、操作できませんでした。'), findsOneWidget);
      expect(find.text('記事 1'), findsNothing);
      await _select(tester, '完全に削除');
      expect(find.text('記事を完全に削除しますか？'), findsOneWidget);
      await tester.tap(find.text('完全に削除'));
      await tester.pumpAndSettle();
      expect(find.text('ゴミ箱は空です'), findsOneWidget);
      expect(database.cleanupCalls, 1);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets('renders deadlines and contrast in $brightness', (
      tester,
    ) async {
      final database = _TrashDatabase()
        ..failCleanup = true
        ..articles.addAll([
          _draft(1, _now),
          _draft(2, _now.subtract(const Duration(days: 29))),
          _draft(3, _now.subtract(const Duration(days: 29, seconds: 1))),
          _draft(4, _now.subtract(TrashRetention.duration)),
          _draft(5, null),
          _draft(6, _now.add(const Duration(seconds: 1))),
        ]);
      await _open(
        tester,
        database,
        brightness: brightness,
        size: const Size(300, 850),
      );
      expect(find.text('完全削除まであと30日'), findsOneWidget);
      expect(find.text('完全削除まであと1日'), findsOneWidget);
      expect(find.text('削除期限を確認できません'), findsNWidgets(2));
      for (final label in ['完全削除まで24時間未満', '削除期限を過ぎています']) {
        final finder = find.text(label);
        final text = tester.widget<Text>(finder);
        final colors = Theme.of(tester.element(finder)).colorScheme;
        expect(text.style!.color, colors.error);
        final foreground = colors.error.computeLuminance() + 0.05;
        final background = colors.surface.computeLuminance() + 0.05;
        expect(
          max(foreground, background) / min(foreground, background),
          greaterThanOrEqualTo(4.5),
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'scrolls explanation in short landscape and centers wide content',
    (tester) async {
      final database = _TrashDatabase()
        ..articles.addAll(List.generate(10, (index) => _draft(index, _now)));
      await _open(tester, database, size: const Size(1200, 210));
      final scroll = find.byType(CustomScrollView);
      expect(tester.getSize(scroll).width, ContentPageFrame.contentWidth);
      expect(tester.getTopLeft(scroll).dx, 200);
      expect(find.text(_policy).hitTestable(), findsOneWidget);
      await tester.drag(scroll, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text(_policy).hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('native iOS keeps articles and shows the disabled policy', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final database = _TrashDatabase()
      ..failRead = true
      ..articles.add(_draft(1, _now.subtract(TrashRetention.duration)));
    await _open(tester, database);
    database.failRead = false;
    await tester.tap(find.text('再読み込み'));
    await tester.pumpAndSettle();
    expect(database.cleanupCalls, 0);
    expect(find.text(_disabled), findsOneWidget);
    expect(find.text('記事 1'), findsOneWidget);
    expect(find.text('削除期限を過ぎています'), findsNothing);
    await _select(tester, '復元');
    expect(find.text('ゴミ箱は空です'), findsOneWidget);
    expect(find.text(_disabled), findsOneWidget);
  });

  testWidgets('a clock hold is visible and still permits restoring', (
    tester,
  ) async {
    var wall = _now;
    final database = _TrashDatabase(
      clock: TrashClock(wallNow: () => wall, elapsed: () => Duration.zero),
    )..articles.add(_draft(1, _now.subtract(TrashRetention.duration)));
    wall = _now.add(const Duration(hours: 1));
    await _open(tester, database);
    expect(find.text('端末時刻の変更を検出したため、自動削除を保留しました。'), findsOneWidget);
    await _select(tester, '復元');
    expect(find.text('ゴミ箱は空です'), findsOneWidget);
    expect(database.cleanupCalls, 1);
  });
}
