import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_app/models/article_draft.dart';
import 'package:flutter_app/models/article_template.dart';
import 'package:flutter_app/storage/article_database.dart';
import 'package:flutter_app/storage/rescue_history.dart';
import 'package:flutter_test/flutter_test.dart';
// Exercise raw connections using the SQLite engine pinned by Drift.
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart';

const _first = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _second = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _third = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
final _now = DateTime.utc(2026, 12, 13);

Future<RescueCompletion> _commit(
  ArticleDatabase db,
  LegacyMigrationAccess access,
  String id, {
  Future<void> Function()? write,
}) => access.runMigration(
  () => db.commitRescueRun(
    runId: id,
    kind: RescueRunKind.initial,
    recordedAt: _now,
    decisions: [
      if (write != null)
        RescueDecision(
          candidate: RescueCandidate(
            kind: RescueDataKind.article,
            source: RescueSource.swiftData,
            originalId: _third,
            fingerprint: RescueFingerprint.sourceV1(RescueDataKind.article, {
              'title': '保管',
            }),
          ),
          disposition: RescueDisposition.originalId,
          targetId: _third,
        ),
    ],
    persistAndVerifyTargets: write ?? () async {},
  ),
);

Future<void> _seedV3(File file, {bool conflictingTrigger = false}) async {
  final current = ArticleDatabase(NativeDatabase(file));
  await current.saveDraft(
    ArticleDraft(
      id: _first,
      title: '既存記事',
      articleType: '日記',
      questions: ['問い'],
      answers: {'問い': '答え'},
      tags: ['移行前'],
      updatedAt: _now,
      status: DraftStatus.trashed,
      deletedAt: _now,
    ),
  );
  await current.saveCustomTemplate(
    ArticleTemplate(id: _second, name: '既存テンプレート', questions: ['質問']),
  );
  await current.close();
  final legacy = sqlite3.open(file.path);
  try {
    legacy.execute('DROP TRIGGER rescue_run_insert_guard');
    legacy.execute('DROP TRIGGER rescue_receipt_pending_guard');
    legacy.execute('DROP TABLE rescue_attempts');
    legacy.execute('PRAGMA user_version = 3');
    legacy.execute(
      "INSERT INTO rescue_runs VALUES (?, 'initial', 'empty', 0, ?)",
      [_first, _now.microsecondsSinceEpoch],
    );
    legacy.execute("INSERT INTO migration_receipts VALUES ('swiftui-ios-1.0')");
    if (conflictingTrigger) {
      legacy.execute('''
        CREATE TRIGGER rescue_receipt_pending_guard AFTER INSERT ON drafts
        BEGIN SELECT 1; END
      ''');
    }
  } finally {
    legacy.close();
  }
}

