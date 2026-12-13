part of 'article_database.dart';

typedef RescueSelectionKey = ({
  RescueDataKind kind,
  RescueSource source,
  String originalId,
  int fingerprintVersion,
  String digest,
});

RescueSelectionKey rescueSelectionKey(RescueCandidate candidate) => (
  kind: candidate.kind,
  source: candidate.source,
  originalId: candidate.originalId,
  fingerprintVersion: candidate.fingerprint.version,
  digest: candidate.fingerprint.digest,
);

enum RescueSelection { exclude, adopt, adoptExplicitly }

enum RescueExecutionStatus {
  committed,
  replayed,
  reviewRequired,
  invalidSelection,
  confirmationRequired,
  sourceUnavailable,
  sourceCorrupt,
  alreadyRescued,
  busy,
  accessUnavailable,
  rolledBack,
  databaseFailure,
}

final class RescueExecutionPreview {
  RescueExecutionPreview._(
    this.assessment,
    this._sourceStamp,
    this._localStamp,
  );

  final LegacyRescueAssessment assessment;
  final String _sourceStamp;
  final String _localStamp;

  /// Select one representative key per variant; identical aliases share the
  /// decision. Confirmations are scoped to this immutable request.
  RescueExecutionRequest createRequest({
    required Map<RescueSelectionKey, RescueSelection> selections,
    Set<String> confirmedBothVersions = const {},
    bool confirmedCorruption = false,
    bool confirmedAllExcluded = false,
  }) => RescueExecutionRequest._(
    newUuid(),
    _sourceStamp,
    _localStamp,
    Map.unmodifiable(selections),
    Set.unmodifiable(confirmedBothVersions),
    confirmedCorruption,
    confirmedAllExcluded,
  );
}

final class RescueExecutionRequest {
  const RescueExecutionRequest._(
    this.runId,
    this._sourceStamp,
    this._localStamp,
    this._selections,
    this._confirmedBothVersions,
    this._confirmedCorruption,
    this._confirmedAllExcluded,
  );

  /// Persist this opaque ID before submitting if the caller needs to look up a
  /// committed result after process termination.
  final String runId;
  final String _sourceStamp;
  final String _localStamp;
  final Map<RescueSelectionKey, RescueSelection> _selections;
  final Set<String> _confirmedBothVersions;
  final bool _confirmedCorruption;
  final bool _confirmedAllExcluded;
}

final class RescueExecutionResult {
  const RescueExecutionResult._(
    this.status, [
    this.run,
    this.entries = const [],
  ]);

  final RescueExecutionStatus status;
  final RescueRunRow? run;
  final List<RescueEntryRow> entries;

  /// Whether the recorded run created the receipt, including on replay.
  bool get createdReceipt => run?.kind == RescueRunKind.initial;

  int inserted(RescueDataKind kind) =>
      _count(kind, RescueDisposition.originalId) +
      _count(kind, RescueDisposition.newId);

  int reused(RescueDataKind kind) => _count(kind, RescueDisposition.reused);

  int _count(RescueDataKind kind, RescueDisposition disposition) => {
    for (final entry in entries)
      if (entry.dataKind == kind && entry.disposition == disposition)
        entry.targetId,
  }.length;
}

// Counts live requests across connections in this isolate for UI recovery.
final _liveRescueExecutions = <String, int>{};

bool isLegacyIosRescueExecuting(String id) =>
    _liveRescueExecutions.containsKey(id);

extension LegacyIosRescueExecution on ArticleDatabase {
  /// Null indicates an inapplicable bundle. Read failures propagate through
  /// the existing sanitized bridge error or the fixed database failure code.
  Future<RescueExecutionPreview?> prepareLegacyIosRescue() async {
    final source = await readLegacyIosRescueCandidates();
    if (source == null) return null;
    try {
      return await _read(
        () => transaction(() async {
          final evidence = await _readRescueEvidence(
            legacyRescueIdentities(source),
          );
          return RescueExecutionPreview._(
            assessLegacyIosRescueEvidence(source, evidence),
            _sourceStamp(source),
            await _localStamp(source, evidence),
          );
        }),
      );
    } catch (_) {
      throw const LegacyIosImportFailure('rescue_read_failed');
    }
  }

