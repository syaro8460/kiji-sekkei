import 'package:drift/native.dart';
import 'package:flutter_app/models/article_draft.dart';
import 'package:flutter_app/models/article_template.dart';
import 'package:flutter_app/storage/article_database.dart';
import 'package:flutter_app/storage/legacy_ios_rescue.dart';
import 'package:flutter_app/storage/legacy_ios_rescue_assessment.dart';
import 'package:flutter_app/storage/rescue_history.dart';
import 'package:flutter_test/flutter_test.dart';

const _a = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _b = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _target = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const _run = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
final _time = DateTime.fromMicrosecondsSinceEpoch(
  1700000000123456,
  isUtc: true,
);

ArticleDraft _draft(String id, {String title = '記事', DateTime? at}) =>
    ArticleDraft(
      id: id,
      title: title,
      articleType: '日記',
      questions: ['質問', '質問'],
      answers: {'質問': ''},
      tags: ['二', '一'],
      updatedAt: at ?? _time,
    );

LegacyRescueCandidate<ArticleDraft> _article(
  RescueSource source, {
  String id = _a,
  String title = '記事',
  String bits = '41c0000000000001',
}) {
  final registration = _draft(id, title: title);
  final original = <String, Object?>{
    'title': title,
    'articleType': registration.articleType,
    'questions': registration.questions,
    'answers': registration.answers,
    'tags': registration.tags,
    'status': 'active',
    'updatedAtBits': bits,
  };
  return (
    sourceUuid: id.toUpperCase(),
    identity: RescueCandidate(
      kind: RescueDataKind.article,
      source: source,
      originalId: id.toUpperCase(),
      fingerprint: RescueFingerprint.sourceV1(RescueDataKind.article, original),
    ),
    comparison: original,
    registration: registration,
    position: null,
  );
}

LegacyRescueSnapshot _snapshot({
  List<LegacyRescueCandidate<ArticleDraft>> swift = const [],
  List<LegacyRescueCandidate<ArticleDraft>> defaults = const [],
  List<LegacyRescueCandidate<ArticleTemplate>> templates = const [],
  RescueReadStatus swiftStatus = RescueReadStatus.available,
  RescueReadStatus defaultsStatus = RescueReadStatus.available,
  bool? flag,
}) => (
  swiftDataArticles: (status: swiftStatus, candidates: swift),
  userDefaultsArticles: (status: defaultsStatus, candidates: defaults),
  userDefaultsTemplates: (
    status: RescueReadStatus.available,
    candidates: templates,
  ),
  legacyCompletionFlag: (
    status: flag == null
        ? RescueReadStatus.missing
        : RescueReadStatus.available,
    completed: flag,
  ),
);

