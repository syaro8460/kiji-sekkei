import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart'
    show BatchedStatements, QueryExecutor, QueryInterceptor, ApplyInterceptor;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_app/models/article_draft.dart';
import 'package:flutter_app/models/article_template.dart';
import 'package:flutter_app/models/backup_data.dart';
import 'package:flutter_app/models/backup_manager.dart';
import 'package:flutter_app/models/trash_retention.dart';
import 'package:flutter_app/storage/article_database.dart';
import 'package:flutter_test/flutter_test.dart';

final now = DateTime.utc(2026, 11, 29, 12, 0, 0, 12, 34);
final cutoff = now.subtract(TrashRetention.duration);
const microsecond = Duration(microseconds: 1);

ArticleDraft article(
  int number,
  DateTime? deletedAt, {
  DraftStatus status = DraftStatus.trashed,
}) => ArticleDraft(
  id: '00000000-0000-4000-8000-${number.toString().padLeft(12, '0')}',
  title: 'article $number',
  articleType: '日記',
  questions: ['question'],
  answers: {'question': 'answer'},
  tags: ['tag'],
  updatedAt: now,
  status: status,
  deletedAt: deletedAt,
);

ArticleDatabase databaseFor(NativeDatabase executor) => ArticleDatabase(
  executor,
  trashClock: TrashClock(wallNow: () => now, elapsed: () => Duration.zero),
);

BackupData backup(List<ArticleDraft> articles) => BackupData(
  schemaVersion: 1,
  exportedAt: now,
  drafts: articles,
  templates: [],
);

class _TrashInterceptor extends QueryInterceptor {
  Future<void> Function(int)? afterDelete;
  Future<void> Function()? afterBatch;
  Future<void> Function()? beforeDelete;
  int deletes = 0;

  @override
  Future<int> runDelete(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    await beforeDelete?.call();
    final count = await super.runDelete(executor, statement, args);
    if (afterDelete case final callback?) await callback(deletes++);
    return count;
  }

  @override
  Future<void> runBatched(
    QueryExecutor executor,
    BatchedStatements statements,
  ) async {
    await super.runBatched(executor, statements);
    if (afterBatch case final callback?) await callback();
  }
}