  /// Reads an immutable committed result, even after the target was edited or
  /// removed. A missing run must never be interpreted as permission to retry
  /// with different selections.
  Future<RescueExecutionResult?> findLegacyIosRescueResult(String runId) async {
    try {
      final id = requireUuid(runId, 'runId');
      return await _read(
        () => transaction(
          () => _findRescueResult(id, RescueExecutionStatus.replayed),
        ),
      );
    } catch (_) {
      throw const LegacyIosImportFailure('rescue_read_failed');
    }
  }

  Future<RescueExecutionResult> executeLegacyIosRescue(
    LegacyMigrationAccess access,
    RescueExecutionRequest request,
  ) async {
    // The coordinator owns the commit boundary. Never report success from a
    // savepoint that an external transaction could subsequently roll back.
    if (Zone.current[_transactionScope] == true ||
        !identical(_writeGate.owner, access)) {
      return const RescueExecutionResult._(
        RescueExecutionStatus.accessUnavailable,
      );
    }
    if (_writeGate.migrationAttempt != null) {
      return const RescueExecutionResult._(RescueExecutionStatus.busy);
    }

    final id = request.runId;
    _liveRescueExecutions.update(id, (count) => count + 1, ifAbsent: () => 1);
    try {
      return await access._runExclusiveMigration(() async {
        final recorded = await findLegacyIosRescueResult(request.runId);
        if (recorded != null) return recorded;
        final attempt = await readRescueAttempt(request.runId);
        if (attempt.status != RescueAttemptStatus.pending) {
          return const RescueExecutionResult._(
            RescueExecutionStatus.databaseFailure,
          );
        }
        final LegacyRescueSnapshot? reply;
        try {
          reply = await readLegacyIosRescueCandidates();
        } catch (_) {
          return const RescueExecutionResult._(
            RescueExecutionStatus.sourceUnavailable,
          );
        }
        final source = reply;
        if (source == null) {
          return const RescueExecutionResult._(
            RescueExecutionStatus.sourceUnavailable,
          );
        }
        if (_rescueStates(source).contains(RescueReadStatus.unavailable)) {
          return const RescueExecutionResult._(
            RescueExecutionStatus.sourceUnavailable,
          );
        }
        if (_sourceStamp(source) != request._sourceStamp) {
          return const RescueExecutionResult._(
            RescueExecutionStatus.reviewRequired,
          );
        }
        if (!identical(_writeGate.owner, access) || !_writeGate._canMigrate) {
          return const RescueExecutionResult._(
            RescueExecutionStatus.accessUnavailable,
          );
        }

        return transaction(() async {
          try {
            final recorded = await _findRescueResult(
              request.runId,
              RescueExecutionStatus.replayed,
            );
            if (recorded != null) return recorded;
            final evidence = await _readRescueEvidence(
              legacyRescueIdentities(source),
            );
            if (await _localStamp(source, evidence) != request._localStamp) {
              return const RescueExecutionResult._(
                RescueExecutionStatus.reviewRequired,
              );
            }
            final assessment = assessLegacyIosRescueEvidence(source, evidence);
            return await _executeRescueTransaction(request, assessment);
          } on _RescueRejected {
            rethrow;
          } catch (error) {
            if (_isRescueSqliteLock(error)) rethrow;
            // Drift rolls back before propagating this marker. A failure
            // opening, committing or rolling back the transaction is separate.
            throw const _RescueTransactionFailure();
          }
        });
      });
    } on _RescueRejected catch (failure) {
      return RescueExecutionResult._(failure.status);
    } catch (error) {
      // Reconcile on a fresh snapshot after the transaction ended.
      try {
        final recorded = await findLegacyIosRescueResult(request.runId);
        if (recorded != null) return recorded;
        final current = await readRescueAttempt(request.runId);
        if (error is _RescueTransactionFailure &&
            current.status == RescueAttemptStatus.pending) {
          return const RescueExecutionResult._(
            RescueExecutionStatus.rolledBack,
          );
        }
      } catch (_) {
        // The outcome is unproven.
      }
      return const RescueExecutionResult._(
        RescueExecutionStatus.databaseFailure,
      );
    } finally {
      final remaining = _liveRescueExecutions[id]! - 1;
      if (remaining == 0) {
        _liveRescueExecutions.remove(id);
      } else {
        _liveRescueExecutions[id] = remaining;
      }
    }
  }