void main() {
  group('schema and runtime constraints', () {
    late ArticleDatabase db;
    late LegacyMigrationAccess access;
    setUp(() {
      db = ArticleDatabase(NativeDatabase.memory());
      access = db.holdNormalWritesForLegacyMigration();
      addTearDown(db.close);
    });

    Future<void> sql(String statement, [List<Object?> args = const []]) =>
        access.runMigration(() => db.customStatement(statement, args));

    test(
      'fresh v4 enables foreign keys and installs the deferred run reference',
      () async {
        final version = await db.readRescueAttempt(_first);
        expect(version.status, RescueAttemptStatus.missing);
        access.allowNormalWrites();
        expect(
          (await db.customSelect('PRAGMA user_version').getSingle())
              .data
              .values
              .single,
          4,
        );
        expect(
          (await db.customSelect('PRAGMA foreign_keys').getSingle())
              .data
              .values
              .single,
          1,
        );
        final table = await db
            .customSelect(
              "SELECT sql FROM sqlite_master WHERE name = 'rescue_attempts'",
            )
            .getSingle();
        expect(
          table.read<String>('sql'),
          contains('DEFERRABLE INITIALLY DEFERRED'),
        );
      },
    );

    test(
      'registration, one outstanding slot, invalidation and ID non-reuse',
      () async {
        expect(
          (await db.registerRescueAttempt(access, _first)).status,
          RescueAttemptStatus.registered,
        );
        expect(
          (await db.registerRescueAttempt(access, _first)).status,
          RescueAttemptStatus.pending,
        );
        expect(
          (await db.registerRescueAttempt(access, _second)).status,
          RescueAttemptStatus.outstanding,
        );
        expect((await db.readOutstandingRescueAttempt()).attempt?.id, _first);
        expect(
          (await db.acknowledgeRescueAttempt(access, _first)).status,
          RescueAttemptStatus.pending,
        );
        expect(
          (await db.invalidateRescueAttempt(access, _first)).status,
          RescueAttemptStatus.invalidated,
        );
        expect(
          (await db.acknowledgeRescueAttempt(access, _first)).status,
          RescueAttemptStatus.invalidated,
        );
        expect(
          (await db.registerRescueAttempt(access, _first)).status,
          RescueAttemptStatus.invalidated,
        );
        expect(
          (await db.registerRescueAttempt(access, _second)).status,
          RescueAttemptStatus.registered,
        );
        expect(await db.listRescueRuns(), isEmpty);
        expect(await db.hasCompletedLegacyIosMigration(), isFalse);
      },
    );

    test(
      'committed record is immutable and acknowledgement keeps its first time',
      () async {
        await db.registerRescueAttempt(access, _first, now: _now);
        expect(await _commit(db, access, _first), RescueCompletion.empty);
        expect(
          (await db.invalidateRescueAttempt(access, _first)).status,
          RescueAttemptStatus.committed,
        );
        expect(
          (await db.registerRescueAttempt(access, _second)).status,
          RescueAttemptStatus.outstanding,
        );
        await expectLater(
          sql(
            "UPDATE rescue_attempts SET state='pending', committed_run_id=NULL",
          ),
          throwsA(anything),
        );
        final time = _now.add(const Duration(seconds: 1));
        for (final at in [time, time.add(const Duration(seconds: 1))]) {
          final ack = await db.acknowledgeRescueAttempt(
            access,
            _first,
            now: at,
          );
          expect(ack.status, RescueAttemptStatus.acknowledged);
          expect(
            ack.attempt?.acknowledgedAtMicros,
            time.microsecondsSinceEpoch,
          );
        }
        await expectLater(
          sql('UPDATE rescue_attempts SET acknowledged_at_micros=NULL'),
          throwsA(anything),
        );
        expect(
          (await db.registerRescueAttempt(access, _second)).status,
          RescueAttemptStatus.registered,
        );
        expect(await db.hasCompletedLegacyIosMigration(), isTrue);
        expect((await db.listRescueRuns()).single.id, _first);
      },
    );

    test('SQL rejects invalid shape and state mutation through UPSERT or REPLACE', () async {
      await db.registerRescueAttempt(access, _first);
      for (final (statement, args) in <(String, List<Object?>)>[
        (
          "INSERT INTO rescue_attempts VALUES ('not-a-uuid','invalidated',NULL,0,0,NULL)",
          [],
        ),
        (
          "INSERT INTO rescue_attempts VALUES (?,'running',NULL,0,0,NULL)",
          [_second],
        ),
        (
          "INSERT INTO rescue_attempts VALUES (?,'invalidated',?,0,0,NULL)",
          [_second, _second],
        ),
        (
          "INSERT INTO rescue_attempts VALUES (?,'invalidated',NULL,0,0,1)",
          [_second],
        ),
        (
          "UPDATE rescue_attempts SET state='committed',committed_run_id=NULL",
          [],
        ),
        ('DELETE FROM rescue_attempts', []),
        ('UPDATE rescue_attempts SET id=?', [_second]),
        (
          "INSERT OR REPLACE INTO rescue_attempts VALUES (?,'pending',NULL,0,0,NULL)",
          [_second],
        ),
        (
          "INSERT INTO rescue_attempts VALUES (?,'pending',NULL,0,0,NULL) ON CONFLICT(id) DO UPDATE SET state='pending'",
          [_first],
        ),
      ]) {
        await expectLater(sql(statement, args), throwsA(anything));
      }
      await db.invalidateRescueAttempt(access, _first);
      await expectLater(
        sql(
          "INSERT OR REPLACE INTO rescue_attempts VALUES (?,'pending',NULL,0,0,NULL)",
          [_first],
        ),
        throwsA(anything),
      );
      await expectLater(
        sql("UPDATE rescue_attempts SET state='pending'"),
        throwsA(anything),
      );
      expect(
        (await db.readRescueAttempt(_first)).status,
        RescueAttemptStatus.invalidated,
      );
    });

    test('committed-only transaction, unregistered and invalidated history all fail', () async {
      const run =
          "INSERT INTO rescue_runs VALUES (?, 'initial', 'empty', 0, 0)";
      await expectLater(sql(run, [_first]), throwsA(anything));
      await expectLater(_commit(db, access, _first), throwsFormatException);
      await db.registerRescueAttempt(access, _first);
      await expectLater(
        access.runMigration(
          () => db.transaction(() async {
            await db.customStatement(
              "UPDATE rescue_attempts SET state='committed', committed_run_id=id WHERE id=?",
              [_first],
            );
          }),
        ),
        throwsA(anything),
      );
      expect(
        (await db.readRescueAttempt(_first)).status,
        RescueAttemptStatus.pending,
      );
      await db.invalidateRescueAttempt(access, _first);
      await expectLater(sql(run, [_first]), throwsA(anything));
      await expectLater(_commit(db, access, _first), throwsFormatException);
      expect(await db.listRescueRuns(), isEmpty);
      expect(await db.hasCompletedLegacyIosMigration(), isFalse);
    });

    test(
      'legacy tombstone preserves data and prevents an old writer',
      () async {
        await sql(
          "INSERT INTO drafts VALUES (?, '既存', '日記', '[]', '{}', '[\"タグ\"]', 1, 'trashed', 2)",
          [_first],
        );
        final before = await db.readBackupData();
        expect(
          (await db.invalidateLegacyRescueId(access, _second)).status,
          RescueAttemptStatus.invalidated,
        );
        await expectLater(
          sql("INSERT INTO rescue_runs VALUES (?, 'initial', 'empty', 0, 0)", [
            _second,
          ]),
          throwsA(anything),
        );
        expect(
          (await db.readBackupData()).drafts.single.toJson(),
          before.drafts.single.toJson(),
        );
        expect(await db.listRescueRuns(), isEmpty);
        expect(await db.hasCompletedLegacyIosMigration(), isFalse);
      },
    );

    test(
      'automatic receipt cannot overtake a pending manual request',
      () async {
        await db.registerRescueAttempt(access, _first);
        await expectLater(
          access.runMigration(() => db.importLegacyIosData([], [])),
          throwsA(anything),
        );
        expect(await db.hasCompletedLegacyIosMigration(), isFalse);
        expect(
          (await db.readRescueAttempt(_first)).status,
          RescueAttemptStatus.pending,
        );
        await _commit(db, access, _first);
        expect(await db.hasCompletedLegacyIosMigration(), isTrue);
      },
    );

    test('backup restore preserves invalidation records', () async {
      await db.invalidateLegacyRescueId(access, _first);
      final backup = await db.readBackupData();
      access.allowNormalWrites();
      await db.restoreBackupData(backup);
      expect(
        (await db.readRescueAttempt(_first)).status,
        RescueAttemptStatus.invalidated,
      );
    });
  });

  test('DB read failure never becomes missing', () async {
    final db = ArticleDatabase(NativeDatabase.memory());
    await db.readRescueAttempt(_first);
    await db.close();
    expect(
      (await db.readRescueAttempt(_first)).status,
      RescueAttemptStatus.readFailed,
    );
    expect(
      (await db.readOutstandingRescueAttempt()).status,
      RescueAttemptStatus.readFailed,
    );
  });

  for (final failUpgrade in [false, true]) {
    test(
      'v3 upgrade preserves existing history and rolls back DDL on failure ($failUpgrade)',
      () async {
        final dir = await Directory.systemTemp.createTemp();
        final file = File('${dir.path}/rescue.sqlite');
        await _seedV3(file, conflictingTrigger: failUpgrade);
        final db = ArticleDatabase(NativeDatabase(file));
        addTearDown(() async {
          await db.close();
          await dir.delete(recursive: true);
        });
        if (failUpgrade) {
          expect(
            (await db.readRescueAttempt(_first)).status,
            RescueAttemptStatus.readFailed,
          );
          final raw = sqlite3.open(file.path);
          try {
            expect(raw.select('PRAGMA user_version').single.values.single, 3);
            expect(
              raw.select(
                "SELECT name FROM sqlite_master WHERE name='rescue_attempts'",
              ),
              isEmpty,
            );
            expect(
              raw.select('SELECT id FROM rescue_runs').single['id'],
              _first,
            );
            expect(
              raw.select('SELECT title FROM drafts').single['title'],
              '既存記事',
            );
            expect(
              raw.select('SELECT id FROM migration_receipts').single['id'],
              'swiftui-ios-1.0',
            );
          } finally {
            raw.close();
          }
        } else {
          final access = db.holdNormalWritesForLegacyMigration();
          expect(
            (await db.readRescueAttempt(_first)).status,
            RescueAttemptStatus.committed,
          );
          expect(
            (await db.invalidateLegacyRescueId(access, _first)).attempt,
            isNull,
          );
          expect((await db.findLegacyIosRescueResult(_first))!.run!.id, _first);
          expect((await db.listDrafts(DraftStatus.trashed)).single.tags, [
            '移行前',
          ]);
          expect((await db.listCustomTemplates()).single.name, '既存テンプレート');
          expect(await db.hasCompletedLegacyIosMigration(), isTrue);
        }
      },
    );
  }

  test('overlapping opens never leave a partial v4 upgrade', () async {
    final dir = await Directory.systemTemp.createTemp();
    final file = File('${dir.path}/rescue.sqlite');
    await _seedV3(file);
    final left = ArticleDatabase(NativeDatabase(file));
    final right = ArticleDatabase(NativeDatabase(file));
    addTearDown(() async {
      await left.close();
      await right.close();
      await dir.delete(recursive: true);
    });
    final opens = await Future.wait([
      left.readRescueAttempt(_first),
      right.readRescueAttempt(_first),
    ]);
    expect(
      opens.where((result) => result.status == RescueAttemptStatus.committed),
      isNotEmpty,
    );
    expect(
      opens.map((result) => result.status),
      everyElement(
        anyOf(RescueAttemptStatus.committed, RescueAttemptStatus.readFailed),
      ),
    );
    final raw = sqlite3.open(file.path);
    try {
      expect(raw.select('PRAGMA user_version').single.values.single, 4);
      expect(
        raw.select(
          "SELECT name FROM sqlite_master WHERE name='rescue_run_insert_guard'",
        ),
        hasLength(1),
      );
      expect(raw.select('SELECT id FROM rescue_runs').single['id'], _first);
    } finally {
      raw.close();
    }
  });

  test('inconsistent history is not treated as an absent request', () async {
    final dir = await Directory.systemTemp.createTemp();
    final file = File('${dir.path}/rescue.sqlite');
    final db = ArticleDatabase(NativeDatabase(file));
    addTearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
    final access = db.holdNormalWritesForLegacyMigration();
    await db.registerRescueAttempt(access, _first);
    final raw = sqlite3.open(file.path);
    try {
      // Deliberately simulate corrupt state from an external, non-Drift writer.
      raw.execute('PRAGMA foreign_keys=OFF');
      raw.execute(
        "UPDATE rescue_attempts SET state='committed',committed_run_id=id",
      );
    } finally {
      raw.close();
    }
    expect(
      (await db.readRescueAttempt(_first)).status,
      RescueAttemptStatus.inconsistent,
    );
    expect(
      (await db.acknowledgeRescueAttempt(access, _first)).status,
      RescueAttemptStatus.inconsistent,
    );
    expect(
      (await db.invalidateRescueAttempt(access, _first)).status,
      RescueAttemptStatus.inconsistent,
    );
  });

  test(
    'stale WAL snapshot cannot write after legacy invalidation commits',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      final file = File('${dir.path}/rescue.sqlite');
      final db = ArticleDatabase(NativeDatabase(file));
      await db.customSelect('PRAGMA journal_mode=WAL').get();
      final access = db.holdNormalWritesForLegacyMigration();
      final raw = sqlite3.open(file.path);
      addTearDown(() async {
        raw.close();
        await db.close();
        await dir.delete(recursive: true);
      });
      const insert =
          "INSERT INTO rescue_runs VALUES (?, 'initial', 'empty', 0, 0)";
      raw.execute('BEGIN DEFERRED');
      expect(raw.select('SELECT id FROM rescue_runs'), isEmpty);
      expect(
        (await db.invalidateLegacyRescueId(access, _first)).status,
        RescueAttemptStatus.invalidated,
      );
      expect(
        () => raw.execute(insert, [_first]),
        throwsA(isA<SqliteException>()),
      );
      raw.execute('ROLLBACK');
      expect(
        () => raw.execute(insert, [_first]),
        throwsA(isA<SqliteException>()),
      );
      expect(
        (await db.readRescueAttempt(_first)).status,
        RescueAttemptStatus.invalidated,
      );
      expect(await db.hasCompletedLegacyIosMigration(), isFalse);
    },
  );

  group('independent SQLite connections', () {
    late ArticleDatabase left;
    late ArticleDatabase right;
    late LegacyMigrationAccess firstAccess;
    late LegacyMigrationAccess secondAccess;
    setUp(() async {
      final dir = await Directory.systemTemp.createTemp();
      final file = File('${dir.path}/rescue.sqlite');
      left = ArticleDatabase(NativeDatabase(file));
      right = ArticleDatabase(NativeDatabase(file));
      addTearDown(() async {
        await left.close();
        await right.close();
        await dir.delete(recursive: true);
      });
      await left.customSelect('PRAGMA journal_mode=WAL').get();
      await right.readRescueAttempt(_first);
      firstAccess = left.holdNormalWritesForLegacyMigration();
      secondAccess = right.holdNormalWritesForLegacyMigration();
    });

    test(
      'one registration wins and repeated invalidation never restores an ID',
      () async {
        final results = await Future.wait([
          left.registerRescueAttempt(firstAccess, _first),
          right.registerRescueAttempt(secondAccess, _second),
        ]);
        expect(
          results.where((r) => r.status == RescueAttemptStatus.registered),
          hasLength(1),
        );
        final id = (await right.readOutstandingRescueAttempt()).attempt!.id;
        await Future.wait([
          left.invalidateRescueAttempt(firstAccess, id),
          right.invalidateRescueAttempt(secondAccess, id),
        ]);
        expect(
          (await left.readRescueAttempt(id)).status,
          RescueAttemptStatus.invalidated,
        );
        await expectLater(
          _commit(left, firstAccess, id),
          throwsFormatException,
        );
        expect(await right.listRescueRuns(), isEmpty);
      },
    );

    for (final rollback in [true, false]) {
      test(
        'contended invalidation is reconciled after writer finishes (rollback=$rollback)',
        () async {
          await left.registerRescueAttempt(firstAccess, _first);
          final writing = Completer<void>();
          final release = Completer<void>();
          final commit = _commit(
            left,
            firstAccess,
            _first,
            write: () async {
              await left.customStatement(
                "INSERT INTO drafts VALUES (?, '保管', '日記', '[]', '{}', '[]', 0, 'active', NULL)",
                [_third],
              );
              writing.complete();
              await release.future;
              if (rollback) throw const FormatException('injected');
            },
          );
          final completion = rollback
              ? expectLater(commit, throwsFormatException)
              : expectLater(commit, completes);
          await writing.future;
          try {
            final blocked = await right.invalidateRescueAttempt(
              secondAccess,
              _first,
            );
            expect(
              blocked.status,
              anyOf(
                RescueAttemptStatus.uncertain,
                RescueAttemptStatus.readFailed,
              ),
            );
            expect(await right.listRescueRuns(), isEmpty);
          } finally {
            release.complete();
            await completion;
          }
          final resolved = await right.invalidateRescueAttempt(
            secondAccess,
            _first,
          );
          expect(
            resolved.status,
            rollback
                ? RescueAttemptStatus.invalidated
                : RescueAttemptStatus.committed,
          );
          expect(
            await right.listDrafts(DraftStatus.active),
            hasLength(rollback ? 0 : 1),
          );
          expect(await right.listRescueRuns(), hasLength(rollback ? 0 : 1));
          expect(await right.hasCompletedLegacyIosMigration(), !rollback);
        },
      );
    }
  });
}