void main() {
  late ArticleDatabase database;
  ArticleDatabase? closingDatabase;
  Future<void>? databaseClose;
  Directory? temporaryDirectory;

  Future<void> closeDatabase() {
    if (!identical(closingDatabase, database)) {
      closingDatabase = database;
      databaseClose = database.close();
    }
    return databaseClose!;
  }

  setUp(() {
    database = databaseFor(NativeDatabase.memory());
    closingDatabase = null;
    databaseClose = null;
    temporaryDirectory = null;
  });
  tearDown(() async {
    // Test-local callbacks close secondary connections before this runs.
    await closeDatabase();
    await temporaryDirectory?.delete(recursive: true);
  });

  test('only deletes eligible trash, preserving invalid timestamps and related data', () async {
    final expired = article(1, cutoff);
    final older = article(2, cutoff.subtract(microsecond));
    final recent = article(3, cutoff.add(microsecond));
    final active = article(4, cutoff, status: DraftStatus.active);
    final missing = article(5, null);
    final future = article(6, now.add(microsecond));
    final corruptText = article(7, cutoff);
    final corruptInteger = article(8, cutoff);
    for (final draft in [
      expired,
      older,
      recent,
      active,
      missing,
      future,
      corruptText,
      corruptInteger,
    ]) {
      await database.saveDraft(draft);
    }
    await database.customStatement(
      "UPDATE drafts SET deleted_at = 'invalid' WHERE id = ?",
      [corruptText.id],
    );
    await database.customStatement(
      'UPDATE drafts SET deleted_at = -9000000000000000000 WHERE id = ?',
      [corruptInteger.id],
    );
    final template = ArticleTemplate(
      id: active.id,
      name: 'template',
      questions: ['question'],
    );
    await database.saveCustomTemplate(template);
    expect((await database.removeExpiredTrash()).deletedCount, 2);
    expect(
      (await database.listDrafts(DraftStatus.active)).single.toJson(),
      active.toJson(),
    );
    final remaining = {
      for (final draft in await database.listDrafts(DraftStatus.trashed))
        draft.id: draft,
    };
    expect(
      remaining.keys,
      unorderedEquals([
        recent.id,
        missing.id,
        future.id,
        corruptText.id,
        corruptInteger.id,
      ]),
    );
    expect(remaining[recent.id]!.deletedAt, recent.deletedAt);
    expect(remaining[recent.id]!.questions, recent.questions);
    expect(remaining[recent.id]!.answers, recent.answers);
    expect(remaining[recent.id]!.tags, recent.tags);
    expect(remaining[corruptText.id]!.deletedAt, isNull);
    expect(remaining[corruptInteger.id]!.deletedAt, isNull);
    expect(
      (await database.listCustomTemplates()).single.toJson(),
      template.toJson(),
    );
    final confirmation = database.beginTrashDeletion(
      remaining[corruptText.id]!,
    );
    expect(await database.prepareTrashDeletion(confirmation), isTrue);
    expect(await database.deleteConfirmedTrash(confirmation), 1);
    database.endTrashDeletion(confirmation);
  });

  test('resolves restore and manual deletion races by commit order', () async {
    final restored = article(1, cutoff);
    final autoFirst = article(2, cutoff);
    final manualFirst = article(3, cutoff);
    final movedAgain = article(4, cutoff);
    final sameTimestamp = article(5, now);
    for (final draft in [
      restored,
      autoFirst,
      manualFirst,
      movedAgain,
      sameTimestamp,
    ]) {
      await database.saveDraft(draft);
    }
    final stale = database.beginTrashDeletion(movedAgain);
    expect(await database.prepareTrashDeletion(stale), isTrue);
    final identical = database.beginTrashDeletion(sameTimestamp);
    expect(await database.prepareTrashDeletion(identical), isTrue);
    final autoWins = database.beginTrashDeletion(autoFirst);
    expect(await database.prepareTrashDeletion(autoWins), isTrue);
    final manualWins = database.beginTrashDeletion(manualFirst);
    expect(await database.prepareTrashDeletion(manualWins), isTrue);
    expect(await database.restoreDraft(restored.id, now: now), 1);
    expect(await database.restoreDraft(movedAgain.id, now: now), 1);
    expect(await database.restoreDraft(sameTimestamp.id, now: now), 1);
    await database.moveToTrash(movedAgain.id, now: now);
    await database.moveToTrash(sameTimestamp.id, now: now);
    expect(await database.deleteConfirmedTrash(stale), 0);
    expect(await database.deleteConfirmedTrash(identical), 0);
    expect(await database.deleteConfirmedTrash(manualWins), 1);
    expect((await database.removeExpiredTrash()).deletedCount, 1);
    expect(await database.restoreDraft(autoFirst.id, now: now), 0);
    expect(await database.deleteConfirmedTrash(autoWins), 0);
    expect(
      (await database.listDrafts(DraftStatus.active)).single.deletedAt,
      isNull,
    );
    expect(
      (await database.listDrafts(DraftStatus.trashed)).map((draft) => draft.id),
      unorderedEquals([movedAgain.id, sameTimestamp.id]),
    );
    for (final confirmation in [stale, identical, autoWins, manualWins]) {
      database.endTrashDeletion(confirmation);
    }
  });

  test('shares in-flight cleanup and rolls back a failed DELETE', () async {
    await database.saveDraft(article(1, cutoff));
    final failing = article(2, cutoff);
    await database.saveDraft(failing);
    await database.customStatement(
      "CREATE TRIGGER fail_delete BEFORE DELETE ON drafts WHEN OLD.id = '${failing.id}' "
      "BEGIN SELECT RAISE(ABORT, 'forced failure'); END",
    );
    final first = database.removeExpiredTrash();
    final second = database.removeExpiredTrash();
    expect(identical(first, second), isTrue);
    await expectLater(first, throwsException);
    expect(await database.listDrafts(DraftStatus.trashed), hasLength(2));
    await database.customStatement('DROP TRIGGER fail_delete');
    expect((await database.removeExpiredTrash()).deletedCount, 2);
  });

  test('clock hold prevents automatic deletion while manual actions remain available', () async {
    var wall = now;
    final protected = article(1, cutoff.add(const Duration(hours: 1)));
    await closeDatabase();
    database = ArticleDatabase(
      NativeDatabase.memory(),
      trashClock: TrashClock(wallNow: () => wall, elapsed: () => Duration.zero),
    );
    await database.saveDraft(protected);
    await database.saveDraft(article(2, cutoff));
    wall = now.add(const Duration(days: 1));
    await expectLater(
      database.removeExpiredTrash(),
      throwsA(isA<TrashClockChanged>()),
    );
    expect(await database.restoreDraft(protected.id), 1);
    expect(await database.deletePermanently(article(2, cutoff).id), 1);
  });

  test('backup grace survives reopening and preserves other fields', () async {
    final directory = await Directory.systemTemp.createTemp('trash-backup-');
    temporaryDirectory = directory;
    final file = File('${directory.path}/articles.sqlite');
    final old = article(1, cutoff.subtract(const Duration(days: 2)));
    final recent = article(2, cutoff.add(const Duration(days: 2)));
    final active = article(3, cutoff, status: DraftStatus.active);
    final missing = article(4, null);
    final future = article(5, now.add(const Duration(days: 1)));
    await closeDatabase();
    final writer = databaseFor(NativeDatabase(file));
    try {
      await writer.restoreBackup(
        BackupManager().encode(backup([old, recent, active, missing, future])),
      );
    } finally {
      await writer.close();
    }

    database = databaseFor(NativeDatabase(file));
    expect(
      (await database.removeExpiredTrash(
        now: now.add(TrashRetention.duration).subtract(microsecond),
      )).deletedCount,
      0,
    );
    final restored = {
      for (final draft in await database.listDrafts(DraftStatus.trashed))
        draft.id: draft,
    };
    for (final draft in [old, recent]) {
      expect(restored[draft.id]!.deletedAt, now);
      expect(restored[draft.id]!.toJson(), {
        ...draft.toJson(),
        'deletedAt': restored[draft.id]!.toJson()['deletedAt'],
      });
      // JSON export retains whole seconds.
      expect(restored[draft.id]!.updatedAt, DateTime.utc(2026, 11, 29, 12));
    }
    expect(restored[missing.id]!.deletedAt, isNull);
    expect(restored[future.id]!.toJson(), future.toJson());
    expect(
      (await database.listDrafts(DraftStatus.active)).single.toJson(),
      active.toJson(),
    );
    expect(
      (await database.removeExpiredTrash(now: now.add(TrashRetention.duration)))
          .deletedCount,
      2,
    );
  });

  test(
    'queued cleanup cannot delete articles restored in a backup transaction',
    () async {
      final expired = article(1, cutoff);
      await database.saveDraft(expired);
      final confirmation = database.beginTrashDeletion(expired);
      expect(await database.prepareTrashDeletion(confirmation), isTrue);
      final transactionOpen = Completer<void>();
      final allowRestore = Completer<void>();
      final restore = database.transaction(() async {
        transactionOpen.complete();
        await allowRestore.future;
        await database.restoreBackupData(backup([expired]));
      });
      await transactionOpen.future;
      final cleanup = database.removeExpiredTrash();
      allowRestore.complete();
      await restore;
      expect((await cleanup).deletedCount, 0);
      expect(await database.deleteConfirmedTrash(confirmation), 0);
      database.endTrashDeletion(confirmation);
      expect(
        (await database.listDrafts(DraftStatus.trashed)).single.deletedAt,
        now,
      );
    },
  );

  test('invalid backup dates fail before replacing local data', () async {
    final existing = article(1, cutoff, status: DraftStatus.active);
    await database.saveDraft(existing);
    final incoming = article(2, cutoff);
    final invalid = {
      ...backup([incoming]).toJson(),
      'drafts': [
        {...incoming.toJson(), 'deletedAt': '2026-02-30T00:00:00Z'},
      ],
    };
    await expectLater(
      database.restoreBackup(utf8.encode(jsonEncode(invalid))),
      throwsFormatException,
    );
    expect(
      (await database.listDrafts(DraftStatus.active)).single.toJson(),
      existing.toJson(),
    );
  });

  test('native iOS keeps original trash dates and disables cleanup', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final expired = article(1, cutoff.subtract(microsecond));
    final originalDate = expired.deletedAt;
    await database.restoreBackupData(backup([expired]));
    expect((await database.removeExpiredTrash()).deletedCount, 0);
    expect(
      (await database.listDrafts(DraftStatus.trashed)).single.deletedAt,
      originalDate,
    );
  });
  for (final shift in [-31, 31]) {
    test(
      'clock shift of $shift days protects persisted dates and existing data',
      () async {
        await closeDatabase();
        final directory = await Directory.systemTemp.createTemp('trash-clock-');
        temporaryDirectory = directory;
        final file = File('${directory.path}/local.sqlite');
        var wall = now;
        database = ArticleDatabase(
          NativeDatabase(file),
          trashClock: TrashClock(
            wallNow: () => wall,
            elapsed: () => Duration.zero,
          ),
        );
        final active = article(1, null, status: DraftStatus.active);
        final existing = article(2, cutoff.add(microsecond));
        final incoming = article(3, now.subtract(const Duration(days: 80)));
        final template = ArticleTemplate(
          id: active.id,
          name: 'existing',
          questions: [],
        );
        await database.saveDraft(active);
        await database.saveDraft(existing);
        await database.saveCustomTemplate(template);
        wall = now.add(Duration(days: shift));
        await expectLater(
          database.moveToTrash(active.id),
          throwsA(isA<TrashClockChanged>()),
        );
        await expectLater(
          database.restoreBackupData(backup([incoming])),
          throwsA(isA<TrashClockChanged>()),
        );
        expect(
          (await database.listDrafts(DraftStatus.active)).single.toJson(),
          active.toJson(),
        );
        expect(
          (await database.listDrafts(DraftStatus.trashed)).single.deletedAt,
          existing.deletedAt,
        );
        expect(
          (await database.listCustomTemplates()).single.toJson(),
          template.toJson(),
        );
        expect(
          BackupManager().decode(await database.exportBackup()).drafts,
          hasLength(2),
        );
        await closeDatabase();

        database = databaseFor(NativeDatabase(file));
        expect((await database.removeExpiredTrash()).deletedCount, 0);
        expect(
          (await database.listDrafts(DraftStatus.active)).single.id,
          active.id,
        );
        expect(
          (await database.listDrafts(DraftStatus.trashed)).single.id,
          existing.id,
        );
        await database.moveToTrash(active.id);
        await database.restoreBackupData(backup([incoming]));
        expect(
          (await database.listDrafts(DraftStatus.trashed)).single.deletedAt,
          now,
        );
      },
    );
  }

  test('held clock allows undated trash and active articles, and allows all iOS restores', () async {
    await closeDatabase();
    var wall = now;
    database = ArticleDatabase(
      NativeDatabase.memory(),
      trashClock: TrashClock(wallNow: () => wall, elapsed: () => Duration.zero),
    );
    wall = now.add(const Duration(days: 31));
    final missing = article(1, null);
    final active = article(3, cutoff, status: DraftStatus.active);
    await database.restoreBackupData(backup([active]));
    expect(
      (await database.listDrafts(DraftStatus.active)).single.deletedAt,
      cutoff,
    );
    await database.restoreBackupData(backup([missing]));
    expect(
      (await database.listDrafts(DraftStatus.trashed)).single.deletedAt,
      isNull,
    );
    await database.restoreBackupData(backup([missing, active]));
    expect(database.trashClock.isHeld, isTrue);
    expect(
      (await database.listDrafts(DraftStatus.active)).single.deletedAt,
      cutoff,
    );
    expect(
      (await database.listDrafts(DraftStatus.trashed))
          .map((row) => row.deletedAt),
      [null],
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final expired = article(4, cutoff);
    await database.restoreBackupData(backup([expired]));
    expect(
      (await database.listDrafts(DraftStatus.trashed)).single.deletedAt,
      cutoff,
    );
  });

  for (final detectHold in [false, true]) {
    test('cleanup samples after a real DB wait (hold: $detectHold)', () async {
      await closeDatabase();
      var wall = now;
      database = ArticleDatabase(
        NativeDatabase.memory(),
        trashClock: TrashClock(
          wallNow: () => wall,
          elapsed: () => Duration.zero,
        ),
      );
      final nearExpiry = article(1, cutoff.add(microsecond));
      await database.saveDraft(nearExpiry);
      final active = article(2, null, status: DraftStatus.active);
      await database.saveDraft(active);
      final locked = Completer<void>();
      final release = Completer<void>();
      final transaction = database.transaction(() async {
        await database.customSelect('SELECT count(*) FROM drafts').getSingle();
        locked.complete();
        await release.future;
      });
      await locked.future;
      final startup = database.removeExpiredTrash();
      final move = detectHold ? database.moveToTrash(active.id) : null;
      wall = now.add(detectHold ? const Duration(hours: 1) : microsecond);
      if (detectHold) {
        final pending = expectLater(startup, throwsA(isA<TrashClockChanged>()));
        final pendingMove = expectLater(
          move!,
          throwsA(isA<TrashClockChanged>()),
        );
        await expectLater(
          database.removeExpiredTrash(refreshIfNewer: true),
          throwsA(isA<TrashClockChanged>()),
        );
        release.complete();
        await Future.wait([transaction, pending, pendingMove]);
        expect(
          (await database.listDrafts(DraftStatus.active)).single.toJson(),
          active.toJson(),
        );
        expect(
          (await database.listDrafts(DraftStatus.trashed)).single.toJson(),
          nearExpiry.toJson(),
        );
        final next = database.removeExpiredTrash();
        expect(identical(next, startup), isFalse);
        await expectLater(next, throwsA(isA<TrashClockChanged>()));
      } else {
        final trash = database.removeExpiredTrash(refreshIfNewer: true);
        release.complete();
        await transaction;
        expect((await startup).retention.now, wall);
        expect((await trash).retention.now, wall);
        expect(await database.listDrafts(DraftStatus.trashed), isEmpty);
      }
    });
  }

  test(
    'backup rolls back if the clock changes after replacement writes',
    () async {
      await closeDatabase();
      var wall = now;
      final interceptor = _TrashInterceptor()
        ..afterBatch = () async {
          wall = now.subtract(const Duration(days: 31));
        };
      database = ArticleDatabase(
        NativeDatabase.memory().interceptWith(interceptor),
        trashClock: TrashClock(
          wallNow: () => wall,
          elapsed: () => Duration.zero,
        ),
      );
      final original = article(1, cutoff);
      final template = ArticleTemplate(
        id: original.id,
        name: 'original',
        questions: [],
      );
      await database.saveDraft(original);
      await database.saveCustomTemplate(template);
      await expectLater(
        database.restoreBackupData(backup([article(2, cutoff)])),
        throwsA(isA<TrashClockChanged>()),
      );
      expect(
        (await database.listDrafts(DraftStatus.trashed)).single.toJson(),
        original.toJson(),
      );
      expect(
        (await database.listCustomTemplates()).single.toJson(),
        template.toJson(),
      );
    },
  );

  test(
    'newly detected hold rolls back executed SQL and cancels its followup',
    () async {
      await closeDatabase();
      var wall = now;
      final reached = Completer<void>();
      final release = Completer<void>();
      final interceptor = _TrashInterceptor()
        ..afterDelete = (int index) async {
          reached.complete();
          await release.future;
        };
      database = ArticleDatabase(
        NativeDatabase.memory().interceptWith(interceptor),
        trashClock: TrashClock(
          wallNow: () => wall,
          elapsed: () => Duration.zero,
        ),
      );
      final older = article(1, cutoff);
      await database.saveDraft(older);
      final startup = database.removeExpiredTrash();
      await reached.future;
      wall = now.add(microsecond);
      final trash = database.removeExpiredTrash(refreshIfNewer: true);
      final observed = [
        expectLater(startup, throwsA(isA<TrashClockChanged>())),
        expectLater(trash, throwsA(isA<TrashClockChanged>())),
      ];
      wall = now.subtract(const Duration(hours: 1));
      release.complete();
      await Future.wait(observed);
      expect(interceptor.deletes, 1);
      expect(
        (await database.listDrafts(DraftStatus.trashed)).single.toJson(),
        older.toJson(),
      );
    },
  );

  test(
    'one followup uses the latest actual time and later callers share it',
    () async {
      await closeDatabase();
      var wall = now;
      final reached = [Completer<void>(), Completer<void>()];
      final release = [Completer<void>(), Completer<void>()];
      final interceptor = _TrashInterceptor()
        ..afterDelete = (int index) async {
          reached[index].complete();
          await release[index].future;
        };
      database = ArticleDatabase(
        NativeDatabase.memory().interceptWith(interceptor),
        trashClock: TrashClock(
          wallNow: () => wall,
          elapsed: () => Duration.zero,
        ),
      );
      final expiresDuringStartup = article(1, cutoff.add(microsecond));
      final stillRecent = article(
        2,
        cutoff.add(const Duration(microseconds: 4)),
      );
      await database.saveDraft(expiresDuringStartup);
      await database.saveDraft(stillRecent);
      final startup = database.removeExpiredTrash();
      await reached[0].future;
      wall = now.add(microsecond);
      final trash = database.removeExpiredTrash(refreshIfNewer: true);
      wall = now.add(const Duration(microseconds: 2));
      expect(
        identical(trash, database.removeExpiredTrash(refreshIfNewer: true)),
        isTrue,
      );
      release[0].complete();
      await reached[1].future;
      wall = now.add(const Duration(microseconds: 3));
      expect(
        identical(trash, database.removeExpiredTrash(refreshIfNewer: true)),
        isTrue,
      );
      release[1].complete();
      expect((await startup).deletedCount, 0);
      final result = await trash;
      expect(result.deletedCount, 1);
      expect(result.retention.now, now.add(const Duration(microseconds: 2)));
      final stored = (await database.listDrafts(DraftStatus.trashed)).single;
      expect(stored.id, stillRecent.id);
      expect(
        result.retention.remaining(stored.deletedAt),
        const Duration(microseconds: 2),
      );
      expect(interceptor.deletes, 2);
    },
  );

  test('another connection cannot delete replaced contents with stale confirmation', () async {
    await closeDatabase();
    final directory = await Directory.systemTemp.createTemp(
      'trash-connections-',
    );
    temporaryDirectory = directory;
    final file = File('${directory.path}/local.sqlite');
    database = databaseFor(NativeDatabase(file));
    final other = databaseFor(NativeDatabase(file));
    addTearDown(other.close);
    final original = article(1, null);
    final active = article(2, cutoff, status: DraftStatus.active);
    final sibling = article(3, now);
    await database.saveDraft(original);
    for (final change in <void Function(ArticleDraft)>[
      (draft) => draft.title = 'replacement',
      (draft) => draft.articleType = 'essay',
      (draft) => draft.questions = ['new question'],
      (draft) => draft.answers = {'question': 'new answer'},
      (draft) => draft.tags = ['new tag'],
    ]) {
      final stored = (await database.listDrafts(DraftStatus.trashed))
          .firstWhere((draft) => draft.id == original.id);
      final confirmation = database.beginTrashDeletion(stored);
      expect(await database.prepareTrashDeletion(confirmation), isTrue);
      final replacement = article(1, null);
      change(replacement);
      await other.restoreBackupData(backup([replacement, active, sibling]));
      expect(await database.deleteConfirmedTrash(confirmation), 0);
      database.endTrashDeletion(confirmation);
      expect(
        (await database.listDrafts(DraftStatus.trashed))
            .firstWhere((draft) => draft.id == original.id)
            .toJson(),
        replacement.toJson(),
      );
    }
    final latest = (await database.listDrafts(DraftStatus.trashed))
        .firstWhere((draft) => draft.id == original.id);
    final confirmation = database.beginTrashDeletion(latest);
    expect(await database.prepareTrashDeletion(confirmation), isTrue);
    expect(await database.deleteConfirmedTrash(confirmation), 1);
    database.endTrashDeletion(confirmation);
    expect(
      (await database.listDrafts(DraftStatus.trashed)).single.id,
      sibling.id,
    );
    expect(
      (await database.listDrafts(DraftStatus.active)).single.id,
      active.id,
    );
  });
  test('correcting a 45-day slow startup blocks JSON restore and protects reopened data', () async {
    await closeDatabase();
    final directory = await Directory.systemTemp.createTemp(
      'trash-corrected-clock-',
    );
    temporaryDirectory = directory;
    final file = File('${directory.path}/local.sqlite');
    var wall = now.subtract(const Duration(days: 45));
    database = ArticleDatabase(
      NativeDatabase(file),
      trashClock: TrashClock(wallNow: () => wall, elapsed: () => Duration.zero),
    );
    final original = article(1, cutoff.add(microsecond));
    final template = ArticleTemplate(
      id: original.id,
      name: 'existing',
      questions: ['q'],
    );
    await database.saveDraft(original);
    await database.saveCustomTemplate(template);
    wall = now;
    final incoming = article(2, now.subtract(const Duration(days: 40)));
    await expectLater(
      database.restoreBackup(BackupManager().encode(backup([incoming]))),
      throwsA(isA<TrashClockChanged>()),
    );
    expect(database.trashClock.isHeld, isTrue);
    expect(
      (await database.listDrafts(DraftStatus.trashed)).single.deletedAt,
      original.deletedAt,
    );
    expect(
      (await database.listDrafts(DraftStatus.trashed)).single.toJson(),
      original.toJson(),
    );
    expect(
      (await database.listCustomTemplates()).single.toJson(),
      template.toJson(),
    );
    await closeDatabase();
    database = databaseFor(NativeDatabase(file));
    expect((await database.removeExpiredTrash()).deletedCount, 0);
    expect(
      (await database.listDrafts(DraftStatus.trashed)).single.id,
      original.id,
    );
    expect(
      (await database.listCustomTemplates()).single.toJson(),
      template.toJson(),
    );
  });

  for (final offset in [-1, 1]) {
    test(
      'held clock rejects every dated trash category (direction $offset)',
      () async {
        await closeDatabase();
        var wall = now;
        database = ArticleDatabase(
          NativeDatabase.memory(),
          trashClock: TrashClock(
            wallNow: () => wall,
            elapsed: () => Duration.zero,
          ),
        );
        final original = article(1, null, status: DraftStatus.active);
        await database.saveDraft(original);
        wall = now.add(Duration(days: offset));
        for (final date in [
          now.subtract(const Duration(days: 2)),
          now.subtract(const Duration(days: 40)),
          now.add(const Duration(days: 2)),
        ]) {
          final dated = article(4, date);
          await expectLater(
            database.restoreBackupData(
              backup([
                article(2, cutoff, status: DraftStatus.active),
                article(3, null),
                dated,
              ]),
            ),
            throwsA(isA<TrashClockChanged>()),
          );
          expect(
            (await database.listDrafts(DraftStatus.active)).single.toJson(),
            original.toJson(),
          );
          expect(await database.listDrafts(DraftStatus.trashed), isEmpty);
        }
      },
    );
  }

  test(
    'backup checks the clock after waiting for a real DB transaction',
    () async {
      await closeDatabase();
      var wall = now;
      database = ArticleDatabase(
        NativeDatabase.memory(),
        trashClock: TrashClock(
          wallNow: () => wall,
          elapsed: () => Duration.zero,
        ),
      );
      final original = article(1, null, status: DraftStatus.active);
      await database.saveDraft(original);
      final entered = Completer<void>();
      final release = Completer<void>();
      final blocker = database.transaction(() async {
        await database.customSelect('SELECT count(*) FROM drafts').getSingle();
        entered.complete();
        await release.future;
      });
      await entered.future;
      final result = expectLater(
        database.restoreBackupData(
          backup([article(2, now.add(const Duration(days: 2)))]),
        ),
        throwsA(isA<TrashClockChanged>()),
      );
      wall = now.subtract(const Duration(hours: 1));
      release.complete();
      await Future.wait([blocker, result]);
      expect(
        (await database.listDrafts(DraftStatus.active)).single.toJson(),
        original.toJson(),
      );
    },
  );

  test(
    'future-only trash backup rolls back if the clock changes after writing',
    () async {
      await closeDatabase();
      var wall = now;
      final interceptor = _TrashInterceptor()
        ..afterBatch = () async {
          wall = now.add(const Duration(hours: 1));
        };
      database = ArticleDatabase(
        NativeDatabase.memory().interceptWith(interceptor),
        trashClock: TrashClock(
          wallNow: () => wall,
          elapsed: () => Duration.zero,
        ),
      );
      final original = article(1, cutoff.add(microsecond));
      final template = ArticleTemplate(
        id: original.id,
        name: 'existing',
        questions: ['q'],
      );
      await database.saveDraft(original);
      await database.saveCustomTemplate(template);
      await expectLater(
        database.restoreBackupData(
          backup([article(2, now.add(const Duration(days: 2)))]),
        ),
        throwsA(isA<TrashClockChanged>()),
      );
      final preserved = (await database.listDrafts(DraftStatus.trashed)).single;
      expect(preserved.toJson(), original.toJson());
      expect(preserved.deletedAt, original.deletedAt);
      expect(preserved.updatedAt, original.updatedAt);
      expect(
        (await database.listCustomTemplates()).single.toJson(),
        template.toJson(),
      );
    },
  );

  test('WAL writer cannot replace a row between manual confirmation comparison and DELETE', () async {
    await closeDatabase();
    final directory = await Directory.systemTemp.createTemp('trash-wal-');
    temporaryDirectory = directory;
    final file = File('${directory.path}/local.sqlite');
    final interceptor = _TrashInterceptor();
    database = ArticleDatabase(NativeDatabase(file).interceptWith(interceptor));
    final other = databaseFor(NativeDatabase(file));
    addTearDown(other.close);
    expect(
      (await database.customSelect('PRAGMA journal_mode=WAL').getSingle())
          .data
          .values
          .single,
      'wal',
    );
    expect(
      (await other.customSelect('PRAGMA journal_mode').getSingle())
          .data
          .values
          .single,
      'wal',
    );
    final original = article(1, null);
    final replacement = article(1, null)..title = 'replacement';
    await database.saveDraft(original);
    final confirmation = database.beginTrashDeletion(original);
    expect(await database.prepareTrashDeletion(confirmation), isTrue);
    final compared = Completer<void>();
    final release = Completer<void>();
    interceptor.beforeDelete = () async {
      interceptor.beforeDelete = null;
      compared.complete();
      await release.future;
    };
    final deletion = database.deleteConfirmedTrash(confirmation);
    try {
      await compared.future;
      await expectLater(
        other.saveDraft(replacement),
        throwsA(
          predicate<Object>(
            (error) => error.toString().contains('database is locked'),
          ),
        ),
      );
      expect(
        (await other.listDrafts(DraftStatus.trashed)).single.title,
        original.title,
      );
      release.complete();
      expect(await deletion, 1);
      await other.saveDraft(replacement);
      expect(await database.deleteConfirmedTrash(confirmation), 0);
      expect(
        (await database.listDrafts(DraftStatus.trashed)).single.toJson(),
        replacement.toJson(),
      );
    } finally {
      interceptor.beforeDelete = null;
      if (!release.isCompleted) release.complete();
      database.endTrashDeletion(confirmation);
      await deletion;
    }
  });
}