  Future<RescueExecutionResult?> _findRescueResult(
    String id,
    RescueExecutionStatus status,
  ) => _read(() async {
    final run = await (select(
      rescueRuns,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
    final attempt = await _inspectRescueAttempt(id);
    if (attempt.status == RescueAttemptStatus.inconsistent) {
      throw const LegacyIosImportFailure('rescue_ledger_mismatch');
    }
    if (run == null) return null;
    final entries =
        await (select(rescueEntries)
              ..where((row) => row.runId.equals(id))
              ..orderBy([
                (row) => OrderingTerm.asc(row.dataKind),
                (row) => OrderingTerm.asc(row.originalId),
                (row) => OrderingTerm.asc(row.source),
                (row) => OrderingTerm.asc(row.digest),
              ]))
            .get();
    return RescueExecutionResult._(status, run, List.unmodifiable(entries));
  });

  Future<RescueExecutionResult> _executeRescueTransaction(
    RescueExecutionRequest request,
    LegacyRescueAssessment assessment,
  ) async {
    final source = assessment.source;
    final corrupt = assessment.hasCorruptSource;
    final kind = assessment.hasFlutterReceipt!
        ? RescueRunKind.subsequent
        : RescueRunKind.initial;
    if (source.swiftDataArticles.status == RescueReadStatus.corrupt &&
        source.userDefaultsArticles.status == RescueReadStatus.corrupt) {
      throw const _RescueRejected(RescueExecutionStatus.sourceCorrupt);
    }
    // A missing article source contradicting the SwiftUI completion flag
    // leaves initial completion unproven, even if a template can be read.
    if (kind == RescueRunKind.initial &&
        assessment.legacyFlagConflictsWithSources) {
      throw const _RescueRejected(RescueExecutionStatus.reviewRequired);
    }
    final variants = <RescueVariant<Object>>[
      for (final group in assessment.articlesByOriginalId) ...group.variants,
      for (final template in assessment.templates) [template],
    ];
    if (corrupt && variants.isEmpty) {
      throw const _RescueRejected(RescueExecutionStatus.sourceCorrupt);
    }
    if (corrupt && !request._confirmedCorruption) {
      throw const _RescueRejected(RescueExecutionStatus.confirmationRequired);
    }
    final adopted = <RescueVariant<Object>>[];
    final decisions = <RescueDecision>[];
    final usedKeys = <RescueSelectionKey>{};
    for (final variant in variants) {
      final selected = [
        for (final row in variant)
          if (request._selections.containsKey(
            rescueSelectionKey(row.candidate.identity),
          ))
            rescueSelectionKey(row.candidate.identity),
      ];
      final recorded = variant.every(
        (row) =>
            !row.conflictingHistory &&
            (row.history == RescueHistoryMatch.rescued ||
                row.history == RescueHistoryMatch.targetMissing),
      );
      if (selected.isEmpty && recorded) continue;
      if (selected.length != 1) {
        throw const _RescueRejected(RescueExecutionStatus.invalidSelection);
      }
      final selection = request._selections[selected.single]!;
      usedKeys.add(selected.single);
      if (selection == RescueSelection.exclude) {
        for (final row in variant) {
          decisions.add(
            RescueDecision(
              candidate: row.candidate.identity,
              disposition: RescueDisposition.excluded,
            ),
          );
        }
      } else {
        if (variant.any((row) => row.blocksRescue)) {
          throw _RescueRejected(
            recorded
                ? RescueExecutionStatus.alreadyRescued
                : RescueExecutionStatus.reviewRequired,
          );
        }
        if (variant.any((row) => row.requiresExplicitSelection) &&
            selection != RescueSelection.adoptExplicitly) {
          throw const _RescueRejected(
            RescueExecutionStatus.confirmationRequired,
          );
        }
        final registration = _registrationStamp(
          variant.first.candidate.registration,
        );
        if (variant.any(
          (row) =>
              _registrationStamp(row.candidate.registration) != registration,
        )) {
          throw const _RescueRejected(RescueExecutionStatus.reviewRequired);
        }
        adopted.add(variant);
      }
    }
    if (usedKeys.length != request._selections.length) {
      throw const _RescueRejected(RescueExecutionStatus.invalidSelection);
    }

    final byOriginal =
        <(RescueDataKind, String), List<RescueVariant<Object>>>{};
    for (final variant in adopted) {
      final identity = variant.first.candidate.identity;
      (byOriginal[(identity.kind, identity.originalId)] ??= []).add(variant);
    }
    final dual = {
      for (final entry in byOriginal.entries)
        if (entry.value.length > 1) entry.key.$2,
    };
    if (!dual.containsAll(request._confirmedBothVersions)) {
      throw const _RescueRejected(RescueExecutionStatus.invalidSelection);
    }
    if (!request._confirmedBothVersions.containsAll(dual)) {
      throw const _RescueRejected(RescueExecutionStatus.confirmationRequired);
    }

    if (adopted.isEmpty &&
        decisions.isNotEmpty &&
        !request._confirmedAllExcluded) {
      throw const _RescueRejected(RescueExecutionStatus.confirmationRequired);
    }
    if (kind == RescueRunKind.subsequent &&
        adopted.isEmpty &&
        decisions.isEmpty) {
      throw const _RescueRejected(RescueExecutionStatus.invalidSelection);
    }

    final reserved = {
      for (final candidate in legacyRescueIdentities(source))
        (candidate.kind, candidate.originalId),
    };
    final inserts = <(String, LegacyRescueCandidate<Object>)>[];
    for (final entry in byOriginal.entries) {
      final (dataKind, originalId) = entry.key;
      final versions = entry.value
        ..sort(
          (a, b) => a.first.candidate.identity.source.index.compareTo(
            b.first.candidate.identity.source.index,
          ),
        );
      // Reuse wins over assigning the original UUID to a new row. If two
      // strict variants convert to the same row, only one can reuse it.
      final reuse = versions
          .where((variant) => variant.first.canReuseOriginal)
          .firstOrNull;
      final first = versions.first.first;
      final useOriginal =
          reuse == null &&
          first.original.content == RescueContentMatch.missing &&
          !first.originalIdReservedByHistory;
      for (final variant in versions) {
        final disposition = identical(variant, reuse)
            ? RescueDisposition.reused
            : useOriginal && identical(variant, versions.first)
            ? RescueDisposition.originalId
            : RescueDisposition.newId;
        final id = disposition == RescueDisposition.newId
            ? await _allocateRescueId(dataKind, reserved)
            : originalId;
        if (disposition != RescueDisposition.reused) {
          inserts.add((id, variant.first.candidate));
        }
        for (final row in variant) {
          decisions.add(
            RescueDecision(
              candidate: row.candidate.identity,
              disposition: disposition,
              targetId: id,
            ),
          );
        }
      }
    }

    await _commitRescueRun(
      runId: request.runId,
      kind: kind,
      recordedAt: DateTime.now().toUtc(),
      decisions: decisions,
      hadCorruption: corrupt,
      confirmedAllExcluded: request._confirmedAllExcluded,
      persistAndVerifyTargets: () => _insertRescueTargets(inserts),
    );
    return (await _findRescueResult(
      request.runId,
      RescueExecutionStatus.committed,
    ))!;
  }

  Future<String> _allocateRescueId(
    RescueDataKind kind,
    Set<(RescueDataKind, String)> reserved,
  ) async {
    for (var attempt = 0; attempt < 32; attempt++) {
      final id = newUuid();
      if (reserved.contains((kind, id)) ||
          (kind == RescueDataKind.template &&
              ArticleTemplate.builtInTemplates.any(
                (template) => template.id == id,
              ))) {
        continue;
      }
      final used = await _read(() async {
        if (await _rescueTargetExists(kind, id)) return true;
        return (await (select(rescueEntries)
                  ..where(
                    (row) =>
                        row.dataKind.equalsValue(kind) &
                        row.targetId.equals(id),
                  )
                  ..limit(1))
                .getSingleOrNull()) !=
            null;
      });
      if (!used) {
        reserved.add((kind, id));
        return id;
      }
    }
    throw const LegacyIosImportFailure('rescue_uuid_unavailable');
  }

  Future<int> _nextRescueTemplatePosition() => _read(() async {
    final maximum = customTemplates.position.max();
    final row = await (selectOnly(
      customTemplates,
    )..addColumns([maximum])).getSingle();
    return _rescuePositionAfter(row.read(maximum) ?? -1);
  });

  Future<void> _insertRescueTargets(
    List<(String, LegacyRescueCandidate<Object>)> inserts,
  ) async {
    final templates = <(String, LegacyRescueCandidate<Object>)>[];
    for (final (id, candidate) in inserts) {
      final draft = candidate.registration;
      if (draft is! ArticleDraft) {
        templates.add((id, candidate));
        continue;
      }
      final row = _draftRow(
        ArticleDraft(
          id: id,
          title: draft.title,
          articleType: draft.articleType,
          questions: draft.questions,
          answers: draft.answers,
          tags: draft.tags,
          updatedAt: draft.updatedAt,
          status: draft.status,
          deletedAt: draft.deletedAt,
        ),
      );
      await into(drafts).insert(row);
      final stored = await _read(
        () =>
            (select(drafts)..where((table) => table.id.equals(id))).getSingle(),
      );
      if (_registrationStamp(_draft(stored), includeId: false) !=
          _registrationStamp(draft, includeId: false)) {
        throw const LegacyIosImportFailure('rescue_write_mismatch');
      }
    }
    if (templates.isEmpty) return;
    templates.sort((a, b) => a.$2.position!.compareTo(b.$2.position!));
    var position = await _nextRescueTemplatePosition();
    for (final (index, (id, candidate)) in templates.indexed) {
      final template = candidate.registration as ArticleTemplate;
      final row = _templateRow(
        ArticleTemplate(
          id: id,
          name: template.name,
          questions: template.questions,
          iconName: template.iconName,
          isBuiltIn: template.isBuiltIn,
        ),
        position,
      );
      await into(customTemplates).insert(row);
      final stored = await _read(
        () => (select(
          customTemplates,
        )..where((table) => table.id.equals(id))).getSingle(),
      );
      if (stored.position != position ||
          _registrationStamp(_template(stored), includeId: false) !=
              _registrationStamp(template, includeId: false)) {
        throw const LegacyIosImportFailure('rescue_write_mismatch');
      }
      if (index + 1 < templates.length) {
        position = _rescuePositionAfter(position);
      }
    }
  }

  Future<String> _localStamp(
    LegacyRescueSnapshot source,
    RescueLocalEvidence evidence,
  ) async {
    final history =
        evidence.history.map((row) => jsonEncode(row.toJson())).toList()
          ..sort();
    final articles = evidence.articles.keys.toList()..sort();
    final templates = evidence.templates.keys.toList()..sort();
    return _stamp([
      evidence.hasReceipt,
      evidence.hasLocalDataOrReceipt,
      history,
      [
        for (final id in articles)
          [id, _registrationStamp(evidence.articles[id])],
      ],
      [
        for (final id in templates)
          [
            id,
            evidence.templates[id]?.position,
            _registrationStamp(evidence.templates[id]?.template),
          ],
      ],
      if (source.userDefaultsTemplates.candidates.isNotEmpty)
        await _nextRescueTemplatePosition(),
    ]);
  }
}

class _RescueTransactionFailure implements Exception {
  const _RescueTransactionFailure();
}

class _RescueRejected implements Exception {
  const _RescueRejected(this.status);

  final RescueExecutionStatus status;
}

List<RescueReadStatus> _rescueStates(LegacyRescueSnapshot source) => [
  source.swiftDataArticles.status,
  source.userDefaultsArticles.status,
  source.userDefaultsTemplates.status,
  source.legacyCompletionFlag.status,
];

String _sourceStamp(LegacyRescueSnapshot source) {
  final candidates = [
    ...source.swiftDataArticles.candidates,
    ...source.userDefaultsArticles.candidates,
    ...source.userDefaultsTemplates.candidates,
  ];
  final stamps = [
    for (final item in candidates)
      jsonEncode([
        item.identity.kind.name,
        item.identity.source.name,
        item.identity.originalId,
        item.identity.fingerprint.version,
        item.identity.fingerprint.digest,
        item.position,
        _registrationStamp(item.registration),
      ]),
  ]..sort();
  return _stamp([
    _rescueStates(source).map((status) => status.name).toList(),
    source.legacyCompletionFlag.completed,
    stamps,
  ]);
}

int _rescuePositionAfter(int position) {
  final next = position + 1;
  if (next <= position) {
    throw const LegacyIosImportFailure('rescue_template_position_unavailable');
  }
  return next;
}

String _stamp(List<Object?> fields) =>
    sha256.convert(utf8.encode(jsonEncode(fields))).toString();

String? _registrationStamp(Object? data, {bool includeId = true}) {
  switch (data) {
    case ArticleDraft():
      final keys = data.answers.keys.toList()..sort();
      return jsonEncode([
        if (includeId) data.id,
        data.title,
        data.articleType,
        data.questions,
        {for (final key in keys) key: data.answers[key]},
        data.tags,
        data.updatedAt.microsecondsSinceEpoch,
        data.status.name,
        data.deletedAt?.microsecondsSinceEpoch,
      ]);
    case ArticleTemplate():
      return jsonEncode([
        if (includeId) data.id,
        data.name,
        data.questions,
        data.iconName,
        data.isBuiltIn,
      ]);
    case null:
      return null;
    default:
      throw const FormatException('Invalid rescue registration.');
  }
}
