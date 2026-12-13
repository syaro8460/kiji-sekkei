import 'dart:io';
import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/main.dart';
import 'package:flutter_app/models/article_draft.dart';
import 'package:flutter_app/models/article_template.dart';
import 'package:flutter_app/screens/legacy_ios_rescue_page.dart';
import 'package:flutter_app/screens/content_page_frame.dart';
import 'package:flutter_app/storage/article_database.dart';
import 'package:flutter_app/storage/legacy_ios_rescue_pending.dart';
import 'package:flutter_app/storage/rescue_history.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
// The v3 fixture must be created before Drift applies the v4 upgrade.
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as sqlite;

const _channel = MethodChannel('kijisekkei/legacy_ios_migration');
const _missingRun = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _article = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _trashed = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const _template = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
const _openRescue = '以前のデータを取り込む';

Map<String, Object?> _candidate(
  String id,
  String title, {
  bool trashed = false,
}) {
  final content = {
    'title': title,
    'articleType': '日記',
    'questions': ['質問'],
    'answers': {'質問': '回答'},
    'tags': ['移行タグ'],
    'status': trashed ? 'trashed' : 'active',
  };
  return {
    'originalId': id,
    'comparison': {
      ...content,
      'updatedAtBits': '41c0000000000001',
      if (trashed) 'deletedAtBits': '41c0000000000002',
    },
    'registration': {
      ...content,
      'id': id,
      'updatedAtMicros': 1700000000123456,
      if (trashed) 'deletedAtMicros': 1700000001123456,
    },
  };
}

Map<String, Object?> _snapshot({bool populated = false}) {
  final articles = [
    if (populated) ...[
      _candidate(_article, '取り込んだ記事'),
      _candidate(_trashed, '取り込んだゴミ箱の記事', trashed: true),
    ],
  ];
  final template = {
    'name': '取り込んだテンプレート',
    'questions': ['質問'],
    'iconName': 'doc.text',
    'isBuiltIn': false,
  };
  return {
    'applicable': true,
    'version': 1,
    'swiftDataArticles': {'status': 'available', 'candidates': articles},
    'userDefaultsArticles': {'status': 'available', 'candidates': articles},
    'userDefaultsTemplates': {
      'status': 'available',
      'candidates': [
        if (populated)
          {
            'originalId': _template,
            'comparison': template,
            'registration': {'id': _template, ...template},
            'position': 0,
          },
      ],
    },
    'legacyCompletionFlag': {'status': 'missing'},
  };
}

final class _FaultPreferences extends InMemorySharedPreferencesAsync {
  _FaultPreferences() : super.empty();

  bool failSave = false;
  bool failRemove = false;
  bool failReadback = false;
  String? replacementId;
  final savedIds = <String>[];
  Future<void> Function(String id)? onSave;
  Future<void> Function(String id)? onReadback;
  String? _awaitingReadback;
  bool _rejectNextRead = false;

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async {
    savedIds.add(value);
    await onSave?.call(value);
    if (failSave) throw StateError('save failed');
    final saved = await super.setString(key, replacementId ?? value, options);
    _rejectNextRead = failReadback;
    _awaitingReadback = value;
    return saved;
  }

  @override
  Future<String?> getString(
    String key,
    SharedPreferencesOptions options,
  ) async {
    if (_rejectNextRead) {
      _rejectNextRead = false;
      throw StateError('readback failed');
    }
    final stored = await super.getString(key, options);
    final justSaved = _awaitingReadback;
    _awaitingReadback = null;
    if (justSaved != null) await onReadback?.call(justSaved);
    return stored;
  }

  @override
  Future<bool> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    if (failRemove) throw StateError('remove failed');
    return super.clear(parameters, options);
  }
}

class _ReceiptDatabase extends ArticleDatabase {
  _ReceiptDatabase(super.executor);

  bool failReceiptRead = false;

