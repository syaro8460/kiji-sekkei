import 'package:flutter/foundation.dart' show listEquals, mapEquals;

import '../models/article_draft.dart';
import '../models/article_template.dart';
import 'article_database.dart';
import 'legacy_ios_rescue.dart';
import 'rescue_history.dart';

enum RescueContentMatch {
  missing,
  exact,
  timestampPrecisionDifference,
  different,
  unknown,
}

enum RescueHistoryMatch {
  notRecorded,
  excluded,
  unknown,
  rescued,
  targetMissing,
}

typedef RescueLocalMatch = ({
  String uuid,
  RescueContentMatch content,
  DraftStatus? draftStatus,
  int? templatePosition,
});

typedef RescueAssessment<T> = ({
  LegacyRescueCandidate<T> candidate,
  RescueLocalMatch original,
  RescueHistoryMatch history,
  List<RescueEntryRow> relevantHistory,
  RescueLocalMatch? pastTarget,
  bool originalIdReservedByHistory,
  bool originalIdReservedByOtherOrigin,
  bool conflictingHistory,
  bool canReuseOriginal,
  bool requiresExplicitSelection,
  bool blocksRescue,
});

// Each variant contains aliases with the same version and fingerprint.
// A group with multiple variants requires a choice; the UI must not preselect both.
typedef RescueVariant<T> = List<RescueAssessment<T>>;
typedef RescueArticleGroup = ({
  String originalId,
  List<RescueVariant<ArticleDraft>> variants,
  bool requiresVersionChoice,
});

typedef LegacyRescueAssessment = ({
  LegacyRescueSnapshot source,
  List<RescueArticleGroup> articlesByOriginalId,
  List<RescueAssessment<ArticleTemplate>> templates,
  bool? hasFlutterReceipt,
  bool localReadUnavailable,
  bool hasCorruptSource,
  bool hasUnavailableSource,
  bool legacyFlagConflictsWithSources,
});

/// Produces evidence for selection. Any execution must repeat the source and
/// database validation against fresh snapshots before writing.
Future<LegacyRescueAssessment> assessLegacyIosRescue(
  ArticleDatabase database,
  LegacyRescueSnapshot snapshot,
) async {
  RescueLocalEvidence? local;
  try {
    local = await database.readRescueEvidence(legacyRescueIdentities(snapshot));
  } catch (_) {
    // A failed DB read is evidence of neither an absent target nor an empty DB.
  }
  return assessLegacyIosRescueEvidence(snapshot, local);
}

Iterable<RescueCandidate> legacyRescueIdentities(
  LegacyRescueSnapshot snapshot,
) => [
  for (final item in snapshot.swiftDataArticles.candidates) item.identity,
  for (final item in snapshot.userDefaultsArticles.candidates) item.identity,
  for (final item in snapshot.userDefaultsTemplates.candidates) item.identity,
];

LegacyRescueAssessment assessLegacyIosRescueEvidence(
  LegacyRescueSnapshot snapshot,
  RescueLocalEvidence? local,
) {
  final articles = [
    ...snapshot.swiftDataArticles.candidates,
    ...snapshot.userDefaultsArticles.candidates,
  ];
  final templates = snapshot.userDefaultsTemplates.candidates;
  final sourceStates = [
    snapshot.swiftDataArticles.status,
    snapshot.userDefaultsArticles.status,
    snapshot.userDefaultsTemplates.status,
    snapshot.legacyCompletionFlag.status,
  ];
  final unavailable = sourceStates.contains(RescueReadStatus.unavailable);
  final corrupt = sourceStates.contains(RescueReadStatus.corrupt);
  final flagConflict =
      snapshot.legacyCompletionFlag.completed == true &&
      (snapshot.swiftDataArticles.status == RescueReadStatus.missing ||
          snapshot.userDefaultsArticles.status == RescueReadStatus.missing);

  final grouped =
      <String, Map<(int, String), List<LegacyRescueCandidate<ArticleDraft>>>>{};
  for (final article in articles) {
    final identity = article.identity;
    final variants = grouped.putIfAbsent(identity.originalId, () => {});
    final version = identity.fingerprint;
    (variants[(version.version, version.digest)] ??= []).add(article);
  }

  return (
    source: snapshot,
    articlesByOriginalId: List<RescueArticleGroup>.unmodifiable([
      for (final entry in grouped.entries)
        (
          originalId: entry.key,
          requiresVersionChoice: entry.value.length > 1,
          variants: List<RescueVariant<ArticleDraft>>.unmodifiable([
            for (final matches in entry.value.values)
              List<RescueAssessment<ArticleDraft>>.unmodifiable([
                for (final candidate in matches)
                  _assess(
                    candidate,
                    local,
                    manual:
                        corrupt ||
                        entry.value.length > 1 ||
                        matches.length == 1,
                    unavailable: unavailable,
                  ),
              ]),
          ]),
        ),
    ]),
    templates: List<RescueAssessment<ArticleTemplate>>.unmodifiable([
      for (final candidate in templates)
        _assess(candidate, local, manual: true, unavailable: unavailable),
    ]),
    hasFlutterReceipt: local?.hasReceipt,
    localReadUnavailable: local == null,
    hasCorruptSource: corrupt,
    hasUnavailableSource: unavailable,
    legacyFlagConflictsWithSources: flagConflict,
  );
}

