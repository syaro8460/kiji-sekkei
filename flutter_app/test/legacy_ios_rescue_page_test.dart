import 'dart:async';

import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/models/article_draft.dart';
import 'package:flutter_app/screens/legacy_ios_rescue_page.dart';
import 'package:flutter_app/storage/article_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _channel = MethodChannel('kijisekkei/legacy_ios_migration');
const _marker = 'flutter.legacyIosRescue.pendingRun';
const _articleId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _templateId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _orphanedRunId = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';

Map<String, Object?> _article({
  String title = '旧記事',
  bool trashed = false,
  String answer = '最初の行\n次の行',
}) => {
  'originalId': _articleId,
  'comparison': {
    'title': title,
    'articleType': '日記',
    'questions': ['質問'],
    'answers': {'質問': answer},
    'tags': ['タグ'],
    'status': trashed ? 'trashed' : 'active',
    'updatedAtBits': '41c0000000000001',
    if (trashed) 'deletedAtBits': '41c0000000000020',
  },
  'registration': {
    'id': _articleId,
    'title': title,
    'articleType': '日記',
    'questions': ['質問'],
    'answers': {'質問': answer},
    'tags': ['タグ'],
    'status': trashed ? 'trashed' : 'active',
    'updatedAtMicros': 1700000000123456,
    if (trashed) 'deletedAtMicros': 1700000001987654,
  },
};

Map<String, Object?> _template() {
  final fields = {
    'name': '自作の質問集',
    'questions': ['先の質問', '後の質問'],
    'iconName': 'doc.text',
    'isBuiltIn': false,
  };
  return {
    'originalId': _templateId,
    'comparison': fields,
    'registration': {'id': _templateId, ...fields},
    'position': 0,
  };
}

Map<String, Object?> _response({
  List<Object> swift = const [],
  List<Object> defaults = const [],
  List<Object> templates = const [],
  String swiftStatus = 'available',
  String defaultsStatus = 'available',
}) => {
  'applicable': true,
  'version': 1,
  'swiftDataArticles': {'status': swiftStatus, 'candidates': swift},
  'userDefaultsArticles': {'status': defaultsStatus, 'candidates': defaults},
  'userDefaultsTemplates': {'status': 'available', 'candidates': templates},
  'legacyCompletionFlag': {'status': 'missing'},
};

Future<void> _tap(WidgetTester tester, String text, {int index = 0}) async {
  final target = find.text(text).at(index);
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pump();
  await tester.pumpAndSettle();
}

Future<void> _explicitAdopt(WidgetTester tester, {int index = 0}) async {
  await _tap(tester, '取り込む', index: index);
  await _tap(
    tester,
    '取り込む',
    index: find.text('この候補を取り込む').evaluate().isEmpty
        ? 0
        : find.text('取り込む').evaluate().length - 1,
  );
}

