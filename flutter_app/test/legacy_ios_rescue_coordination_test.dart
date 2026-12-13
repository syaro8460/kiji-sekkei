import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor, TransactionExecutor;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/models/article_draft.dart';
import 'package:flutter_app/models/article_template.dart';
import 'package:flutter_app/storage/article_database.dart';
import 'package:flutter_app/storage/legacy_ios_migration.dart';
import 'package:flutter_app/storage/legacy_ios_rescue_pending.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _channel = MethodChannel('kijisekkei/legacy_ios_migration');
const _legacyId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _draftId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

const _emptyMigration = {
  'applicable': true,
  'version': 1,
  'outcome': 'empty',
  'drafts': <Object>[],
  'templates': <Object>[],
};

const _emptyRescue = {
  'applicable': true,
  'version': 1,
  'swiftDataArticles': {'status': 'available', 'candidates': <Object>[]},
  'userDefaultsArticles': {'status': 'available', 'candidates': <Object>[]},
  'userDefaultsTemplates': {'status': 'available', 'candidates': <Object>[]},
  'legacyCompletionFlag': {'status': 'missing'},
};

final class _PauseReceipt extends QueryInterceptor {
  final reached = Completer<void>();
  final release = Completer<void>();
  bool armed = false;
  bool failCommitAcknowledgement = false;
  bool failReceiptCommitAcknowledgement = false;

  @override
  Future<void> commitTransaction(TransactionExecutor transaction) async {
    await transaction.send();
    if (failCommitAcknowledgement) {
      failCommitAcknowledgement = false;
      throw StateError('injected lost commit acknowledgement');
    }
  }

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String sql,
    List<Object?> args,
  ) async {
    final result = await executor.runInsert(sql, args);
    if (failReceiptCommitAcknowledgement &&
        sql.contains('migration_receipts')) {
      failReceiptCommitAcknowledgement = false;
      failCommitAcknowledgement = true;
    }
    if (armed && sql.contains('migration_receipts')) {
      armed = false;
      reached.complete();
      await release.future;
    }
    return result;
  }
}

final class _AwaitAutoWrite extends ArticleDatabase {
  _AwaitAutoWrite(super.executor);

  final arrived = Completer<void>();
  final proceed = Completer<void>();

  @override
  Future<bool> importLegacyIosData(
    List<ArticleDraft> drafts,
    List<ArticleTemplate> templates,
  ) async {
    arrived.complete();
    await proceed.future;
    return super.importLegacyIosData(drafts, templates);
  }
}