  @override
  Future<bool> hasCompletedLegacyIosMigration() async {
    if (failReceiptRead) throw StateError('receipt read failed');
    return super.hasCompletedLegacyIosMigration();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _ReceiptDatabase db;
  late _FaultPreferences preferences;
  late List<String> nativeCalls;
  late Map<String, Object?> response;
  Directory? testFolder;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final previous = SharedPreferencesAsyncPlatform.instance;
    preferences = _FaultPreferences();
    SharedPreferencesAsyncPlatform.instance = preferences;
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
    db = _ReceiptDatabase(NativeDatabase.memory());
    testFolder = null;
    addTearDown(() async {
      await db.close();
      await testFolder?.delete(recursive: true);
    });
    response = _snapshot();
    nativeCalls = [];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      nativeCalls.add(call.method);
      if (call.method == 'readRescueCandidates') return response;
      throw PlatformException(code: 'legacy_source_ambiguous');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  });

  Future<void> launch(WidgetTester tester) async {
    await tester.runAsync(db.hasCompletedLegacyIosMigration);
    await tester.pumpWidget(MyApp(database: db));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> completeEmpty(WidgetTester tester) async {
    await tap(tester, _openRescue);
    await tap(tester, '旧データを確認する');
    await tap(tester, '最終確認へ');
    await tap(tester, '確認して実行する');
  }

  const ios = TargetPlatformVariant({TargetPlatform.iOS});

  testWidgets(
    'startup holds writes until a concurrent initial rescue is acknowledged',
    (tester) async {
      final folder = testFolder = Directory.systemTemp.createTempSync();
      final file = File('${folder.path}/concurrent.sqlite');
      await db.close();
      db = _ReceiptDatabase(NativeDatabase(file));
      final writer = ArticleDatabase(NativeDatabase(file));
      addTearDown(writer.close);
      final reading = Completer<void>();
      final reply = Completer<Map<String, Object?>>();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (
        call,
      ) {
        nativeCalls.add(call.method);
        expect(call.method, 'read');
        reading.complete();
        return reply.future;
      });

      await tester.pumpWidget(MyApp(database: db));
      await tester.pump();
      await reading.future;
      final access = writer.holdNormalWritesForLegacyMigration();
      expect(
        (await writer.registerRescueAttempt(access, _missingRun)).status,
        RescueAttemptStatus.registered,
      );
      await access.runMigration(
        () => writer.commitRescueRun(
          runId: _missingRun,
          kind: RescueRunKind.initial,
          recordedAt: DateTime.utc(2026),
          decisions: [],
          persistAndVerifyTargets: () async {},
        ),
      );
      reply.complete({
        'applicable': true,
        'version': 1,
        'outcome': 'empty',
        'drafts': [],
        'templates': [],
      });
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('記録済みの結果を表示しています。'), findsOneWidget);
      expect(await db.hasCompletedLegacyIosMigration(), isTrue);
      expect(
        (await db.readRescueAttempt(_missingRun)).attempt?.acknowledgedAtMicros,
        isNull,
      );
      final draft = ArticleDraft(
        id: _article,
        title: '受領後に保存',
        articleType: '日記',
        questions: [],
      );
      await expectLater(db.saveDraft(draft), throwsStateError);
      await tap(tester, '通常利用へ進む');
      expect(
        (await db.readRescueAttempt(_missingRun)).attempt?.acknowledgedAtMicros,
        isNotNull,
      );
      await db.saveDraft(draft);
      expect(await db.listRescueRuns(), hasLength(1));
      expect(nativeCalls, ['read']);
    },
    variant: ios,
  );

  testWidgets('uncertain legacy preferences hold startup without a receipt', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (
      call,
    ) async {
      expect(call.method, 'read');
      throw PlatformException(code: 'legacy_defaults_read_failed');
    });
    await launch(tester);
    expect(find.text('以前のバージョンからのデータ移行を完了できませんでした。'), findsOneWidget);
    expect(await db.hasCompletedLegacyIosMigration(), isFalse);
    expect(await db.listRescueRuns(), isEmpty);
  }, variant: ios);

  testWidgets(
    'held route preserves lock on back and unlocks only after recorded initial completion',
    (tester) async {
      await launch(tester);
      expect(find.text('データを引き継げませんでした'), findsOneWidget);
      await tap(tester, _openRescue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('データを引き継げませんでした'), findsOneWidget);
      await expectLater(
        db.saveDraft(
          ArticleDraft(
            id: _article,
            title: 'blocked',
            articleType: '日記',
            questions: [],
          ),
        ),
        throwsStateError,
      );
      await completeEmpty(tester);
      expect(find.text('通常利用へ進む'), findsOneWidget);
      await tap(tester, '通常利用へ進む');
      expect(find.text('まだ記事がありません'), findsOneWidget);
      expect(await db.hasCompletedLegacyIosMigration(), isTrue);
      await db.saveDraft(
        ArticleDraft(
          id: _article,
          title: 'allowed',
          articleType: '日記',
          questions: [],
        ),
      );
    },
    variant: ios,
  );

  testWidgets('receipt verification failure keeps gate and saved ID', (
    tester,
  ) async {
    await launch(tester);
    await completeEmpty(tester);
    db.failReceiptRead = true;
    await tap(tester, '通常利用へ進む');
    expect(find.textContaining('完了状態を確認できません'), findsOneWidget);
    expect(await LegacyIosRescuePending().read(), isNotNull);
    await expectLater(
      db.saveDraft(
        ArticleDraft(
          id: _article,
          title: 'blocked',
          articleType: '日記',
          questions: [],
        ),
      ),
      throwsStateError,
    );
    db.failReceiptRead = false;
    await tap(tester, '結果を確認する');
    await tap(tester, '通常利用へ進む');
    expect(find.text('まだ記事がありません'), findsOneWidget);
  }, variant: ios);

  testWidgets(
    'legacy marker without history is retired before fresh selection',
    (tester) async {
      await LegacyIosRescuePending().save(_missingRun);
      await launch(tester);
      expect(find.byType(LegacyIosRescuePage), findsOneWidget);
      expect(find.textContaining('前回の取り込みは完了していません'), findsOneWidget);
      expect(await LegacyIosRescuePending().read(), isNull);
      expect(
        (await db.readRescueAttempt(_missingRun)).status,
        RescueAttemptStatus.invalidated,
      );
      expect(nativeCalls, isEmpty);
      expect(await db.hasCompletedLegacyIosMigration(), isFalse);
      await expectLater(
        db.saveDraft(
          ArticleDraft(
            id: _article,
            title: '通常書き込み',
            articleType: '日記',
            questions: [],
          ),
        ),
        throwsStateError,
      );
      await tap(tester, '旧データを確認する');
      expect(nativeCalls, ['readRescueCandidates']);
      expect(await db.listRescueRuns(), isEmpty);
      await tap(tester, '最終確認へ');
      await tap(tester, '確認して実行する');
      expect((await db.listRescueRuns()).single.id, isNot(_missingRun));
      await tap(tester, '通常利用へ進む');
      expect(find.text('まだ記事がありません'), findsOneWidget);
    },
    variant: ios,
  );

  testWidgets(
    'accepted result is not displayed again after marker removal fails',
    (tester) async {
      final folder = testFolder = Directory.systemTemp.createTempSync();
      final dbFile = File('${folder.path}/rescue.sqlite');
      await tester.runAsync(db.close);
      db = _ReceiptDatabase(NativeDatabase(dbFile));
      await launch(tester);
      await completeEmpty(tester);
      final id = (await LegacyIosRescuePending().read())!;
      preferences.failRemove = true;
      await tap(tester, '通常利用へ進む');
      expect(find.textContaining('結果は記録されています'), findsOneWidget);
      final received = (await db.readRescueAttempt(id))
          .attempt!
          .acknowledgedAtMicros;
      expect(received, isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(db.close);
      db = _ReceiptDatabase(NativeDatabase(dbFile));
      preferences.failRemove = false;
      final calls = [...nativeCalls];
      await launch(tester);
      expect(find.byType(LegacyIosRescuePage), findsNothing);
      expect(nativeCalls, calls);
      expect((await db.listRescueRuns()).single.id, id);
      expect(await LegacyIosRescuePending().read(), isNull);
      expect(
        (await db.readRescueAttempt(id)).attempt!.acknowledgedAtMicros,
        received,
      );
      expect(find.text('まだ記事がありません'), findsOneWidget);
    },
    variant: ios,
  );

  for (final state in ['db-only', 'matching', 'invalidated']) {
    testWidgets(
      'startup repairs a persisted $state attempt and holds first migration',
      (tester) async {
        final folder = testFolder = Directory.systemTemp.createTempSync();
        final file = File('${folder.path}/recover.sqlite');
        await tester.runAsync(db.close);
        db = _ReceiptDatabase(NativeDatabase(file));
        await tester.runAsync(() async {
          final access = db.holdNormalWritesForLegacyMigration();
          await db.registerRescueAttempt(access, _missingRun);
          if (state == 'invalidated') {
            await db.invalidateRescueAttempt(access, _missingRun);
          }
          await db.close();
          db = _ReceiptDatabase(NativeDatabase(file));
        });
        if (state != 'db-only') {
          await LegacyIosRescuePending().save(_missingRun);
        }
        await launch(tester);
        expect(find.textContaining('前回の取り込みは完了していません'), findsOneWidget);
        expect(await LegacyIosRescuePending().read(), isNull);
        expect(
          (await db.readRescueAttempt(_missingRun)).status,
          RescueAttemptStatus.invalidated,
        );
        expect(await db.hasCompletedLegacyIosMigration(), isFalse);
        expect(await db.listRescueRuns(), isEmpty);
        expect(nativeCalls, isEmpty);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('データを引き継げませんでした'), findsOneWidget);
      },
      variant: ios,
    );
  }

  testWidgets(
    'unacknowledged SQLite-only first result replays on reopen without native reads',
    (tester) async {
      final folder = testFolder = Directory.systemTemp.createTempSync();
      final file = File('${folder.path}/recover.sqlite');
      await tester.runAsync(db.close);
      db = _ReceiptDatabase(NativeDatabase(file));
      await tester.runAsync(() async {
        final access = db.holdNormalWritesForLegacyMigration();
        await db.registerRescueAttempt(access, _missingRun);
        await access.runMigration(
          () => db.commitRescueRun(
            runId: _missingRun,
            kind: RescueRunKind.initial,
            recordedAt: DateTime.utc(2026),
            decisions: [],
            persistAndVerifyTargets: () async {},
          ),
        );
        await db.close();
        db = _ReceiptDatabase(NativeDatabase(file));
      });
      await launch(tester);
      expect(find.text('記録済みの結果を表示しています。'), findsOneWidget);
      expect(await LegacyIosRescuePending().read(), isNull);
      expect(
        (await db.readRescueAttempt(_missingRun)).attempt?.acknowledgedAtMicros,
        isNull,
      );
      await expectLater(
        db.saveDraft(
          ArticleDraft(
            id: _article,
            title: 'blocked',
            articleType: '日記',
            questions: [],
          ),
        ),
        throwsStateError,
      );
      await tap(tester, '通常利用へ進む');
      expect(
        (await db.readRescueAttempt(_missingRun)).attempt?.acknowledgedAtMicros,
        isNotNull,
      );
      expect(await db.listRescueRuns(), hasLength(1));
      expect(nativeCalls, isEmpty);
      expect(find.text('まだ記事がありません'), findsOneWidget);
    },
    variant: ios,
  );

  testWidgets(
    'v4 result gets priority without consuming a different committed legacy hint',
    (tester) async {
      await tester.runAsync(() async {
        final folder = testFolder = Directory.systemTemp.createTempSync();
        final file = File('${folder.path}/legacy.sqlite');
        // Build a separate v3 fixture, then let the real upgrade install v4
        // guards before creating the outstanding v4 run.
        final schema = await db.customSelect('''
          SELECT sql FROM sqlite_master
          WHERE sql IS NOT NULL AND tbl_name != 'rescue_attempts'
            AND name NOT IN (
              'rescue_run_insert_guard', 'rescue_receipt_pending_guard'
            )
          ORDER BY CASE type WHEN 'table' THEN 0 ELSE 1 END
        ''').get();
        final legacy = sqlite.sqlite3.open(file.path);
        try {
          for (final row in schema) {
            legacy.execute(row.read<String>('sql'));
          }
          legacy.execute('PRAGMA user_version = 3');
          legacy.execute(
            "INSERT INTO rescue_runs VALUES (?, 'initial', 'empty', 0, 0)",
            [_missingRun],
          );
          legacy.execute(
            "INSERT INTO migration_receipts VALUES ('swiftui-ios-1.0')",
          );
        } finally {
          legacy.close();
        }
        await db.close();
        db = _ReceiptDatabase(NativeDatabase(file));
        final access = db.holdNormalWritesForLegacyMigration();
        await db.registerRescueAttempt(access, _article);
        await access.runMigration(
          () => db.commitRescueRun(
            runId: _article,
            kind: RescueRunKind.subsequent,
            recordedAt: DateTime.utc(2026),
            decisions: [],
            persistAndVerifyTargets: () async {},
          ),
        );
      });
      await LegacyIosRescuePending().save(_missingRun);
      await launch(tester);
      expect(find.text('記録済みの結果を表示しています。'), findsOneWidget);
      expect(await LegacyIosRescuePending().read(), _missingRun);
      expect(
        (await db.readRescueAttempt(_article)).attempt?.acknowledgedAtMicros,
        isNull,
      );
      await tap(tester, '閉じる');
      expect(
        (await db.readRescueAttempt(_article)).attempt?.acknowledgedAtMicros,
        isNotNull,
      );
      expect(await LegacyIosRescuePending().read(), _missingRun);
      expect(find.text('通常利用へ進む'), findsOneWidget);
      await tap(tester, '通常利用へ進む');
      expect(await LegacyIosRescuePending().read(), isNull);
      expect((await db.readRescueAttempt(_missingRun)).attempt, isNull);
      expect(await db.listRescueRuns(), hasLength(2));
      expect(nativeCalls, isEmpty);
    },
    variant: ios,
  );

  testWidgets(
    'startup receipt read fault holds pending until durable recheck',
    (tester) async {
      final access = db.holdNormalWritesForLegacyMigration();
      await db.registerRescueAttempt(access, _missingRun);
      db.failReceiptRead = true;
      await tester.pumpWidget(MyApp(database: db));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.textContaining('前回の取り込み結果を確認できません'), findsOneWidget);
      expect(
        (await db.readRescueAttempt(_missingRun)).status,
        RescueAttemptStatus.pending,
      );
      expect(nativeCalls, isEmpty);
      db.failReceiptRead = false;
      await tap(tester, '結果を確認する');
      expect(find.textContaining('前回の取り込みは完了していません'), findsOneWidget);
      expect(
        (await db.readRescueAttempt(_missingRun)).status,
        RescueAttemptStatus.invalidated,
      );
      expect(await db.hasCompletedLegacyIosMigration(), isFalse);
    },
    variant: ios,
  );

  for (final fault in ['save', 'readback', 'mismatch']) {
    testWidgets('marker $fault failure retires an already registered attempt', (
      tester,
    ) async {
      await launch(tester);
      preferences.failSave = fault == 'save';
      preferences.failReadback = fault == 'readback';
      if (fault == 'mismatch') preferences.replacementId = _missingRun;
      preferences.onSave = (id) async {
        expect(
          (await db.readRescueAttempt(id)).status,
          RescueAttemptStatus.pending,
        );
      };
      await completeEmpty(tester);
      expect(nativeCalls, ['read', 'readRescueCandidates']);
      final id = preferences.savedIds.single;
      expect(
        (await db.readRescueAttempt(id)).status,
        RescueAttemptStatus.invalidated,
      );
      expect(
        await LegacyIosRescuePending().read(),
        fault == 'mismatch' ? _missingRun : null,
      );
      expect(await db.listRescueRuns(), isEmpty);
      expect(await db.hasCompletedLegacyIosMigration(), isFalse);
    }, variant: ios);
  }

  for (final duringSave in [true, false]) {
    testWidgets(
      'invalidation around preference write fences the request (duringSave=$duringSave)',
      (tester) async {
        final folder = testFolder = Directory.systemTemp.createTempSync();
        final file = File('${folder.path}/race.sqlite');
        await tester.runAsync(db.close);
        db = _ReceiptDatabase(NativeDatabase(file));
        await launch(tester);
        final other = ArticleDatabase(NativeDatabase(file));
        addTearDown(other.close);
        await tester.runAsync(other.hasCompletedLegacyIosMigration);
        final otherAccess = other.holdNormalWritesForLegacyMigration();
        Future<void> invalidate(String id) async {
          expect(
            (await other.invalidateRescueAttempt(otherAccess, id)).status,
            RescueAttemptStatus.invalidated,
          );
        }

        if (duringSave) {
          preferences.onSave = invalidate;
        } else {
          preferences.onReadback = invalidate;
        }
        await completeEmpty(tester);
        final id = preferences.savedIds.single;
        expect(
          (await db.readRescueAttempt(id)).status,
          RescueAttemptStatus.invalidated,
        );
        expect(nativeCalls, ['read', 'readRescueCandidates']);
        expect(await db.listRescueRuns(), isEmpty);
        expect(await db.hasCompletedLegacyIosMigration(), isFalse);
      },
      variant: ios,
    );
  }

  testWidgets(
    'DB registration failure never writes a preference or starts execution',
    (tester) async {
      await db.customStatement("""
      CREATE TRIGGER reject_registration BEFORE INSERT ON rescue_attempts
      BEGIN SELECT RAISE(ABORT, 'injected'); END
    """);
      await launch(tester);
      await completeEmpty(tester);
      expect(find.text('取り込みの準備を保存できませんでした。'), findsOneWidget);
      expect(preferences.savedIds, isEmpty);
      expect(nativeCalls, ['read', 'readRescueCandidates']);
      expect(
        (await db.readOutstandingRescueAttempt()).status,
        RescueAttemptStatus.missing,
      );
    },
    variant: ios,
  );

  testWidgets(
    'failed compensation retains the pending DB ID and blocks another rescue',
    (tester) async {
      await db.customStatement("""
      CREATE TRIGGER reject_invalidation BEFORE UPDATE ON rescue_attempts
      WHEN NEW.state = 'invalidated'
      BEGIN SELECT RAISE(ABORT, 'injected'); END
    """);
      await launch(tester);
      preferences.failSave = true;
      await completeEmpty(tester);
      final id = preferences.savedIds.single;
      expect(
        (await db.readRescueAttempt(id)).status,
        RescueAttemptStatus.pending,
      );
      expect(await LegacyIosRescuePending().read(), isNull);
      expect(find.text('旧データを確認する'), findsNothing);
      expect(nativeCalls, ['read', 'readRescueCandidates']);
    },
    variant: ios,
  );

  testWidgets('receipt completion is retained when acknowledgement fails', (
    tester,
  ) async {
    await db.customStatement("""
      CREATE TRIGGER reject_ack BEFORE UPDATE ON rescue_attempts
      WHEN NEW.acknowledged_at_micros IS NOT NULL
      BEGIN SELECT RAISE(ABORT, 'injected'); END
    """);
    await launch(tester);
    await completeEmpty(tester);
    final id = preferences.savedIds.single;
    await tap(tester, '通常利用へ進む');
    expect(find.textContaining('結果は記録されています'), findsOneWidget);
    expect(await LegacyIosRescuePending().read(), id);
    expect(
      (await db.readRescueAttempt(id)).attempt?.acknowledgedAtMicros,
      isNull,
    );
    expect(await db.hasCompletedLegacyIosMigration(), isTrue);
  }, variant: ios);

  test('shared marker queue serializes delayed writes and only removes the requested ID', () async {
    final first = LegacyIosRescuePending();
    final second = LegacyIosRescuePending();
    final started = Completer<void>();
    final proceed = Completer<void>();
    preferences.onSave = (_) async {
      started.complete();
      await proceed.future;
    };
    final saving = first.save(_article);
    await started.future;
    final removal = second.remove(_article);
    final writing = second.save(_missingRun);
    proceed.complete();
    preferences.onSave = null;
    await saving;
    await removal;
    await writing;
    await expectLater(first.remove(_article), throwsStateError);
    await expectLater(first.save(_article), throwsStateError);
    expect(await first.read(), _missingRun);
  });

  testWidgets(
    'settings rescue updates article, trash and template destinations',
    (tester) async {
      await db.importLegacyIosData([], []);
      response = _snapshot(populated: true);
      await launch(tester);
      await tester.tap(find.byTooltip('メニュー'));
      await tester.pumpAndSettle();
      await tap(tester, '設定');
      await tap(tester, _openRescue);
      await tap(tester, '旧データを確認する');
      for (final title in ['取り込んだ記事', '取り込んだゴミ箱の記事', '取り込んだテンプレート']) {
        await tester.scrollUntilVisible(find.text(title), 100);
        final card = find.ancestor(
          of: find.text(title),
          matching: find.byType(ContentCard),
        );
        final choice = find.descendant(
          of: card,
          matching: find.widgetWithText(ChoiceChip, '取り込む'),
        );
        await tester.ensureVisible(choice);
        if (tester.widget<ChoiceChip>(choice).selected) continue;
        await tester.tap(choice);
        await tester.pumpAndSettle();
        await tap(tester, '取り込む');
      }
      await tap(tester, '最終確認へ');
      await tap(tester, '確認して実行する');
      await tap(tester, '閉じる');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('取り込んだ記事'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '無関係');
      await tester.pumpAndSettle();
      expect(find.text('検索結果がありません'), findsOneWidget);
      await tester.tap(find.byTooltip('検索をクリア'));
      await tester.pumpAndSettle();
      await tap(tester, '移行タグ');
      expect(find.textContaining('検索結果：1件'), findsOneWidget);

      expect(await db.hasCompletedLegacyIosMigration(), isTrue);
      expect(nativeCalls, everyElement('readRescueCandidates'));
      await tester.tap(find.byTooltip('メニュー'));
      await tester.pumpAndSettle();
      await tap(tester, 'ゴミ箱');
      expect(find.text('取り込んだゴミ箱の記事'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('メニュー'));
      await tester.pumpAndSettle();
      await tap(tester, 'テンプレート管理');
      expect(find.text('取り込んだテンプレート'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, '新しい記事を作成');
      await tap(tester, ArticleTemplate.builtInTemplates.first.name);
      await tap(tester, '取り込んだテンプレート');
      expect(find.text('取り込んだテンプレート'), findsWidgets);
    },
    variant: ios,
  );

  testWidgets(
    'unknown subsequent run preserves ordinary writes and blocks another rescue',
    (tester) async {
      await db.importLegacyIosData([], []);
      await LegacyIosRescuePending().save(_missingRun);
      await db.customStatement("""
        CREATE TRIGGER reject_legacy_retirement BEFORE INSERT ON rescue_attempts
        WHEN NEW.state = 'invalidated' BEGIN SELECT RAISE(ABORT, 'injected'); END
      """);
      await launch(tester);
      expect(find.textContaining('前回の取り込み結果を確認できません'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await db.saveDraft(
        ArticleDraft(
          id: _article,
          title: '通常利用',
          articleType: '日記',
          questions: [],
        ),
      );
      expect(await db.hasCompletedLegacyIosMigration(), isTrue);
      await tester.tap(find.byTooltip('メニュー'));
      await tester.pumpAndSettle();
      await tap(tester, '設定');
      await tap(tester, _openRescue);
      expect(find.text('旧データを確認する'), findsNothing);
      expect(await LegacyIosRescuePending().read(), _missingRun);
      expect(nativeCalls, isEmpty);
    },
    variant: ios,
  );

  testWidgets(
    'a previous request can commit later through another connection',
    (tester) async {
      final folder = testFolder = Directory.systemTemp.createTempSync();
      final dbFile = File('${folder.path}/rescue.sqlite');
      await tester.runAsync(db.close);
      db = _ReceiptDatabase(NativeDatabase(dbFile));
      final older = ArticleDatabase(NativeDatabase(dbFile));
      final access = older.holdNormalWritesForLegacyMigration();
      final preview = (await tester.runAsync(older.prepareLegacyIosRescue))!;
      final request = preview.createRequest(selections: {});
      await LegacyIosRescuePending().save(request.runId);
      final reading = Completer<void>();
      final resume = Completer<void>();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (
        call,
      ) async {
        expect(call.method, 'readRescueCandidates');
        reading.complete();
        await resume.future;
        return response;
      });
      expect(
        (await older.registerRescueAttempt(access, request.runId)).status,
        RescueAttemptStatus.registered,
      );
      final executing = older.executeLegacyIosRescue(access, request);
      try {
        await reading.future;
        await launch(tester);
        expect(find.textContaining('前回の取り込み結果を確認できません'), findsOneWidget);
        expect(find.text('旧データを確認する'), findsNothing);
        expect(await LegacyIosRescuePending().read(), request.runId);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(
          (await db.readRescueAttempt(request.runId)).status,
          RescueAttemptStatus.pending,
        );
        resume.complete();
        expect((await executing).status, RescueExecutionStatus.committed);
        await tap(tester, '結果を確認する');
        expect(find.text('記録済みの結果を表示しています。'), findsOneWidget);
        await tap(tester, '通常利用へ進む');
        expect(find.text('まだ記事がありません'), findsOneWidget);
      } finally {
        if (!resume.isCompleted) resume.complete();
        await executing;
        await older.close();
      }
    },
    variant: ios,
  );

  for (final excludeAll in [true, false]) {
    testWidgets(
      'initial rescue releases the gate after ${excludeAll ? 'explicit exclusions' : 'confirmed partial rescue'}',
      (tester) async {
        final articles = [_candidate(_article, '取込候補')];
        response = {
          ..._snapshot(),
          'swiftDataArticles': {'status': 'available', 'candidates': articles},
          if (!excludeAll)
            'userDefaultsArticles': {'status': 'corrupt', 'candidates': []},
        };
        await launch(tester);
        await tap(tester, _openRescue);
        await tap(tester, '旧データを確認する');
        await tap(tester, excludeAll ? '除外する' : '取り込む');
        if (!excludeAll) await tap(tester, '取り込む');
        await tap(tester, '最終確認へ');
        await tap(tester, excludeAll ? '全件除外を確定する' : '確認して実行する');
        await tap(tester, '通常利用へ進む');
        expect(await db.hasCompletedLegacyIosMigration(), isTrue);
        expect(
          await db.listDrafts(DraftStatus.active),
          hasLength(excludeAll ? 0 : 1),
        );
      },
      variant: ios,
    );
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
    testWidgets('settings hide rescue off iOS', (tester) async {
      await launch(tester);
      await tester.tap(find.byTooltip('メニュー'));
      await tester.pumpAndSettle();
      await tap(tester, '設定');
      expect(find.text(_openRescue), findsNothing);
      expect(nativeCalls, isEmpty);
    }, variant: TargetPlatformVariant({platform}));
  }
}
