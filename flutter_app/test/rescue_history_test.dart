import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_app/models/article_draft.dart';
import 'package:flutter_app/storage/article_database.dart';
import 'package:flutter_app/storage/rescue_history.dart';
import 'package:flutter_test/flutter_test.dart';

const a = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const b = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const c = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const run1 = '11111111-1111-4111-8111-111111111111';
const run2 = '22222222-2222-4222-8222-222222222222';
const run3 = '33333333-3333-4333-8333-333333333333';
final now = DateTime.utc(2026);

RescueCandidate candidate({
  RescueSource source = RescueSource.userDefaults,
  RescueDataKind kind = RescueDataKind.article,
  String id = a,
  String text = '記事',
}) => RescueCandidate(
  kind: kind,
  source: source,
  originalId: id,
  fingerprint: RescueFingerprint.sourceV1(kind, {
    kind == RescueDataKind.article ? 'title' : 'name': text,
  }),
);

RescueDecision adopt(
  RescueCandidate candidate,
  String id, [
  RescueDisposition? disposition,
]) => RescueDecision(
  candidate: candidate,
  targetId: id,
  disposition:
      disposition ??
      (id == candidate.originalId
          ? RescueDisposition.originalId
          : RescueDisposition.newId),
);

RescueDecision exclude(RescueCandidate candidate) => RescueDecision(
  candidate: candidate,
  disposition: RescueDisposition.excluded,
);

Future<void> insertArticle(
  ArticleDatabase db,
  String id, [
  String title = '記事',
]) => db.customStatement(
  '''
    INSERT INTO drafts VALUES (?, ?, '日記', '["質問"]', '{"質問":"回答"}',
      '["タグ"]', 1700000000123456, 'active', NULL)
  ''',
  [id, title],
);

Future<void> insertTemplate(ArticleDatabase db, String id) =>
    db.customStatement(
      '''INSERT INTO custom_templates VALUES (?, 'テンプレート', '["問い"]', 'doc.text', 1)''',
      [id],
    );

final _fixtureAttempts = Expando<String>();

Future<RescueCompletion> commit(
  ArticleDatabase db,
  LegacyMigrationAccess access, {
  String id = run1,
  RescueRunKind kind = RescueRunKind.initial,
  List<RescueDecision> decisions = const [],
  Future<void> Function()? write,
  bool corruption = false,
  bool confirmExclusions = false,
}) async {
  final previous = _fixtureAttempts[db];
  if (previous != null && previous != id) {
    final state = await db.readRescueAttempt(previous);
    if (state.status == RescueAttemptStatus.committed) {
      await db.acknowledgeRescueAttempt(access, previous);
    } else if (state.status == RescueAttemptStatus.pending) {
      await db.invalidateRescueAttempt(access, previous);
    }
  }
  final registration = await db.registerRescueAttempt(access, id);
  if (registration.status == RescueAttemptStatus.registered ||
      registration.status == RescueAttemptStatus.pending) {
    _fixtureAttempts[db] = id;
  }
  return access.runMigration(
    () => db.commitRescueRun(
      runId: id,
      kind: kind,
      recordedAt: now,
      decisions: decisions,
      persistAndVerifyTargets: write ?? () async {},
      hadCorruption: corruption,
      confirmedAllExcluded: confirmExclusions,
    ),
  );
}

