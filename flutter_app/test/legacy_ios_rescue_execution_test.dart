import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/models/article_draft.dart';
import 'package:flutter_app/models/article_template.dart';
import 'package:flutter_app/storage/article_database.dart';
import 'package:flutter_app/storage/rescue_history.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('kijisekkei/legacy_ios_migration');
const _a = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _b = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _c = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const _micros = 1700000000123456;
const _deletedMicros = 1700000001987654;
const _title = '題名\n🎈e\u0301 ';
const _questions = ['質問', '質問'];
const _answers = {'質問': ''};
const _tags = ['二', '一'];

Map<String, Object?> _article(
  String uuid, {
  String title = _title,
  String bits = '41c0000000000001',
  bool trashed = false,
}) => {
  'originalId': uuid.toUpperCase(),
  'comparison': {
    'title': title,
    'articleType': '日記',
    'questions': _questions,
    'answers': _answers,
    'tags': _tags,
    'status': trashed ? 'trashed' : 'active',
    'updatedAtBits': bits,
    if (trashed) 'deletedAtBits': '41c0000000000020',
  },
  'registration': {
    'id': uuid,
    'title': title,
    'articleType': '日記',
    'questions': _questions,
    'answers': _answers,
    'tags': _tags,
    'status': trashed ? 'trashed' : 'active',
    'updatedAtMicros': _micros,
    if (trashed) 'deletedAtMicros': _deletedMicros,
  },
};

Map<String, Object?> _template(String uuid, String name, int position) {
  final fields = {
    'name': name,
    'questions': _questions,
    'iconName': 'doc.text',
    'isBuiltIn': false,
  };
  return {
    'originalId': uuid,
    'comparison': fields,
    'registration': {'id': uuid, ...fields},
    'position': position,
  };
}

Map<String, Object?> _section(String status, List<Object> rows) => {
  'status': status,
  'candidates': rows,
};

Map<String, Object?> _reply({
  List<Object> swift = const [],
  List<Object> defaults = const [],
  List<Object> templates = const [],
  String swiftStatus = 'available',
  String defaultsStatus = 'available',
  bool? flag,
}) => {
  'applicable': true,
  'version': 1,
  'swiftDataArticles': _section(swiftStatus, swift),
  'userDefaultsArticles': _section(defaultsStatus, defaults),
  'userDefaultsTemplates': _section('available', templates),
  'legacyCompletionFlag': {
    'status': flag == null ? 'missing' : 'available',
    'completed': ?flag,
  },
};

Iterable<RescueSelectionKey> _keys(RescueExecutionPreview preview) sync* {
  for (final group in preview.assessment.articlesByOriginalId) {
    for (final variant in group.variants) {
      yield rescueSelectionKey(variant.first.candidate.identity);
    }
  }
  for (final row in preview.assessment.templates) {
    yield rescueSelectionKey(row.candidate.identity);
  }
}

RescueExecutionRequest _select(
  RescueExecutionPreview preview, {
  RescueSelection selection = RescueSelection.adoptExplicitly,
  bool corruption = false,
  bool allExcluded = false,
}) => preview.createRequest(
  selections: {for (final key in _keys(preview)) key: selection},
  confirmedCorruption: corruption,
  confirmedAllExcluded: allExcluded,
);