RescueAssessment<T> _assess<T>(
  LegacyRescueCandidate<T> candidate,
  RescueLocalEvidence? local, {
  required bool manual,
  required bool unavailable,
}) {
  final identity = candidate.identity;
  final original = _match(local, candidate.registration, identity.originalId);
  final sameOrigin = (local?.history ?? const <RescueEntryRow>[]).where(
    (row) =>
        row.dataKind == identity.kind && row.originalId == identity.originalId,
  );
  final matchingHistory = sameOrigin
      .where(
        (row) =>
            row.fingerprintVersion == identity.fingerprint.version &&
            row.digest == identity.fingerprint.digest &&
            (row.targetId != null || row.source == identity.source),
      )
      .toList();
  final targets = {for (final row in matchingHistory) ?row.targetId};
  final target = targets.length == 1
      ? _match(local, candidate.registration, targets.single)
      : null;
  final incompatibleHistory = sameOrigin.any(
    (row) =>
        row.targetId != null &&
        row.fingerprintVersion != identity.fingerprint.version,
  );
  final history = switch (target?.content) {
    RescueContentMatch.missing => RescueHistoryMatch.targetMissing,
    RescueContentMatch.unknown => RescueHistoryMatch.unknown,
    RescueContentMatch() => RescueHistoryMatch.rescued,
    null when local == null || targets.length > 1 || incompatibleHistory =>
      RescueHistoryMatch.unknown,
    null when matchingHistory.isNotEmpty => RescueHistoryMatch.excluded,
    null when local.hasLocalDataOrReceipt => RescueHistoryMatch.unknown,
    null => RescueHistoryMatch.notRecorded,
  };
  final reservations =
      local?.history.where(
        (row) =>
            row.dataKind == identity.kind &&
            row.targetId == identity.originalId,
      ) ??
      const <RescueEntryRow>[];
  final reserved = reservations.isNotEmpty;
  final reservedByOther = reservations.any(
    (row) => row.originalId != identity.originalId,
  );
  final blocked =
      unavailable ||
      targets.isNotEmpty ||
      incompatibleHistory ||
      original.content == RescueContentMatch.unknown;
  return (
    candidate: candidate,
    original: original,
    history: history,
    relevantHistory: List.unmodifiable(matchingHistory),
    pastTarget: target,
    originalIdReservedByHistory: reserved,
    originalIdReservedByOtherOrigin: reservedByOther,
    conflictingHistory: incompatibleHistory || targets.length > 1,
    canReuseOriginal:
        !blocked &&
        !reservedByOther &&
        original.content == RescueContentMatch.exact,
    requiresExplicitSelection:
        !blocked &&
        (history == RescueHistoryMatch.excluded ||
            (history == RescueHistoryMatch.unknown &&
                original.content != RescueContentMatch.exact) ||
            manual ||
            reservedByOther ||
            original.content == RescueContentMatch.different ||
            original.content ==
                RescueContentMatch.timestampPrecisionDifference ||
            (reserved && original.content == RescueContentMatch.missing)),
    blocksRescue: blocked,
  );
}

RescueLocalMatch _match(RescueLocalEvidence? local, Object? source, String id) {
  RescueLocalMatch match(
    RescueContentMatch content, {
    DraftStatus? status,
    int? position,
  }) => (
    uuid: id,
    content: content,
    draftStatus: status,
    templatePosition: position,
  );
  if (local == null) return match(RescueContentMatch.unknown);

  if (source is ArticleDraft) {
    final draft = local.articles[id];
    if (draft == null) {
      return match(
        local.articles.containsKey(id)
            ? RescueContentMatch.unknown
            : RescueContentMatch.missing,
      );
    }
    final otherFieldsMatch =
        draft.title == source.title &&
        draft.articleType == source.articleType &&
        listEquals(draft.questions, source.questions) &&
        mapEquals(draft.answers, source.answers) &&
        listEquals(draft.tags, source.tags) &&
        draft.status == source.status;
    final updated = (
      draft.updatedAt.microsecondsSinceEpoch,
      source.updatedAt.microsecondsSinceEpoch,
    );
    final deleted = (
      draft.deletedAt?.microsecondsSinceEpoch,
      source.deletedAt?.microsecondsSinceEpoch,
    );
    final content = !otherFieldsMatch
        ? RescueContentMatch.different
        : updated.$1 == updated.$2 && deleted.$1 == deleted.$2
        ? RescueContentMatch.exact
        : _secondsCompatible(updated.$1, updated.$2) &&
              _secondsCompatible(deleted.$1, deleted.$2)
        ? RescueContentMatch.timestampPrecisionDifference
        : RescueContentMatch.different;
    return match(content, status: draft.status);
  }

  if (source is ArticleTemplate) {
    final row = local.templates[id];
    if (row == null) {
      return match(
        local.templates.containsKey(id)
            ? RescueContentMatch.unknown
            : RescueContentMatch.missing,
      );
    }
    final template = row.template;
    final exact =
        template.name == source.name &&
        template.iconName == source.iconName &&
        template.isBuiltIn == source.isBuiltIn &&
        listEquals(template.questions, source.questions);
    return match(
      exact ? RescueContentMatch.exact : RescueContentMatch.different,
      position: row.position,
    );
  }
  return match(RescueContentMatch.unknown);
}

// This describes a possible old JSON truncation. It never grants reuse.
bool _secondsCompatible(int? a, int? b) {
  if (a == b) return true;
  if (a == null || b == null) return false;
  const second = Duration.microsecondsPerSecond;
  final aFraction = a % second;
  final bFraction = b % second;
  return (aFraction == 0 || bFraction == 0) && a - aFraction == b - bFraction;
}