Matcher _migrationFailure(String code) => isA<LegacyIosMigrationFailure>()
    .having((error) => error.stage, 'stage', LegacyIosMigrationStage.database)
    .having((error) => error.code, 'code', code);

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late ArticleDatabase left;
  late ArticleDatabase right;
  late LegacyMigrationAccess manualAccess;
  late _PauseReceipt pause;
  late File file;

  setUp(() async {
    final old = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = old);
    final dir = await Directory.systemTemp.createTemp();
    file = File('${dir.path}/rescue.sqlite');
    pause = _PauseReceipt();
    left = ArticleDatabase(NativeDatabase(file).interceptWith(pause));
    right = ArticleDatabase(NativeDatabase(file));
    addTearDown(() async {
      messenger.setMockMethodCallHandler(_channel, null);
      await left.close();
      await right.close();
      await dir.delete(recursive: true);
    });
    await left.customSelect('PRAGMA journal_mode=WAL').get();
    await right.hasCompletedLegacyIosMigration();
    manualAccess = right.holdNormalWritesForLegacyMigration();
  });

  void standardBridge() => messenger.setMockMethodCallHandler(
    _channel,
    (call) async => call.method == 'read' ? _emptyMigration : _emptyRescue,
  );

  test(
    'unregistered and invalidated IDs never trigger candidate retrieval',
    () async {
      standardBridge();
      final request = (await right.prepareLegacyIosRescue())!.createRequest(
        selections: {},
      );
      messenger.setMockMethodCallHandler(
        _channel,
        (_) => throw StateError('source read'),
      );
      expect(
        (await right.executeLegacyIosRescue(manualAccess, request)).status,
        RescueExecutionStatus.databaseFailure,
      );
      expect(
        (await right.registerRescueAttempt(manualAccess, request.runId)).status,
        RescueAttemptStatus.registered,
      );
      await right.invalidateRescueAttempt(manualAccess, request.runId);
      expect(
        (await right.executeLegacyIosRescue(manualAccess, request)).status,
        RescueExecutionStatus.databaseFailure,
      );
      expect(await left.listRescueRuns(), isEmpty);
    },
  );

  test(
    'lost registration acknowledgement is reconciled without a new request',
    () async {
      final access = left.holdNormalWritesForLegacyMigration();
      pause.failCommitAcknowledgement = true;
      final result = await left.registerRescueAttempt(access, _legacyId);
      expect(result.status, RescueAttemptStatus.uncertain);
      final evidence = await right.readRescueResumeEvidence();
      expect(evidence.outstanding.status, RescueAttemptStatus.pending);
      expect(evidence.outstanding.attempt?.id, _legacyId);
      expect(
        (await right.registerRescueAttempt(manualAccess, _draftId)).status,
        RescueAttemptStatus.outstanding,
      );
      expect(await right.listRescueRuns(), isEmpty);
    },
  );

  test(
    'manual pending blocks auto before bridge reads or receipt writes',
    () async {
      await right.registerRescueAttempt(manualAccess, _legacyId);
      var calls = 0;
      messenger.setMockMethodCallHandler(_channel, (_) async {
        calls++;
        return _emptyMigration;
      });
      await expectLater(
        migrateLegacyIosData(left),
        throwsA(_migrationFailure('legacy_rescue_pending')),
      );
      expect(calls, 0);
      expect(await left.hasCompletedLegacyIosMigration(), isFalse);
    },
  );

  for (final manualCommits in [true, false]) {
    test(
      'manual registration while automatic native read awaits (commit=$manualCommits)',
      () async {
        standardBridge();
        final request = (await right.prepareLegacyIosRescue())!.createRequest(
          selections: {},
        );
        final reading = Completer<void>();
        final reply = Completer<Map<String, Object?>>();
        messenger.setMockMethodCallHandler(_channel, (call) async {
          if (call.method != 'read') return _emptyRescue;
          reading.complete();
          return reply.future;
        });
        final automatic = migrateLegacyIosData(left);
        final observed = manualCommits
            ? expectLater(
                automatic,
                completion(LegacyIosMigrationOutcome.completedByRescue),
              )
            : expectLater(
                automatic,
                throwsA(_migrationFailure('legacy_rescue_pending')),
              );
        await reading.future;
        try {
          await right.registerRescueAttempt(manualAccess, request.runId);
          if (manualCommits) {
            expect(
              (await right.executeLegacyIosRescue(
                manualAccess,
                request,
              )).status,
              RescueExecutionStatus.committed,
            );
          }
        } finally {
          reply.complete(_emptyMigration);
          await observed;
        }
        expect(await left.hasCompletedLegacyIosMigration(), manualCommits);
        expect(await left.listRescueRuns(), hasLength(manualCommits ? 1 : 0));
      },
    );
  }

  test('manual registration after automatic preflight is rechecked inside the write transaction', () async {
    standardBridge();
    await left.close();
    final waiting = _AwaitAutoWrite(NativeDatabase(file));
    left = waiting;
    final automatic = migrateLegacyIosData(waiting);
    final completion = expectLater(
      automatic,
      throwsA(_migrationFailure('legacy_rescue_pending')),
    );
    await waiting.arrived.future;
    try {
      expect(
        (await right.registerRescueAttempt(manualAccess, _legacyId)).status,
        RescueAttemptStatus.registered,
      );
    } finally {
      waiting.proceed.complete();
      await completion;
    }
    expect(await left.hasCompletedLegacyIosMigration(), isFalse);
    expect(await left.listRescueRuns(), isEmpty);
  });

  test(
    'automatic write lock and subsequent receipt force manual revalidation',
    () async {
      standardBridge();
      final request = (await right.prepareLegacyIosRescue())!.createRequest(
        selections: {},
      );
      pause.armed = true;
      final automatic = migrateLegacyIosData(left);
      await pause.reached.future;
      try {
        final blocked = await right.registerRescueAttempt(
          manualAccess,
          request.runId,
        );
        expect(
          blocked.status,
          anyOf(
            RescueAttemptStatus.busy,
            RescueAttemptStatus.uncertain,
            RescueAttemptStatus.readFailed,
          ),
        );
      } finally {
        pause.release.complete();
        expect(await automatic, LegacyIosMigrationOutcome.empty);
      }
      expect(
        (await right.registerRescueAttempt(manualAccess, request.runId)).status,
        RescueAttemptStatus.registered,
      );
      expect(
        (await right.executeLegacyIosRescue(manualAccess, request)).status,
        RescueExecutionStatus.reviewRequired,
      );
      expect(await left.listRescueRuns(), isEmpty);
      expect(await left.hasCompletedLegacyIosMigration(), isTrue);
    },
  );

  test(
    'automatic receipt failure leaves data unchanged and allows manual rescue',
    () async {
      standardBridge();
      await left.customStatement("""
      CREATE TRIGGER block_auto_receipt BEFORE INSERT ON migration_receipts
      BEGIN SELECT RAISE(ABORT, 'injected'); END
    """);
      await expectLater(
        migrateLegacyIosData(left),
        throwsA(_migrationFailure('legacy_receipt_write_failed')),
      );
      expect(await left.hasCompletedLegacyIosMigration(), isFalse);
      await left.customStatement('DROP TRIGGER block_auto_receipt');
      final request = (await right.prepareLegacyIosRescue())!.createRequest(
        selections: {},
      );
      await right.registerRescueAttempt(manualAccess, request.runId);
      expect(
        (await right.executeLegacyIosRescue(manualAccess, request)).status,
        RescueExecutionStatus.committed,
      );
    },
  );

  test('old request invalidated by other connection during native read cannot commit', () async {
    standardBridge();
    final request = (await right.prepareLegacyIosRescue())!.createRequest(
      selections: {},
    );
    await right.registerRescueAttempt(manualAccess, request.runId);
    final reading = Completer<void>();
    final resume = Completer<Map<String, Object?>>();
    messenger.setMockMethodCallHandler(_channel, (_) {
      reading.complete();
      return resume.future;
    });
    final executing = right.executeLegacyIosRescue(manualAccess, request);
    await reading.future;
    final recovery = left.holdNormalWritesForLegacyMigration();
    try {
      expect(
        (await left.invalidateRescueAttempt(recovery, request.runId)).status,
        RescueAttemptStatus.invalidated,
      );
    } finally {
      resume.complete(_emptyRescue);
      expect((await executing).status, RescueExecutionStatus.databaseFailure);
    }
    expect(await left.listDrafts(DraftStatus.active), isEmpty);
    expect(await left.listCustomTemplates(), isEmpty);
    expect(await left.listRescueRuns(), isEmpty);
    expect(await left.hasCompletedLegacyIosMigration(), isFalse);
  });

  test(
    'loss of the rescue COMMIT response replays the same durable result',
    () async {
      standardBridge();
      final access = left.holdNormalWritesForLegacyMigration();
      final request = (await left.prepareLegacyIosRescue())!.createRequest(
        selections: {},
      );
      await left.registerRescueAttempt(access, request.runId);
      pause.failReceiptCommitAcknowledgement = true;
      final outcome = await left.executeLegacyIosRescue(access, request);
      expect(outcome.status, RescueExecutionStatus.replayed);
      expect(outcome.run?.id, request.runId);
      expect(
        (await right.readRescueAttempt(request.runId)).status,
        RescueAttemptStatus.committed,
      );
      expect((await right.listRescueRuns()).single.id, request.runId);
      expect(await right.hasCompletedLegacyIosMigration(), isTrue);
    },
  );

  test(
    'SQLite-only orphan and lost marker are found across a new connection',
    () async {
      standardBridge();
      final marker = LegacyIosRescuePending();
      final request = (await right.prepareLegacyIosRescue())!.createRequest(
        selections: {},
      );
      await right.registerRescueAttempt(manualAccess, request.runId);
      await left.close();
      left = ArticleDatabase(NativeDatabase(file));
      final orphan = await marker.inspect(left);
      expect(orphan.markerId, isNull);
      expect(orphan.outstanding.attempt?.id, request.runId);
      expect(orphan.outstanding.status, RescueAttemptStatus.pending);
      expect(
        (await right.executeLegacyIosRescue(manualAccess, request)).status,
        RescueExecutionStatus.committed,
      );
      final result = await marker.inspect(left);
      expect(result.markerId, isNull);
      expect(result.outstanding.status, RescueAttemptStatus.committed);
      expect(
        (await left.findLegacyIosRescueResult(result.outstanding.attempt!.id))!
            .run!
            .id,
        request.runId,
      );
      expect(await left.listRescueRuns(), hasLength(1));
    },
  );

  test(
    'a legacy marker and different SQLite attempt are independently classified',
    () async {
      standardBridge();
      final marker = LegacyIosRescuePending();
      await marker.save(_legacyId);
      final request = (await right.prepareLegacyIosRescue())!.createRequest(
        selections: {},
      );
      await right.registerRescueAttempt(manualAccess, request.runId);
      final conflict = await marker.inspect(left);
      expect(conflict.markerId, _legacyId);
      expect(conflict.marker?.status, RescueAttemptStatus.missing);
      expect(conflict.outstanding.attempt?.id, request.runId);
      expect(
        (await right.invalidateLegacyRescueId(manualAccess, _legacyId)).status,
        RescueAttemptStatus.invalidated,
      );
      expect(
        (await marker.inspect(left)).outstanding.attempt?.id,
        request.runId,
      );
      expect(await marker.read(), _legacyId);
    },
  );

  test(
    'automatic import late approval leaves an older draft unchanged',
    () async {
      standardBridge();
      await left.saveDraft(
        ArticleDraft(
          id: _draftId,
          title: '既存',
          articleType: '日記',
          questions: [],
        ),
      );
      await right.registerRescueAttempt(manualAccess, _legacyId);
      final prior = (await left.listDrafts(DraftStatus.active)).single.toJson();
      await expectLater(
        left.importLegacyIosData([
          ArticleDraft(
            id: _draftId,
            title: '別の内容',
            articleType: '日記',
            questions: [],
          ),
        ], []),
        throwsA(isA<LegacyIosImportFailure>()),
      );
      expect(
        (await left.listDrafts(DraftStatus.active)).single.toJson(),
        prior,
      );
      expect(await left.hasCompletedLegacyIosMigration(), isFalse);
    },
  );
}