void rescueTest(
  String description,
  Future<void> Function(WidgetTester) body, {
  TargetPlatform platform = TargetPlatform.iOS,
}) {
  testWidgets(description, body, variant: TargetPlatformVariant({platform}));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ArticleDatabase db;
  late LegacyMigrationAccess access;
  late Map<String, Object?> response;
  late int nativeReads;
  Future<void> Function()? onRead;
  LegacyIosRescueExit? exit;

  setUp(() {
    final previous = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
    db = ArticleDatabase(NativeDatabase.memory());
    access = db.holdNormalWritesForLegacyMigration();
    addTearDown(db.close);
    response = _response();
    nativeReads = 0;
    onRead = null;
    exit = null;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      expect(call.method, 'readRescueCandidates');
      nativeReads++;
      await onRead?.call();
      return response;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  });

  Future<void> open(
    WidgetTester tester, {
    bool initial = true,
    Brightness brightness = Brightness.light,
  }) async {
    await tester.runAsync(db.hasCompletedLegacyIosMigration);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              child: const Text('救出画面を開く'),
              onPressed: () async {
                exit = await Navigator.of(context).push<LegacyIosRescueExit>(
                  MaterialPageRoute(
                    builder: (_) => LegacyIosRescuePage(
                      database: db,
                      access: access,
                      initialMigration: initial,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await _tap(tester, '救出画面を開く');
  }

  Future<void> read(WidgetTester tester) => _tap(tester, '旧データを確認する');

  rescueTest(
    'guide, loading, initial zero records the receipt and returns completion',
    (tester) async {
      await open(tester);
      expect(find.textContaining('以前のバージョンで保存した'), findsOneWidget);
      expect(nativeReads, 0);
      final loading = Completer<void>();
      onRead = () => loading.future;
      await tester.tap(find.text('旧データを確認する'));
      await tester.pump();
      expect(find.text('旧データを読み込んでいます…'), findsOneWidget);
      loading.complete();
      await tester.pumpAndSettle();
      expect(find.text('確認できた旧データは0件です。'), findsOneWidget);
      await _tap(tester, '最終確認へ');
      await _tap(tester, '確認して実行する');
      expect(find.text('確認できた旧データは0件でした。'), findsOneWidget);
      expect(await db.hasCompletedLegacyIosMigration(), isTrue);
      expect(await SharedPreferencesAsync().getString(_marker), isNotNull);
      await _tap(tester, '通常利用へ進む');
      expect(exit, LegacyIosRescueExit.initialMigrationCompleted);
      expect(await SharedPreferencesAsync().getString(_marker), isNull);
      expect(access.permitsNormalWrites, isFalse);
    },
  );

  rescueTest('aliases aggregate, trash and template details are readable', (
    tester,
  ) async {
    final article = _article(
      trashed: true,
      answer: List.filled(50, '回答の行').join('\n'),
    );
    response = _response(
      swift: [article],
      defaults: [article],
      templates: [_template()],
    );
    await open(tester);
    await read(tester);
    expect(find.text('旧記事'), findsOneWidget);
    expect(find.text('自作の質問集'), findsOneWidget);
    expect(find.textContaining('新規登録後もゴミ箱'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '取り込む').first)
          .selected,
      isTrue,
    );
    await _tap(tester, '内容を確認');
    expect(find.textContaining('回答の行'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, '内容を確認', index: 1);
    expect(find.text('質問 1\n先の質問'), findsOneWidget);
    expect(find.text('質問 2\n後の質問'), findsOneWidget);
  });

  for (final both in [false, true]) {
    rescueTest(
      'compares different versions and adopts ${both ? 'both' : 'only one'} by choice',
      (tester) async {
        response = _response(
          swift: [_article(title: '記事ストアの版')],
          defaults: [_article(title: '以前の版')],
        );
        await open(tester);
        await read(tester);
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, '最終確認へ'))
              .onPressed,
          isNull,
        );
        await _tap(tester, '内容の異なる版を比較');
        expect(find.textContaining('差が分かりにくい'), findsOneWidget);
        expect(find.text('記事ストアの版'), findsOneWidget);
        expect(find.text('以前の版'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await _explicitAdopt(tester);
        if (both) {
          await _explicitAdopt(tester, index: 1);
        } else {
          await _tap(tester, '除外する', index: 1);
        }
        await _tap(tester, '最終確認へ');
        expect(
          find.textContaining('別々のデータとして取り込みます'),
          both ? findsOneWidget : findsNothing,
        );
        expect(find.textContaining(both ? '記事 2 件' : '記事 1 件'), findsOneWidget);
        await _tap(tester, '確認して実行する');
        expect((await db.listDrafts(DraftStatus.active)).length, both ? 2 : 1);
      },
    );
  }

  rescueTest(
    'unknown history requires candidate confirmation and corruption yields a partial result',
    (tester) async {
      await access.runMigration(() => db.importLegacyIosData([], []));
      response = _response(swift: [_article()], defaultsStatus: 'corrupt');
      await open(tester, initial: false);
      await read(tester);
      expect(find.textContaining('一部の旧データ'), findsOneWidget);
      expect(find.text('過去に取り込んだか確認できません'), findsOneWidget);
      await _tap(tester, '取り込む');
      expect(find.textContaining('同じ内容のデータがすでにある可能性'), findsOneWidget);
      await _tap(tester, '取り込む', index: 1);
      await _tap(tester, '最終確認へ');
      expect(find.textContaining('確認できた候補だけ'), findsOneWidget);
      await _tap(tester, '確認して実行する');
      expect(find.textContaining('読み取れなかった旧データがあります'), findsOneWidget);
      expect(await db.hasCompletedLegacyIosMigration(), isTrue);
    },
  );

  rescueTest('all exclusions are deliberate and cancellation cannot write', (
    tester,
  ) async {
    response = _response(swift: [_article()]);
    await open(tester);
    await read(tester);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '最終確認へ'))
          .onPressed,
      isNull,
    );
    await _tap(tester, '除外する');
    await _tap(tester, '最終確認へ');
    expect(find.text('全件除外の確認'), findsOneWidget);
    await _tap(tester, '戻る');
    expect(await db.hasCompletedLegacyIosMigration(), isFalse);
    expect(await db.listRescueRuns(), isEmpty);
    await _tap(tester, '最終確認へ');
    await _tap(tester, '全件除外を確定する');
    expect(find.text('全件を明示的に除外しました。'), findsOneWidget);
    expect(await db.listDrafts(DraftStatus.active), isEmpty);
    expect(await db.hasCompletedLegacyIosMigration(), isTrue);
  });

  rescueTest('unavailable source never looks empty or offers adoption', (
    tester,
  ) async {
    response = _response(swift: [_article()], defaultsStatus: 'unavailable');
    await open(tester);
    await read(tester);
    expect(find.textContaining('データを読み取れません'), findsOneWidget);
    expect(find.text('取り込む'), findsNothing);
    expect(find.textContaining('旧データは0件'), findsNothing);
    expect(await db.hasCompletedLegacyIosMigration(), isFalse);
    response = _response();
    await _tap(tester, '再試行');
    expect(find.text('確認できた旧データは0件です。'), findsOneWidget);
  });

  rescueTest('changed data discards earlier selections and confirmations', (
    tester,
  ) async {
    response = _response(swift: [_article()], defaults: [_article()]);
    await open(tester);
    await read(tester);
    await _tap(tester, '最終確認へ');
    response = _response(swift: [_article(title: '更新された記事')]);
    await _tap(tester, '確認して実行する');
    expect(find.textContaining('候補を確認し直して'), findsOneWidget);
    expect(find.text('更新された記事'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '最終確認へ'))
          .onPressed,
      isNull,
    );
    expect(await SharedPreferencesAsync().getString(_marker), isNull);
    expect(await db.hasCompletedLegacyIosMigration(), isFalse);
  });

  rescueTest(
    'persists the run before executing, locks back and restores a result on re-entry',
    (tester) async {
      response = _response(swift: [_article()], defaults: [_article()]);
      await open(tester);
      await read(tester);
      await _tap(tester, '最終確認へ');
      final pause = Completer<void>();
      onRead = () => pause.future;
      await tester.tap(find.text('確認して実行する'));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('救出処理を確認しています…'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      expect(await SharedPreferencesAsync().getString(_marker), isNotNull);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('救出処理を確認しています…'), findsOneWidget);
      pause.complete();
      await tester.pumpAndSettle();
      expect(find.text('救出結果'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      final reads = nativeReads;
      await _tap(tester, '救出画面を開く');
      expect(find.text('救出結果'), findsOneWidget);
      expect(find.textContaining('新規登録　記事 1 件'), findsOneWidget);
      expect(nativeReads, reads);
      expect(await db.listRescueRuns(), hasLength(1));
    },
  );

  rescueTest('legacy marker is safely retired on reopening', (tester) async {
    await SharedPreferencesAsync().setString(_marker, _orphanedRunId);
    await open(tester);
    expect(find.textContaining('前回の取り込みは完了していません'), findsOneWidget);
    expect(find.text('同じ内容で再試行'), findsNothing);
    expect(await SharedPreferencesAsync().getString(_marker), isNull);
    expect(
      (await db.readRescueAttempt(_orphanedRunId)).status,
      RescueAttemptStatus.invalidated,
    );
    expect(nativeReads, 0);
  });

  rescueTest(
    'reuses an existing row and displays an absent rescued target without re-adoption',
    (tester) async {
      await access.runMigration(
        () => db.importLegacyIosData([
          ArticleDraft(
            id: _articleId,
            title: '旧記事',
            articleType: '日記',
            questions: ['質問'],
            answers: {'質問': '最初の行\n次の行'},
            tags: ['タグ'],
            updatedAt: DateTime.fromMicrosecondsSinceEpoch(
              1700000000123456,
              isUtc: true,
            ),
          ),
        ], []),
      );
      final article = _article();
      response = _response(swift: [article], defaults: [article]);
      await open(tester, initial: false);
      await read(tester);
      expect(find.textContaining('既存データを再利用します'), findsOneWidget);
      await _tap(tester, '最終確認へ');
      expect(find.text('既存データの再利用予定　1 件'), findsOneWidget);
      await _tap(tester, '確認して実行する');
      expect(find.textContaining('既存データの再利用　記事 1 件'), findsOneWidget);
      await _tap(tester, '閉じる');
      expect(exit, LegacyIosRescueExit.returned);
      expect(await db.hasCompletedLegacyIosMigration(), isTrue);
      access.allowNormalWrites();
      await db.moveToTrash(_articleId);
      await db.deletePermanently(_articleId);
      await _tap(tester, '救出画面を開く');
      await read(tester);
      expect(find.text('救出済み・現在は見つかりません'), findsOneWidget);
      expect(find.text('取り込む'), findsNothing);
    },
  );

  rescueTest('busy and rolled-back runs retry under the same saved ID', (
    tester,
  ) async {
    await access.runMigration(
      () => db.customStatement(
        "CREATE TRIGGER stop_receipt BEFORE INSERT ON migration_receipts BEGIN SELECT RAISE(ABORT, 'error'); END;",
      ),
    );
    await open(tester);
    await read(tester);
    await _tap(tester, '最終確認へ');
    final release = Completer<void>();
    final blocking = access.runMigration(() => release.future);
    try {
      await _tap(tester, '確認して実行する');
      expect(find.textContaining('少し待ってから結果'), findsOneWidget);
      expect(await db.listRescueRuns(), isEmpty);
    } finally {
      release.complete();
      await blocking;
    }
    expect(await SharedPreferencesAsync().getString(_marker), isNull);
    await _tap(tester, '同じ内容で再試行');
    expect(find.textContaining('取り込みを取り消しました'), findsOneWidget);
    final id = await SharedPreferencesAsync().getString(_marker);
    expect(id, isNotNull);
    expect(await db.hasCompletedLegacyIosMigration(), isFalse);
    await access.runMigration(
      () => db.customStatement('DROP TRIGGER stop_receipt'),
    );
    await _tap(tester, '同じ内容で再試行');
    expect(find.text('救出結果'), findsOneWidget);
    expect((await db.listRescueRuns()).single.id, id);
  });

  rescueTest('non-iOS does not invoke the channel', (tester) async {
    await open(tester);
    expect(find.textContaining('この端末では'), findsOneWidget);
    expect(nativeReads, 0);
  }, platform: TargetPlatform.android);

  rescueTest('loading after disposal cannot update the route', (tester) async {
    await open(tester);
    final reading = Completer<void>();
    onRead = () => reading.future;
    await tester.tap(find.text('旧データを確認する'));
    await tester.pump();
    await tester.pageBack();
    await tester.pump(const Duration(milliseconds: 400));
    reading.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('救出画面を開く'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    rescueTest('narrow scaled layout is scrollable in $brightness', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      response = _response(
        swift: [_article(title: List.filled(25, '長いタイトル').join())],
      );
      await open(tester, brightness: brightness);
      await read(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('最終確認へ'), findsOneWidget);
    });
  }
}