void main() {
  test(
    'fingerprints preserve bytes, precision, structure, kind and version',
    () {
      String hash(Map<String, Object?> fields) =>
          RescueFingerprint.sourceV1(RescueDataKind.article, fields).digest;
      expect(
        hash({
          'title': ' 絵文字🙂\n',
          'answers': {'二': '', '一': '答'},
        }),
        hash({
          'answers': {'一': '答', '二': ''},
          'title': ' 絵文字🙂\n',
        }),
      );
      for (final (field, left, right) in <(String, Object?, Object?)>[
        ('title', ' 題', '題'),
        ('title', '字\n', '字'),
        ('title', '🙂', '🙃'),
        ('title', 'e\u0301', 'é'),
        ('questions', ['a', 'b'], ['b', 'a']),
        ('questions', ['a'], ['a', 'a']),
        ('tags', ['a', 'b'], ['b', 'a']),
        ('updatedAtBits', '41c0000000000001', '41c0000000000002'),
      ]) {
        expect(hash({field: left}), isNot(hash({field: right})));
      }
      expect({
        for (final fields in <Map<String, Object?>>[
          {},
          {'answers': null},
          {'answers': ''},
          {'answers': []},
          {'answers': {}},
        ])
          hash(fields),
      }, hasLength(5));
      expect(
        hash({}),
        isNot(RescueFingerprint.sourceV1(RescueDataKind.template, {}).digest),
      );
      final first = RescueFingerprint.sourceV1(RescueDataKind.article, {});
      expect(first.version, 1);
      expect(RescueFingerprint(2, first.digest).version, 2);
      expect(
        () => RescueFingerprint.sourceV1(RescueDataKind.article, {
          'updatedAtBits': '1700000000123456.5',
        }),
        throwsFormatException,
      );
    },
  );

  for (final version in [1, 2]) {
    test(
      'v$version to v4 preserves all existing rows on a guarded open and reopen',
      () async {
        final dir = await Directory.systemTemp.createTemp();
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/old.sqlite');
        var db = ArticleDatabase(
          NativeDatabase(
            file,
            setup: (raw) {
              raw.execute('''
          CREATE TABLE drafts (
            id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL, article_type TEXT NOT NULL,
            questions TEXT NOT NULL, answers TEXT NOT NULL, tags TEXT NOT NULL,
            updated_at INTEGER NOT NULL, status TEXT NOT NULL, deleted_at INTEGER
          );
          CREATE TABLE custom_templates (
            id TEXT NOT NULL PRIMARY KEY, name TEXT NOT NULL, questions TEXT NOT NULL,
            icon_name TEXT NOT NULL, position INTEGER NOT NULL
          );
          INSERT INTO drafts VALUES ('$a', '旧記事', 'レビュー', '["二","一"]',
              '{"二":"答","一":""}', '["タグ"]', 1700000000123456, 'trashed', 1700000000654321);
          INSERT INTO custom_templates VALUES ('$b', '末尾', '["二"]', 'doc.text', 8);
          INSERT INTO custom_templates VALUES ('$c', '先頭', '["一"]', 'star', 3);
          PRAGMA user_version = $version;
        ''');
              if (version == 2) {
                raw.execute(
                  "CREATE TABLE migration_receipts (id TEXT NOT NULL PRIMARY KEY);"
                  "INSERT INTO migration_receipts VALUES ('swiftui-ios-1.0'), ('other-receipt');",
                );
              }
            },
          ),
        );
        addTearDown(() => db.close());
        db.holdNormalWritesForLegacyMigration();
        final data = await db.readBackupData();
        final draft = data.drafts.single;
        expect(draft.id, a);
        expect(draft.title, '旧記事');
        expect(draft.articleType, 'レビュー');
        expect(draft.questions, ['二', '一']);
        expect(draft.answers, {'二': '答', '一': ''});
        expect(draft.tags, ['タグ']);
        expect(draft.status, DraftStatus.trashed);
        expect(draft.deletedAt!.microsecondsSinceEpoch, 1700000000654321);
        expect(draft.updatedAt.microsecondsSinceEpoch, 1700000000123456);
        expect(data.templates.map((t) => t.id), [c, b]);
        expect(data.templates.first.questions, ['一']);
        expect(data.templates.first.name, '先頭');
        expect(data.templates.first.iconName, 'star');
        expect(await db.listRescueRuns(), isEmpty);
        expect(await db.hasCompletedLegacyIosMigration(), version == 2);
        expect(
          (await db.readRescueProgress()).state,
          version == 2
              ? RescueStartupState.historyUnknown
              : RescueStartupState.pending,
        );
        await db.close();
        db = ArticleDatabase(NativeDatabase(file));
        expect(
          (await db.customSelect('PRAGMA user_version').getSingle())
              .data
              .values
              .single,
          4,
        );
        expect(await db.listRescueRuns(), isEmpty);
        expect(
          await db
              .select(db.migrationReceipts)
              .get()
              .then((rows) => rows.length),
          version == 2 ? 2 : 0,
        );
        expect(
          await db
              .select(db.customTemplates)
              .get()
              .then((rows) => rows.map((row) => row.position).toSet()),
          {3, 8},
        );
      },
    );
  }

  test(
    'upgrading rolls back preceding DDL when an index cannot be created',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/broken.sqlite');
      final db = ArticleDatabase(
        NativeDatabase(
          file,
          setup: (raw) => raw.execute('''
      CREATE TABLE collision (id INTEGER PRIMARY KEY);
      CREATE INDEX rescue_origin ON collision (id);
      INSERT INTO collision VALUES (17);
      PRAGMA user_version = 1;
    '''),
        ),
      );
      await expectLater(db.listRescueRuns(), throwsA(anything));
      await db.close();
      // NativeDatabase setup reads the physical DB before Drift attempts an upgrade.
      var inspected = false;
      final inspector = ArticleDatabase(
        NativeDatabase(
          file,
          setup: (raw) {
            expect(raw.select('PRAGMA user_version').single.values.single, 1);
            expect(raw.select('SELECT id FROM collision').single['id'], 17);
            expect(
              raw.select(
                "SELECT name FROM sqlite_master WHERE name IN ('rescue_runs', 'rescue_entries', 'migration_receipts')",
              ),
              isEmpty,
            );
            inspected = true;
          },
        ),
      );
      addTearDown(inspector.close);
      await expectLater(inspector.listRescueRuns(), throwsA(anything));
      expect(inspected, isTrue);
    },
  );

  test('all exclusions require confirmation, and exclusion never prevents later adoption', () async {
    final db = ArticleDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final access = db.holdNormalWritesForLegacyMigration();
    expect(
      (await db.readRescueProgress(held: true)).state,
      RescueStartupState.held,
    );
    expect(
      (await db.lookupRescueCandidate(candidate())).state,
      RescueCandidateState.unrecorded,
    );
    await expectLater(
      commit(db, access, decisions: [exclude(candidate())]),
      throwsFormatException,
    );
    await expectLater(
      commit(db, access, corruption: true),
      throwsFormatException,
    );
    expect(await db.listRescueRuns(), isEmpty);
    expect(await db.hasCompletedLegacyIosMigration(), isFalse);
    expect(
      await commit(
        db,
        access,
        decisions: [exclude(candidate())],
        confirmExclusions: true,
      ),
      RescueCompletion.allExcluded,
    );
    expect(
      (await db.lookupRescueCandidate(candidate())).state,
      RescueCandidateState.excluded,
    );
    expect(
      (await db.lookupRescueCandidate(candidate(id: b))).state,
      RescueCandidateState.unknown,
    );
    expect(
      await commit(
        db,
        access,
        id: run2,
        kind: RescueRunKind.subsequent,
        decisions: [adopt(candidate(), a)],
        write: () => insertArticle(db, a),
      ),
      RescueCompletion.complete,
    );
    final state = await db.readRescueProgress();
    expect(state.initial!.completion, RescueCompletion.allExcluded);
    expect(state.initial!.recordedAtMicros, now.microsecondsSinceEpoch);
    expect(state.rescuedAgain, isTrue);
  });

  test('identical sources share a target; changed content and templates are independent', () async {
    final db = ArticleDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final access = db.holdNormalWritesForLegacyMigration();
    final swift = candidate(source: RescueSource.swiftData);
    final defaults = candidate();
    final changed = candidate(source: RescueSource.swiftData, text: '変更');
    final template = candidate(kind: RescueDataKind.template);
    expect(
      await commit(
        db,
        access,
        decisions: [adopt(swift, a), adopt(defaults, a), adopt(template, a)],
        write: () async {
          await insertArticle(db, a);
          await insertTemplate(db, a);
        },
      ),
      RescueCompletion.complete,
    );
    expect(
      (await db.listRescueEntries(run1)).map((row) => row.targetId),
      unorderedEquals([a, a, a]),
    );
    expect(
      await commit(
        db,
        access,
        id: run3,
        kind: RescueRunKind.subsequent,
        decisions: [adopt(changed, b)],
        write: () => insertArticle(db, b, '変更'),
      ),
      RescueCompletion.complete,
    );
    expect((await db.lookupRescueCandidate(changed)).targetId, b);
    expect((await db.lookupRescueCandidate(template)).targetId, a);
    await expectLater(
      commit(
        db,
        access,
        id: run2,
        kind: RescueRunKind.subsequent,
        decisions: [adopt(defaults, c)],
      ),
      throwsFormatException,
    );
    expect(await db.listRescueRuns(), hasLength(2));
  });

  test('retains history across edits, trash, permanent deletion, and both kinds of JSON restore', () async {
    final db = ArticleDatabase(NativeDatabase.memory());
    final other = ArticleDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await db.close();
      await other.close();
    });
    final before = await db.exportBackup(now: now);
    final access = db.holdNormalWritesForLegacyMigration();
    final template = candidate(kind: RescueDataKind.template);
    await commit(
      db,
      access,
      decisions: [adopt(candidate(), c), adopt(template, a)],
      write: () async {
        await insertArticle(db, c);
        await insertTemplate(db, a);
      },
    );
    access.allowNormalWrites();
    final after = await db.exportBackup(now: now);
    final original = (await db.listDrafts(DraftStatus.active)).single;
    expect(original.updatedAt.microsecondsSinceEpoch, 1700000000123456);
    original.title = '編集済み';
    await db.saveDraft(original);
    await db.moveToTrash(c, now: now);
    expect(
      (await db.lookupRescueCandidate(candidate())).state,
      RescueCandidateState.rescued,
    );
    await db.restoreDraft(c, now: now);
    await db.moveToTrash(c, now: now);
    await db.deletePermanently(c);
    await db.deleteCustomTemplate(a);
    expect(
      (await db.lookupRescueCandidate(candidate())).state,
      RescueCandidateState.targetMissing,
    );
    expect(
      (await db.lookupRescueCandidate(template)).state,
      RescueCandidateState.targetMissing,
    );
    await db.restoreBackup(before);
    expect(
      (await db.lookupRescueCandidate(candidate())).state,
      RescueCandidateState.targetMissing,
    );
    final retry = db.holdNormalWritesForLegacyMigration();
    await expectLater(
      commit(
        db,
        retry,
        id: run2,
        kind: RescueRunKind.subsequent,
        decisions: [adopt(candidate(source: RescueSource.swiftData), c)],
      ),
      throwsFormatException,
    );
    retry.allowNormalWrites();
    expect(await db.listDrafts(DraftStatus.active), isEmpty);
    await db.restoreBackup(after);
    expect(
      (await db.lookupRescueCandidate(candidate())).state,
      RescueCandidateState.rescued,
    );
    expect(
      (await db.lookupRescueCandidate(template)).state,
      RescueCandidateState.rescued,
    );
    expect(
      (await db.listDrafts(DraftStatus.active)).single.updatedAt.microsecond,
      0,
    );
    expect(await db.hasCompletedLegacyIosMigration(), isTrue);
    expect(await db.listRescueRuns(), hasLength(1));
    expect(await db.listRescueEntries(run1), hasLength(2));
    await other.restoreBackup(after);
    expect(await other.listRescueRuns(), isEmpty);
    expect(
      (await other.lookupRescueCandidate(candidate())).state,
      RescueCandidateState.unknown,
    );
  });

  test('partial rescue can reuse a target with no inserts, and preserves simultaneous exclusions', () async {
    final db = ArticleDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await insertArticle(db, a);
    final access = db.holdNormalWritesForLegacyMigration();
    expect(
      await commit(
        db,
        access,
        corruption: true,
        decisions: [
          adopt(candidate(), a, RescueDisposition.reused),
          exclude(candidate(id: b)),
        ],
      ),
      RescueCompletion.partialWithExclusions,
    );
    expect((await db.readRescueProgress()).initial!.hadCorruption, isTrue);
    expect(await db.listDrafts(DraftStatus.active), hasLength(1));
    await expectLater(
      commit(
        db,
        access,
        id: run2,
        kind: RescueRunKind.subsequent,
        decisions: [adopt(candidate(id: b), b)],
        write: () async {
          await insertArticle(db, b);
          throw StateError('injected failure');
        },
      ),
      throwsA(
        isA<LegacyIosImportFailure>().having(
          (error) => error.code,
          'code',
          'rescue_write_failed',
        ),
      ),
    );
    expect(
      (await db.readRescueProgress()).initial!.completion,
      RescueCompletion.partialWithExclusions,
    );
    expect(await db.hasCompletedLegacyIosMigration(), isTrue);
    expect(await db.listDrafts(DraftStatus.active), hasLength(1));
  });

  for (final table in ['rescue_entries', 'migration_receipts']) {
    test(
      'a failure on $table rolls back the entire atomic unit; retry succeeds',
      () async {
        final db = ArticleDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        await db.hasCompletedLegacyIosMigration();
        await db.customStatement(
          '''CREATE TRIGGER reject BEFORE INSERT ON $table
        BEGIN SELECT RAISE(ABORT, 'injected failure'); END''',
        );
        final access = db.holdNormalWritesForLegacyMigration();
        Future<RescueCompletion> attempt() => commit(
          db,
          access,
          decisions: [adopt(candidate(), a)],
          write: () => insertArticle(db, a),
        );
        await expectLater(attempt(), throwsA(anything));
        expect(await db.listDrafts(DraftStatus.active), isEmpty);
        expect(await db.listRescueRuns(), isEmpty);
        expect(await db.listRescueEntries(run1), isEmpty);
        expect(await db.hasCompletedLegacyIosMigration(), isFalse);
        await access.runMigration(
          () => db.customStatement('DROP TRIGGER reject'),
        );
        expect(await attempt(), RescueCompletion.complete);
      },
    );
  }

  test('different versions from both sources can share an original UUID without overwriting', () async {
    final db = ArticleDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final access = db.holdNormalWritesForLegacyMigration();
    final swift = candidate(source: RescueSource.swiftData, text: 'SwiftData');
    final defaults = candidate(text: 'UserDefaults');
    expect(
      await commit(
        db,
        access,
        decisions: [adopt(swift, a), adopt(defaults, b)],
        write: () async {
          await insertArticle(db, a, 'SwiftData');
          await insertArticle(db, b, 'UserDefaults');
        },
      ),
      RescueCompletion.complete,
    );
    expect((await db.lookupRescueCandidate(swift)).targetId, a);
    expect((await db.lookupRescueCandidate(defaults)).targetId, b);
  });

  test('per-run candidate uniqueness rejects a repeated decision without committing', () async {
    final db = ArticleDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final access = db.holdNormalWritesForLegacyMigration();
    await expectLater(
      commit(
        db,
        access,
        decisions: [adopt(candidate(), a), adopt(candidate(), a)],
        write: () => insertArticle(db, a),
      ),
      throwsA(anything),
    );
    expect(await db.listRescueRuns(), isEmpty);
    expect(await db.listRescueEntries(run1), isEmpty);
    expect(await db.listDrafts(DraftStatus.active), isEmpty);
    expect(await db.hasCompletedLegacyIosMigration(), isFalse);
  });

  test(
    'fresh v4 requires migration privilege and commits a clean empty run',
    () async {
      final db = ArticleDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      Future<RescueCompletion> direct() => db.commitRescueRun(
        runId: run1,
        kind: RescueRunKind.initial,
        recordedAt: now,
        decisions: [],
        persistAndVerifyTargets: () async {},
      );
      await expectLater(direct(), throwsStateError);
      final access = db.holdNormalWritesForLegacyMigration();
      await expectLater(direct(), throwsStateError);
      await expectLater(
        db.customStatement('DELETE FROM rescue_runs'),
        throwsStateError,
      );
      expect(await commit(db, access), RescueCompletion.empty);
      expect(
        (await db.readRescueProgress()).state,
        RescueStartupState.completed,
      );
      expect(await db.hasCompletedLegacyIosMigration(), isTrue);
    },
  );

  for (final (corruption, completion) in [
    (false, RescueCompletion.withExclusions),
    (true, RescueCompletion.partial),
  ]) {
    test(
      'classifies ${completion.name} and reopens the persisted ledger',
      () async {
        final dir = await Directory.systemTemp.createTemp();
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/ledger.sqlite');
        var db = ArticleDatabase(NativeDatabase(file));
        addTearDown(() => db.close());
        final access = db.holdNormalWritesForLegacyMigration();
        expect(
          await commit(
            db,
            access,
            corruption: corruption,
            decisions: [
              adopt(candidate(), a),
              if (!corruption) exclude(candidate(id: b)),
            ],
            write: () => insertArticle(db, a),
          ),
          completion,
        );
        await db.close();
        db = ArticleDatabase(NativeDatabase(file));
        expect((await db.readRescueProgress()).initial!.completion, completion);
        expect((await db.lookupRescueCandidate(candidate())).targetId, a);
        expect(await db.listRescueEntries(run1), hasLength(corruption ? 1 : 2));
      },
    );
  }

  test('current automatic import keeps the receipt and does not invent source history', () async {
    final db = ArticleDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.importLegacyIosData([], []);
    expect(await db.hasCompletedLegacyIosMigration(), isTrue);
    expect(await db.listRescueRuns(), isEmpty);
    expect(
      (await db.readRescueProgress()).state,
      RescueStartupState.historyUnknown,
    );
    expect(
      (await db.lookupRescueCandidate(candidate())).state,
      RescueCandidateState.unknown,
    );
  });

  test('multi-connection WAL attempts cannot create duplicate successful histories', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/wal.sqlite');
    final left = ArticleDatabase(NativeDatabase(file));
    final right = ArticleDatabase(NativeDatabase(file));
    addTearDown(() async {
      await left.close();
      await right.close();
    });
    await left.customSelect('PRAGMA journal_mode = WAL').get();
    await right.hasCompletedLegacyIosMigration();
    final leftAccess = left.holdNormalWritesForLegacyMigration();
    final rightAccess = right.holdNormalWritesForLegacyMigration();
    final held = Completer<void>();
    final release = Completer<void>();
    final first = commit(
      left,
      leftAccess,
      decisions: [adopt(candidate(), a)],
      write: () async {
        await insertArticle(left, a);
        held.complete();
        await release.future;
      },
    );
    await held.future;
    try {
      await expectLater(
        commit(
          right,
          rightAccess,
          id: run2,
          decisions: [adopt(candidate(), a)],
          write: () => insertArticle(right, a),
        ),
        throwsA(anything),
      );
    } finally {
      release.complete();
    }
    expect(await first, RescueCompletion.complete);
    expect(await right.listRescueRuns(), hasLength(1));
    expect(await right.listRescueEntries(run1), hasLength(1));
    expect(await right.hasCompletedLegacyIosMigration(), isTrue);
  });
}