ArticleDraft _existing({
  String title = _title,
  int micros = _micros,
  bool trashed = false,
}) => ArticleDraft(
  id: _a,
  title: title,
  articleType: '日記',
  questions: _questions,
  answers: _answers,
  tags: _tags,
  updatedAt: DateTime.fromMicrosecondsSinceEpoch(micros, isUtc: true),
  status: trashed ? DraftStatus.trashed : DraftStatus.active,
  deletedAt: trashed
      ? DateTime.fromMicrosecondsSinceEpoch(_deletedMicros, isUtc: true)
      : null,
);

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late ArticleDatabase db;
  late LegacyMigrationAccess access;
  late Map<String, Object?> response;
  Future<void> Function()? onRead;

  setUp(() {
    db = ArticleDatabase(NativeDatabase.memory());
    access = db.holdNormalWritesForLegacyMigration();
    access.allowNormalWrites();
    response = _reply(swift: [_article(_a)]);
    onRead = null;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      expect(call.method, 'readRescueCandidates');
      await onRead?.call();
      return response;
    });
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(_channel, null);
    await db.close();
  });

  Future<RescueExecutionPreview> preview() async =>
      (await db.prepareLegacyIosRescue())!;

  var running = false;

  // These tests drive the execution API below the UI. Model the lifecycle
  // explicitly before handing a different request to the coordinator.
  Future<RescueExecutionResult> run(RescueExecutionRequest request) async {
    if (running) return db.executeLegacyIosRescue(access, request);
    running = true;
    try {
      final outstanding = await db.readOutstandingRescueAttempt();
      final previous = outstanding.attempt;
      if (previous != null && previous.id != request.runId) {
        if (previous.state == RescueAttemptState.committed) {
          await db.acknowledgeRescueAttempt(access, previous.id);
        } else {
          await db.invalidateRescueAttempt(access, previous.id);
        }
      }
      final current = await db.readRescueAttempt(request.runId);
      if (current.status == RescueAttemptStatus.missing) {
        await db.registerRescueAttempt(access, request.runId);
      }
      return await db.executeLegacyIosRescue(access, request);
    } finally {
      running = false;
    }
  }

  Future<void> expectNoCommit() async {
    expect(await db.hasCompletedLegacyIosMigration(), isFalse);
    expect(await db.listRescueRuns(), isEmpty);
    expect(await db.listDrafts(DraftStatus.active), isEmpty);
    expect(await db.listDrafts(DraftStatus.trashed), isEmpty);
  }

  test('initial commit adopts aliases once, preserves trash micros and appends templates', () async {
    await db.saveCustomTemplate(
      ArticleTemplate(id: _c, name: '既存', questions: ['既存質問']),
    );
    response = _reply(
      swift: [_article(_a, trashed: true)],
      defaults: [_article(_a, trashed: true)],
      templates: [_template(_b, '先', 3), _template(_a, '後', 9)],
    );
    final selection = _select(await preview());
    final result = await run(selection);
    expect(result.status, RescueExecutionStatus.committed);
    expect(result.run!.completion, RescueCompletion.complete);
    expect(result.createdReceipt, isTrue);
    expect(await db.hasCompletedLegacyIosMigration(), isTrue);
    expect(result.inserted(RescueDataKind.article), 1);
    expect(result.inserted(RescueDataKind.template), 2);
    final articleEntries = result.entries.where(
      (row) => row.dataKind == RescueDataKind.article,
    );
    expect(articleEntries.map((row) => row.source), RescueSource.values);
    expect(articleEntries.map((row) => row.targetId), [_a, _a]);
    final trash = (await db.listDrafts(DraftStatus.trashed)).single;
    expect(trash.title, _title);
    expect(trash.questions, _questions);
    expect(trash.answers, _answers);
    expect(trash.tags, _tags);
    expect(trash.updatedAt.microsecondsSinceEpoch, _micros);
    expect(trash.deletedAt?.microsecondsSinceEpoch, _deletedMicros);
    expect((await db.listCustomTemplates()).map((item) => item.name), [
      '既存',
      '先',
      '後',
    ]);
  });

  for (final reverse in [false, true]) {
    test(
      'both distinct versions have stable UUID priority (reverse=$reverse)',
      () async {
        final extra = _article(_b);
        final swift = _article(_a, title: 'Swift');
        final defaults = _article(_a, title: 'Defaults');
        response = _reply(
          swift: reverse ? [extra, swift] : [swift, extra],
          defaults: [defaults],
        );
        final view = await preview();
        response = _reply(
          swift: reverse ? [swift, extra] : [extra, swift],
          defaults: [defaults],
        );
        final keys = _keys(view).toList();
        final choices = {
          for (final key in reverse ? keys.reversed : keys)
            key: RescueSelection.adoptExplicitly,
        };
        final unconfirmed = await run(view.createRequest(selections: choices));
        expect(unconfirmed.status, RescueExecutionStatus.confirmationRequired);
        await expectNoCommit();
        final result = await run(
          view.createRequest(selections: choices, confirmedBothVersions: {_a}),
        );
        expect(result.status, RescueExecutionStatus.committed);
        final rows = await db.listDrafts(DraftStatus.active);
        expect(rows.singleWhere((row) => row.title == 'Swift').id, _a);
        expect(
          rows.singleWhere((row) => row.title == 'Defaults').id,
          isNot(_a),
        );
        expect(rows.singleWhere((row) => row.title == _title).id, _b);
      },
    );
  }

  for (final source in RescueSource.values) {
    test('only selected version gets original UUID ($source)', () async {
      response = _reply(
        swift: [_article(_a, title: 'Swift')],
        defaults: [_article(_a, title: 'Defaults')],
      );
      final view = await preview();
      final result = await run(
        view.createRequest(
          selections: {
            for (final key in _keys(view))
              key: key.source == source
                  ? RescueSelection.adoptExplicitly
                  : RescueSelection.exclude,
          },
        ),
      );
      expect(result.status, RescueExecutionStatus.committed);
      expect(result.run!.completion, RescueCompletion.withExclusions);
      final row = (await db.listDrafts(DraftStatus.active)).single;
      expect(row.id, _a);
      expect(
        row.title,
        source == RescueSource.swiftData ? 'Swift' : 'Defaults',
      );
      expect(
        result.entries.singleWhere((entry) => entry.source != source).targetId,
        isNull,
      );
    });
  }

  test(
    'exact existing row is reused without writing it or changing receipt',
    () async {
      await db.saveDraft(_existing());
      await db.importLegacyIosData([], []);
      await db.customStatement('''
      CREATE TRIGGER preserve_draft BEFORE UPDATE ON drafts
      BEGIN SELECT RAISE(ABORT, 'no update'); END
    ''');
      await db.customStatement('''
      CREATE TRIGGER preserve_receipt BEFORE INSERT ON migration_receipts
      BEGIN SELECT RAISE(ABORT, 'no receipt write'); END
    ''');
      final result = await run(_select(await preview()));
      expect(result.status, RescueExecutionStatus.committed);
      expect(result.createdReceipt, isFalse);
      expect(result.inserted(RescueDataKind.article), 0);
      expect(result.reused(RescueDataKind.article), 1);
      expect(result.entries.single.targetId, _a);
      expect(await db.hasCompletedLegacyIosMigration(), isTrue);
      expect((await db.listDrafts(DraftStatus.active)).single.title, _title);
    },
  );

  test(
    'existing exact UserDefaults data wins over the SwiftData UUID preference',
    () async {
      await db.saveDraft(_existing(title: 'Defaults'));
      response = _reply(
        swift: [_article(_a, title: 'Swift')],
        defaults: [_article(_a, title: 'Defaults')],
      );
      final view = await preview();
      final result = await run(
        view.createRequest(
          selections: {
            for (final key in _keys(view)) key: RescueSelection.adoptExplicitly,
          },
          confirmedBothVersions: {_a},
        ),
      );
      expect(result.status, RescueExecutionStatus.committed);
      final defaults = result.entries.singleWhere(
        (row) => row.source == RescueSource.userDefaults,
      );
      final swift = result.entries.singleWhere(
        (row) => row.source == RescueSource.swiftData,
      );
      expect(defaults.disposition, RescueDisposition.reused);
      expect(defaults.targetId, _a);
      expect(swift.disposition, RescueDisposition.newId);
      expect(swift.targetId, isNot(_a));
    },
  );

  test(
    'exact existing template keeps its position and only new templates append',
    () async {
      await db.saveCustomTemplate(
        ArticleTemplate(id: _a, name: '先', questions: ['既存質問']),
      );
      await db.saveCustomTemplate(
        ArticleTemplate(id: _b, name: '同名', questions: _questions),
      );
      response = _reply(
        templates: [_template(_b, '同名', 0), _template(_c, '同名', 1)],
      );
      final result = await run(_select(await preview()));
      expect(result.status, RescueExecutionStatus.committed);
      expect(result.reused(RescueDataKind.template), 1);
      expect(result.inserted(RescueDataKind.template), 1);
      expect((await db.listCustomTemplates()).map((row) => row.id), [
        _a,
        _b,
        _c,
      ]);
    },
  );

  test('rescue rejects execution inside a caller-owned transaction', () async {
    final request = _select(await preview());
    final result = await db.transaction(() => run(request));
    expect(result.status, RescueExecutionStatus.accessUnavailable);
    await expectNoCommit();
    expect((await run(request)).status, RescueExecutionStatus.committed);
  });

  for (final row in [
    _existing(title: '変更済み'),
    _existing(micros: 1700000000000000),
    _existing(trashed: true),
  ]) {
    test(
      'conflict preserves existing data and requires explicit choice (${row.title}, ${row.status}, ${row.updatedAt})',
      () async {
        await db.saveDraft(row);
        final view = await preview();
        expect(
          (await run(_select(view, selection: RescueSelection.adopt))).status,
          RescueExecutionStatus.confirmationRequired,
        );
        final result = await run(_select(view));
        expect(result.status, RescueExecutionStatus.committed);
        expect(result.entries.single.disposition, RescueDisposition.newId);
        expect(result.entries.single.targetId, isNot(_a));
        final original = (await db.listDrafts(row.status))
            .singleWhere((item) => item.id == _a);
        expect(original.title, row.title);
        expect(original.updatedAt, row.updatedAt);
        expect(original.deletedAt, row.deletedAt);
      },
    );
  }

  test(
    'true timestamp-only variants are both represented with explicit choice',
    () async {
      response = _reply(
        swift: [_article(_a)],
        defaults: [_article(_a, bits: '41c0000000000002')],
      );
      final view = await preview();
      expect(_keys(view), hasLength(2));
      final result = await run(
        view.createRequest(
          selections: {
            for (final key in _keys(view)) key: RescueSelection.adoptExplicitly,
          },
          confirmedBothVersions: {_a},
        ),
      );
      expect(result.status, RescueExecutionStatus.committed);
      expect(
        result.entries.map((entry) => entry.targetId).toSet(),
        hasLength(2),
      );
    },
  );

  test(
    'after edit, trash, restore or removal the same old version stays rescued',
    () async {
      final first = await run(_select(await preview()));
      expect(first.status, RescueExecutionStatus.committed);
      var expected = RescueExecutionStatus.alreadyRescued;
      expect((await run(_select(await preview()))).status, expected);
      await db.saveDraft(_existing(title: '救出後に更新'));
      expect((await run(_select(await preview()))).status, expected);
      await db.moveToTrash(_a);
      expect((await run(_select(await preview()))).status, expected);
      expect((await db.listDrafts(DraftStatus.trashed)).single.title, '救出後に更新');
      await db.restoreDraft(_a);
      expect((await run(_select(await preview()))).status, expected);
      await db.moveToTrash(_a);
      await db.deletePermanently(_a);
      expect((await run(_select(await preview()))).status, expected);
      expect(await db.listDrafts(DraftStatus.active), isEmpty);

      response = _reply(swift: [_article(_a, title: '旧データの別版')]);
      final next = await run(_select(await preview()));
      expect(next.status, RescueExecutionStatus.committed);
      expect(next.entries.single.disposition, RescueDisposition.newId);
      expect(next.entries.single.targetId, isNot(_a));
      expect(await db.listRescueRuns(), hasLength(2));
    },
  );

  test(
    'unknown automatic history needs item confirmation and keeps old receipt',
    () async {
      await db.importLegacyIosData([], []);
      final view = await preview();
      expect(
        (await run(_select(view, selection: RescueSelection.adopt))).status,
        RescueExecutionStatus.confirmationRequired,
      );
      expect(await db.listRescueRuns(), isEmpty);
      expect(await db.hasCompletedLegacyIosMigration(), isTrue);
      expect((await run(_select(view))).createdReceipt, isFalse);
    },
  );

  test('missing choices or an altered choice key cannot complete initial migration', () async {
    response = _reply(swift: [_article(_a), _article(_b)]);
    final view = await preview();
    final keys = _keys(view).toList();
    expect(
      (await run(
        view.createRequest(
          selections: {keys.first: RescueSelection.adoptExplicitly},
        ),
      )).status,
      RescueExecutionStatus.invalidSelection,
    );
    final key = keys.last;
    expect(
      (await run(
        view.createRequest(
          selections: {
            keys.first: RescueSelection.adoptExplicitly,
            (
              kind: key.kind,
              source: key.source,
              originalId: key.originalId,
              fingerprintVersion: key.fingerprintVersion + 1,
              digest: key.digest,
            ): RescueSelection.adoptExplicitly,
          },
        ),
      )).status,
      RescueExecutionStatus.invalidSelection,
    );
    await expectNoCommit();
  });

  test(
    'clean zero and confirmed all-excluded use the defined receipt outcomes',
    () async {
      final view = await preview();
      expect(
        (await run(_select(view, selection: RescueSelection.exclude))).status,
        RescueExecutionStatus.confirmationRequired,
      );
      await expectNoCommit();
      final excluded = await run(
        _select(view, selection: RescueSelection.exclude, allExcluded: true),
      );
      expect(excluded.run!.completion, RescueCompletion.allExcluded);
      expect(excluded.createdReceipt, isTrue);
      expect(await db.listDrafts(DraftStatus.active), isEmpty);
    },
  );

  test(
    'clean zero creates a receipt, inconsistent zero stays pending',
    () async {
      response = _reply(
        swiftStatus: 'missing',
        defaultsStatus: 'missing',
        flag: true,
      );
      expect(
        (await run(_select(await preview()))).status,
        RescueExecutionStatus.reviewRequired,
      );
      await expectNoCommit();
      response = _reply(swiftStatus: 'missing', defaultsStatus: 'missing');
      final empty = await run(_select(await preview()));
      expect(empty.run!.completion, RescueCompletion.empty);
      expect(empty.createdReceipt, isTrue);
    },
  );

  test('a surviving template cannot resolve an inconsistent initial article source', () async {
    response = _reply(
      templates: [_template(_b, '自作', 0)],
      swiftStatus: 'missing',
      defaultsStatus: 'missing',
      flag: true,
    );
    final result = await run(_select(await preview()));
    expect(result.status, RescueExecutionStatus.reviewRequired);
    expect(await db.listCustomTemplates(), isEmpty);
    await expectNoCommit();
  });

  test(
    'confirmed partial rescue is distinguished from complete migration',
    () async {
      response = _reply(swift: [_article(_a)], defaultsStatus: 'corrupt');
      final view = await preview();
      expect(
        (await run(_select(view))).status,
        RescueExecutionStatus.confirmationRequired,
      );
      await expectNoCommit();
      final partial = await run(_select(view, corruption: true));
      expect(partial.run!.completion, RescueCompletion.partial);
      expect(partial.createdReceipt, isTrue);
    },
  );

  test(
    'corrupt zero, both articles corrupt and unavailable stay pending',
    () async {
      response = _reply(defaultsStatus: 'corrupt');
      expect(
        (await run(_select(await preview(), corruption: true))).status,
        RescueExecutionStatus.sourceCorrupt,
      );
      response = _reply(
        swiftStatus: 'corrupt',
        defaultsStatus: 'corrupt',
        defaults: [_article(_a)],
      );
      expect(
        (await run(_select(await preview(), corruption: true))).status,
        RescueExecutionStatus.sourceCorrupt,
      );
      response = _reply(swift: [_article(_a)], defaultsStatus: 'unavailable');
      expect(
        (await run(_select(await preview(), corruption: true))).status,
        RescueExecutionStatus.sourceUnavailable,
      );
      await expectNoCommit();
    },
  );

  test('changed or disappeared source invalidates the whole selection and confirmations', () async {
    final selection = _select(await preview());
    response = _reply(swift: [_article(_a, bits: '41c0000000000002')]);
    expect((await run(selection)).status, RescueExecutionStatus.reviewRequired);
    response = _reply();
    expect((await run(selection)).status, RescueExecutionStatus.reviewRequired);
    await expectNoCommit();
  });

  test(
    'changed target and history are checked after the native reread',
    () async {
      final selection = _select(await preview());
      onRead = () => db.saveDraft(_existing(title: '再取得中の更新'));
      expect(
        (await run(selection)).status,
        RescueExecutionStatus.reviewRequired,
      );
      expect((await db.listDrafts(DraftStatus.active)).single.title, '再取得中の更新');
      onRead = null;

      final beforeHistory = await preview();
      final first = await run(
        _select(
          await preview(),
          selection: RescueSelection.exclude,
          allExcluded: true,
        ),
      );
      expect(first.status, RescueExecutionStatus.committed);
      expect(
        (await run(_select(beforeHistory))).status,
        RescueExecutionStatus.reviewRequired,
      );
      expect(await db.listRescueRuns(), hasLength(1));
    },
  );

  for (final (table, condition, failure) in [
    ('rescue_runs', '', "ABORT, 'after state claim'"),
    ('custom_templates', '', "ABORT, 'template fault'"),
    ('drafts', "WHEN NEW.id = '$_b'", "ABORT, 'private payload'"),
    (
      'rescue_entries',
      "WHEN NEW.original_id = '$_b'",
      "ABORT, 'private payload'",
    ),
    ('migration_receipts', '', "ABORT, 'private payload'"),
    ('rescue_entries', "WHEN NEW.original_id = '$_b'", 'IGNORE'),
    ('migration_receipts', '', 'IGNORE'),
  ]) {
    test(
      'SQLite failure ($failure) at $table rolls back all writes and permits same-request retry',
      () async {
        response = _reply(
          swift: [_article(_a), _article(_b)],
          templates: [_template(_c, '旧テンプレート', 0)],
        );
        await db.customStatement('''
        CREATE TRIGGER fail_rescue BEFORE INSERT ON $table $condition
        BEGIN SELECT RAISE($failure); END
      ''');
        final observed = <int>[];
        final firstObservation = Completer<void>();
        final subscription = db.select(db.drafts).watch().listen((rows) {
          observed.add(rows.length);
          if (!firstObservation.isCompleted) firstObservation.complete();
        });
        addTearDown(subscription.cancel);
        await firstObservation.future;
        final selection = _select(await preview());
        final failed = await run(selection);
        expect(failed.status, RescueExecutionStatus.rolledBack);
        expect(failed.run, isNull);
        expect(failed.entries, isEmpty);
        await expectNoCommit();
        expect(await db.listCustomTemplates(), isEmpty);
        expect(
          (await db.readRescueAttempt(selection.runId)).status,
          RescueAttemptStatus.pending,
        );
        expect(await db.listRescueEntries(selection.runId), isEmpty);
        await Future<void>.delayed(Duration.zero);
        expect(observed.every((count) => count == 0), isTrue);
        await db.customStatement('DROP TRIGGER fail_rescue');
        final retried = await run(selection);
        expect(retried.status, RescueExecutionStatus.committed);
        expect(retried.inserted(RescueDataKind.article), 2);
        expect(await db.hasCompletedLegacyIosMigration(), isTrue);
        await subscription.cancel();
      },
    );
  }

  test(
    'parallel requests are blocked; a lost response replays persisted results',
    () async {
      final selection = _select(await preview());
      final different = _select(await preview());
      final reading = Completer<void>();
      final proceed = Completer<void>();
      onRead = () async {
        reading.complete();
        await proceed.future;
      };
      final first = run(selection);
      await reading.future;
      try {
        expect((await run(selection)).status, RescueExecutionStatus.busy);
        expect((await run(different)).status, RescueExecutionStatus.busy);
      } finally {
        proceed.complete();
      }
      await first;
      onRead = () => throw StateError('must not read the source on replay');
      final replay = await run(selection);
      expect(replay.status, RescueExecutionStatus.replayed);
      expect(replay.inserted(RescueDataKind.article), 1);
      expect(replay.entries.single.targetId, _a);
      expect(
        (await db.findLegacyIosRescueResult(selection.runId))!.entries,
        replay.entries,
      );
      expect(await db.listRescueRuns(), hasLength(1));
      expect(await db.listDrafts(DraftStatus.active), hasLength(1));
      expect(await db.hasCompletedLegacyIosMigration(), isTrue);
    },
  );

  test('two SQLite connections can recover the same committed run without reinserting', () async {
    final folder = await Directory.systemTemp.createTemp();
    final file = File('${folder.path}/rescue.sqlite');
    final left = ArticleDatabase(NativeDatabase(file));
    final right = ArticleDatabase(NativeDatabase(file));
    addTearDown(() async {
      await left.close();
      await right.close();
      await folder.delete(recursive: true);
    });
    await left.customSelect('PRAGMA journal_mode = WAL').get();
    await right.hasCompletedLegacyIosMigration();
    final leftAccess = left.holdNormalWritesForLegacyMigration();
    final rightAccess = right.holdNormalWritesForLegacyMigration();
    final selection = _select((await left.prepareLegacyIosRescue())!);
    expect(
      (await left.registerRescueAttempt(leftAccess, selection.runId)).status,
      RescueAttemptStatus.registered,
    );
    final outcomes = await Future.wait([
      left.executeLegacyIosRescue(leftAccess, selection),
      right.executeLegacyIosRescue(rightAccess, selection),
    ]);
    expect(
      outcomes.where(
        (result) => result.status == RescueExecutionStatus.committed,
      ),
      hasLength(1),
    );
    onRead = () => throw StateError('replay must not read the old store');
    final replay = await right.executeLegacyIosRescue(rightAccess, selection);
    expect(replay.status, RescueExecutionStatus.replayed);
    expect(replay.entries.single.targetId, _a);
    expect(await right.listDrafts(DraftStatus.active), hasLength(1));
    expect(await right.listRescueRuns(), hasLength(1));
    expect(await right.hasCompletedLegacyIosMigration(), isTrue);
  });
}