void main() {
  late ArticleDatabase db;
  setUp(() => db = ArticleDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('groups only the same original and content version, preserving both aliases', () async {
    final one = _article(RescueSource.swiftData);
    final alias = _article(RescueSource.userDefaults);
    final independent = _article(RescueSource.userDefaults, id: _b);
    final input = _snapshot(swift: [one], defaults: [alias, independent]);
    final result = await assessLegacyIosRescue(db, input);
    final groups = result.articlesByOriginalId;
    expect(groups.map((group) => group.originalId), [_a, _b]);
    expect(
      groups.first.variants.single.map((row) => row.candidate.identity.source),
      [RescueSource.swiftData, RescueSource.userDefaults],
    );
    expect(groups.first.requiresVersionChoice, isFalse);
    expect(
      groups.first.variants.single.first.requiresExplicitSelection,
      isFalse,
    );
    expect(
      groups.last.variants.single.single.requiresExplicitSelection,
      isTrue,
    );
    final again = await assessLegacyIosRescue(db, input);
    Object decisions(LegacyRescueAssessment evidence) => [
      for (final group in evidence.articlesByOriginalId)
        for (final variant in group.variants)
          for (final row in variant)
            (
              row.candidate.identity.originalId,
              row.candidate.identity.source,
              row.candidate.identity.fingerprint.digest,
              row.history,
              row.original,
              row.pastTarget,
              row.canReuseOriginal,
              row.requiresExplicitSelection,
              row.blocksRescue,
            ),
    ];
    expect(decisions(again), decisions(result));
  });

  test('same UUID with distinct raw dates or content remains a deliberate version choice', () async {
    for (final different in [
      _article(RescueSource.userDefaults, bits: '41c0000000000002'),
      _article(RescueSource.userDefaults, title: '別記事'),
    ]) {
      final result = await assessLegacyIosRescue(
        db,
        _snapshot(
          swift: [_article(RescueSource.swiftData)],
          defaults: [different],
        ),
      );
      final group = result.articlesByOriginalId.single;
      expect(group.requiresVersionChoice, isTrue);
      expect(group.variants, hasLength(2));
      expect(
        group.variants.every(
          (variant) => variant.single.requiresExplicitSelection,
        ),
        isTrue,
      );
    }
  });

  test('receipt alone is unknown; exact reuse, conflicts and JSON precision stay distinct', () async {
    final one = _article(RescueSource.swiftData);
    final input = _snapshot(
      swift: [one],
      defaults: [_article(RescueSource.userDefaults)],
    );
    Future<RescueAssessment<ArticleDraft>> inspect() async =>
        (await assessLegacyIosRescue(
          db,
          input,
        )).articlesByOriginalId.single.variants.single.first;

    await db.importLegacyIosData([], []);
    expect((await inspect()).history, RescueHistoryMatch.unknown);
    expect((await inspect()).requiresExplicitSelection, isTrue);
    await db.saveDraft(_draft(_a));
    expect((await inspect()).original.content, RescueContentMatch.exact);
    expect((await inspect()).canReuseOriginal, isTrue);
    await db.restoreBackup(await db.exportBackup());
    expect(
      (await inspect()).original.content,
      RescueContentMatch.timestampPrecisionDifference,
    );
    expect((await inspect()).canReuseOriginal, isFalse);
    expect((await inspect()).requiresExplicitSelection, isTrue);
    await db.saveDraft(_draft(_a, title: '競合'));
    expect((await inspect()).original.content, RescueContentMatch.different);
    await db.moveToTrash(_a, now: _time);
    expect((await inspect()).original.draftStatus, DraftStatus.trashed);
    expect((await inspect()).canReuseOriginal, isFalse);
  });

  test('tracks the recorded target after editing, trash, restore and permanent removal', () async {
    final one = _article(RescueSource.swiftData);
    final alias = _article(RescueSource.userDefaults);
    final input = _snapshot(swift: [one], defaults: [alias]);
    final access = db.holdNormalWritesForLegacyMigration();
    await db.registerRescueAttempt(access, _run);
    await access.runMigration(
      () => db.commitRescueRun(
        runId: _run,
        kind: RescueRunKind.initial,
        recordedAt: _time,
        decisions: [
          RescueDecision(
            candidate: one.identity,
            disposition: RescueDisposition.newId,
            targetId: _target,
          ),
        ],
        persistAndVerifyTargets: () => db.customStatement(
          "INSERT INTO drafts VALUES (?, '記事', '日記', '[\"質問\",\"質問\"]', '{\"質問\":\"\"}', '[\"二\",\"一\"]', ?, 'active', NULL)",
          [_target, _time.microsecondsSinceEpoch],
        ),
      ),
    );
    access.allowNormalWrites();

    Future<RescueAssessment<ArticleDraft>> inspect() async {
      final rows = (await assessLegacyIosRescue(
        db,
        input,
      )).articlesByOriginalId.single.variants.single;
      expect(
        rows.every((row) => row.blocksRescue && !row.canReuseOriginal),
        isTrue,
      );
      expect(rows.map((row) => row.pastTarget!.uuid), [_target, _target]);
      return rows.last;
    }

    expect((await inspect()).pastTarget!.content, RescueContentMatch.exact);
    await db.saveDraft(_draft(_target, title: '編集済み'));
    expect((await inspect()).pastTarget!.content, RescueContentMatch.different);
    expect((await inspect()).history, RescueHistoryMatch.rescued);
    await db.moveToTrash(_target, now: _time);
    expect((await inspect()).pastTarget!.draftStatus, DraftStatus.trashed);
    await db.restoreDraft(_target, now: _time);
    expect((await inspect()).pastTarget!.draftStatus, DraftStatus.active);
    expect((await inspect()).history, RescueHistoryMatch.rescued);
    await db.moveToTrash(_target, now: _time);
    await db.deletePermanently(_target);
    expect((await inspect()).history, RescueHistoryMatch.targetMissing);
    expect((await inspect()).pastTarget!.content, RescueContentMatch.missing);
    final reserved = await assessLegacyIosRescue(
      db,
      _snapshot(defaults: [_article(RescueSource.userDefaults, id: _target)]),
    );
    final absent = reserved.articlesByOriginalId.single.variants.single.single;
    expect(absent.original.content, RescueContentMatch.missing);
    expect(absent.originalIdReservedByOtherOrigin, isTrue);
    expect(absent.requiresExplicitSelection, isTrue);
    expect(await db.listRescueEntries(_run), hasLength(1));
  });

  test('partial corruption preserves candidates; unavailable sources block reuse and execution', () async {
    await db.saveDraft(_draft(_a));
    final corrupted = await assessLegacyIosRescue(
      db,
      _snapshot(
        swift: [_article(RescueSource.swiftData)],
        swiftStatus: RescueReadStatus.corrupt,
      ),
    );
    expect(corrupted.hasCorruptSource, isTrue);
    expect(
      corrupted
          .articlesByOriginalId
          .single
          .variants
          .single
          .single
          .requiresExplicitSelection,
      isTrue,
    );
    final unavailable = await assessLegacyIosRescue(
      db,
      _snapshot(
        swift: [_article(RescueSource.swiftData)],
        defaultsStatus: RescueReadStatus.unavailable,
      ),
    );
    expect(unavailable.hasUnavailableSource, isTrue);
    final row = unavailable.articlesByOriginalId.single.variants.single.single;
    expect(row.original.content, RescueContentMatch.exact);
    expect(row.blocksRescue, isTrue);
    expect(row.canReuseOriginal, isFalse);
    final entirelyUnavailable = await assessLegacyIosRescue(
      db,
      _snapshot(
        swiftStatus: RescueReadStatus.unavailable,
        defaultsStatus: RescueReadStatus.unavailable,
      ),
    );
    expect(entirelyUnavailable.articlesByOriginalId, isEmpty);
    expect(entirelyUnavailable.hasUnavailableSource, isTrue);
  });

  test('a corrupt local row and a failed database read cannot be treated as absence', () async {
    await db.saveDraft(_draft(_a));
    await db.customStatement("UPDATE drafts SET answers = 'bad JSON'");
    final input = _snapshot(swift: [_article(RescueSource.swiftData)]);
    final corrupt = await assessLegacyIosRescue(db, input);
    expect(
      corrupt
          .articlesByOriginalId
          .single
          .variants
          .single
          .single
          .original
          .content,
      RescueContentMatch.unknown,
    );
    expect(
      corrupt.articlesByOriginalId.single.variants.single.single.blocksRescue,
      isTrue,
    );
    await db.customStatement('DROP TABLE rescue_entries');
    final broken = await assessLegacyIosRescue(db, input);
    expect(broken.localReadUnavailable, isTrue);
    expect(broken.hasFlutterReceipt, isNull);
    expect(
      broken.articlesByOriginalId.single.variants.single.single.history,
      RescueHistoryMatch.unknown,
    );
  });

  test('template comparison preserves position and reads without changing rows or history', () async {
    final template = ArticleTemplate(
      id: _a,
      name: '自作',
      questions: ['質問', '質問'],
    );
    await db.saveCustomTemplate(template);
    await db.saveDraft(_draft(_a));
    await db.importLegacyIosData([], []);
    final before = await db.exportBackup(now: _time);
    final fields = <String, Object?>{
      'name': template.name,
      'questions': template.questions,
      'iconName': template.iconName,
      'isBuiltIn': false,
    };
    db.holdNormalWritesForLegacyMigration();
    final result = await assessLegacyIosRescue(
      db,
      _snapshot(
        swift: [_article(RescueSource.swiftData)],
        flag: true,
        templates: [
          (
            sourceUuid: template.id,
            identity: RescueCandidate(
              kind: RescueDataKind.template,
              source: RescueSource.userDefaults,
              originalId: template.id,
              fingerprint: RescueFingerprint.sourceV1(
                RescueDataKind.template,
                fields,
              ),
            ),
            comparison: fields,
            registration: template,
            position: 23,
          ),
        ],
      ),
    );
    expect(result.localReadUnavailable, isFalse);
    expect(result.hasFlutterReceipt, isTrue);
    expect(result.source.legacyCompletionFlag.completed, isTrue);
    expect(result.templates.single.canReuseOriginal, isTrue);
    expect(result.templates.single.original.templatePosition, isNot(23));
    expect(await db.exportBackup(now: _time), before);
    expect(await db.listRescueRuns(), isEmpty);
    expect(await db.hasCompletedLegacyIosMigration(), isTrue);
  });
}
