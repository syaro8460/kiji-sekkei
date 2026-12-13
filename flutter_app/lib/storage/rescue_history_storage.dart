part of 'article_database.dart';

extension RescueHistoryStorage on ArticleDatabase {
  /// Reads all relevant evidence from one SQLite snapshot. Invalid rows are
  /// represented separately from absent rows so a caller cannot reuse an ID.
  Future<RescueLocalEvidence> readRescueEvidence(
    Iterable<RescueCandidate> candidates,
  ) => _read(() => transaction(() => _readRescueEvidence(candidates)));

  Future<RescueLocalEvidence> _readRescueEvidence(
    Iterable<RescueCandidate> candidates,
  ) => _read(() async {
    final originals = {
      for (final candidate in candidates)
        (candidate.kind, candidate.originalId),
    };
    final history = <RescueEntryRow>{};
    final ids = originals.map((key) => key.$2).toSet().toList()..sort();
    for (final chunk in _rescueQueryChunks(ids)) {
      history.addAll(
        await (select(rescueEntries)..where(
              (row) => row.originalId.isIn(chunk) | row.targetId.isIn(chunk),
            ))
            .get(),
      );
    }
    final relevant = history
        .where(
          (row) =>
              originals.contains((row.dataKind, row.originalId)) ||
              originals.contains((row.dataKind, row.targetId)),
        )
        .toList();
    relevant.sort((a, b) {
      final run = a.runId.compareTo(b.runId);
      if (run != 0) return run;
      final source = a.source.index.compareTo(b.source.index);
      return source != 0 ? source : a.originalId.compareTo(b.originalId);
    });

    final targets = {
      ...originals,
      for (final row in relevant)
        if (row.targetId case final target?) (row.dataKind, target),
    };
    final articles = <String, ArticleDraft?>{};
    final templates = <String, ({ArticleTemplate template, int position})?>{};
    for (final kind in RescueDataKind.values) {
      final keys = targets
          .where((key) => key.$1 == kind)
          .map((key) => key.$2)
          .toList();
      for (final chunk in _rescueQueryChunks(keys)) {
        switch (kind) {
          case RescueDataKind.article:
            final rows = await (select(
              drafts,
            )..where((row) => row.id.lower().isIn(chunk))).get();
            for (final row in rows) {
              final id = row.id.toLowerCase();
              articles[id] = articles.containsKey(id) || id != row.id
                  ? null
                  : _decodeRescueRow(() => _draft(row));
            }
          case RescueDataKind.template:
            final rows = await (select(
              customTemplates,
            )..where((row) => row.id.lower().isIn(chunk))).get();
            for (final row in rows) {
              final id = row.id.toLowerCase();
              templates[id] = templates.containsKey(id) || id != row.id
                  ? null
                  : _decodeRescueRow(
                      () => (template: _template(row), position: row.position),
                    );
            }
        }
      }
    }

    final receipt = await hasCompletedLegacyIosMigration();
    final populated =
        receipt ||
        await (select(drafts)..limit(1)).getSingleOrNull() != null ||
        await (select(customTemplates)..limit(1)).getSingleOrNull() != null;
    return (
      history: List<RescueEntryRow>.unmodifiable(relevant),
      articles: Map<String, ArticleDraft?>.unmodifiable(articles),
      templates:
          Map<String, ({ArticleTemplate template, int position})?>.unmodifiable(
            templates,
          ),
      hasReceipt: receipt,
      hasLocalDataOrReceipt: populated,
    );
  });

  Future<List<RescueRunRow>> listRescueRuns() => _read(
    () =>
        (select(rescueRuns)..orderBy([
              (row) => OrderingTerm.asc(row.recordedAtMicros),
              (row) => OrderingTerm.asc(row.id),
            ]))
            .get(),
  );

  Future<List<RescueEntryRow>> listRescueEntries(String runId) => _read(
    () =>
        (select(rescueEntries)..where((row) => row.runId.equals(runId))).get(),
  );

  Future<({RescueStartupState state, RescueRunRow? initial, bool rescuedAgain})>
  readRescueProgress({bool held = false}) => _read(
    () => transaction(() async {
      final runs = await listRescueRuns();
      final initial = runs
          .where((run) => run.kind == RescueRunKind.initial)
          .singleOrNull;
      final receipt = await hasCompletedLegacyIosMigration();
      return (
        state: receipt
            ? (initial == null
                  ? RescueStartupState.historyUnknown
                  : RescueStartupState.completed)
            : (held ? RescueStartupState.held : RescueStartupState.pending),
        initial: initial,
        rescuedAgain: runs.any((run) => run.kind == RescueRunKind.subsequent),
      );
    }),
  );

  Future<({RescueCandidateState state, String? targetId})>
  lookupRescueCandidate(RescueCandidate candidate) => _read(
    () => transaction(() async {
      final history = await _rescueOrigin(candidate);
      final adopted = history
          .where(
            (row) =>
                row.fingerprintVersion == candidate.fingerprint.version &&
                row.digest == candidate.fingerprint.digest &&
                row.targetId != null,
          )
          .firstOrNull;
      if (adopted != null) {
        final target = adopted.targetId!;
        final present = await _rescueTargetExists(candidate.kind, target);
        return (
          state: present
              ? RescueCandidateState.rescued
              : RescueCandidateState.targetMissing,
          targetId: target,
        );
      }
      if (history.any(
        (row) =>
            row.source == candidate.source &&
            row.fingerprintVersion == candidate.fingerprint.version &&
            row.digest == candidate.fingerprint.digest,
      )) {
        return (state: RescueCandidateState.excluded, targetId: null);
      }
      // A populated DB without a receipt can be a JSON restore on another
      // device. Lack of metadata does not establish that a candidate is new.
      final hasLocalData =
          await (select(drafts)..limit(1)).getSingleOrNull() != null ||
          await (select(customTemplates)..limit(1)).getSingleOrNull() != null;
      return (
        state: await hasCompletedLegacyIosMigration() || hasLocalData
            ? RescueCandidateState.unknown
            : RescueCandidateState.unrecorded,
        targetId: null,
      );
    }),
  );

  Future<List<RescueEntryRow>> _rescueOrigin(RescueCandidate candidate) =>
      (select(rescueEntries)..where(
            (row) =>
                row.dataKind.equalsValue(candidate.kind) &
                row.originalId.equals(candidate.originalId),
          ))
          .get();

  Future<bool> _rescueTargetExists(RescueDataKind kind, String id) async {
    final query = switch (kind) {
      RescueDataKind.article =>
        selectOnly(drafts)
          ..addColumns([drafts.id])
          ..where(drafts.id.lower().equals(id)),
      RescueDataKind.template =>
        selectOnly(customTemplates)
          ..addColumns([customTemplates.id])
          ..where(customTemplates.id.lower().equals(id)),
    };
    final column = kind == RescueDataKind.article
        ? drafts.id
        : customTemplates.id;
    final rows = await query.get();
    if (rows.any((row) => row.read(column) != id)) {
      throw const LegacyIosImportFailure('rescue_target_conflict');
    }
    return rows.isNotEmpty;
  }

  /// Storage-only entry point. The coordinator must strictly validate source
  /// and target content inside [persistAndVerifyTargets], using this transaction.
  /// Only a caller already inside a migration attempt can invoke this method.
  Future<RescueCompletion> commitRescueRun({
    required String runId,
    required RescueRunKind kind,
    required DateTime recordedAt,
    required List<RescueDecision> decisions,
    required Future<void> Function() persistAndVerifyTargets,
    bool hadCorruption = false,
    bool confirmedAllExcluded = false,
  }) async {
    if (!_writeGate._canMigrate) {
      throw StateError('Rescue migration access is required.');
    }
    final id = requireUuid(runId, 'runId');
    final entries = List<RescueDecision>.of(decisions);
    try {
      return await transaction(
        () => _commitRescueRun(
          runId: id,
          kind: kind,
          recordedAt: recordedAt,
          decisions: entries,
          persistAndVerifyTargets: persistAndVerifyTargets,
          hadCorruption: hadCorruption,
          confirmedAllExcluded: confirmedAllExcluded,
        ),
      );
    } on LegacyIosImportFailure {
      rethrow;
    } catch (_) {
      throw const LegacyIosImportFailure('rescue_write_failed');
    }
  }

  Future<RescueCompletion> _commitRescueRun({
    required String runId,
    required RescueRunKind kind,
    required DateTime recordedAt,
    required List<RescueDecision> decisions,
    required Future<void> Function() persistAndVerifyTargets,
    required bool hadCorruption,
    required bool confirmedAllExcluded,
  }) async {
    if (!_writeGate._canMigrate) {
      throw StateError('Rescue migration access is required.');
    }
    final id = requireUuid(runId, 'runId');
    final entries = List<RescueDecision>.of(decisions);
    final adopted = entries.where((entry) => entry.targetId != null).toList();
    final exclusions = adopted.length != entries.length;
    if ((entries.isEmpty && hadCorruption) ||
        (adopted.isEmpty && exclusions && !confirmedAllExcluded)) {
      throw const LegacyIosImportFailure('rescue_empty_unconfirmed');
    }
    final completion = switch ((hadCorruption, exclusions, adopted.isEmpty)) {
      (true, true, _) => RescueCompletion.partialWithExclusions,
      (true, false, _) => RescueCompletion.partial,
      (false, true, true) => RescueCompletion.allExcluded,
      (false, true, false) => RescueCompletion.withExclusions,
      (false, false, true) => RescueCompletion.empty,
      _ => RescueCompletion.complete,
    };

    final hasReceipt = await hasCompletedLegacyIosMigration();
    if (hasReceipt != (kind == RescueRunKind.subsequent)) {
      throw const LegacyIosImportFailure('rescue_receipt_changed');
    }

    await _claimRescueAttempt(id, recordedAt);

    final candidateTargets =
        <(RescueDataKind, String, int, String), (String, RescueDisposition)>{};
    final targetOrigins =
        <(RescueDataKind, String), (RescueDataKind, String, int, String)>{};
    for (final entry in adopted) {
      final candidate = entry.candidate;
      final target = entry.targetId!;
      final fingerprint = candidate.fingerprint;
      final origin = (
        candidate.kind,
        candidate.originalId,
        fingerprint.version,
        fingerprint.digest,
      );
      final assignment = (target, entry.disposition);
      if (candidateTargets.putIfAbsent(origin, () => assignment) !=
              assignment ||
          targetOrigins.putIfAbsent((candidate.kind, target), () => origin) !=
              origin) {
        throw const LegacyIosImportFailure('rescue_target_conflict');
      }
      final history = await _rescueOrigin(candidate);
      for (final previous in history.where((row) => row.targetId != null)) {
        if (previous.fingerprintVersion != fingerprint.version) {
          throw const LegacyIosImportFailure(
            'rescue_fingerprint_version_conflict',
          );
        }
        if (previous.digest != fingerprint.digest) continue;
        if (previous.source == candidate.source ||
            previous.targetId != target ||
            entry.disposition != RescueDisposition.reused) {
          throw const LegacyIosImportFailure('rescue_already_recorded');
        }
      }

      final exists = await _rescueTargetExists(candidate.kind, target);
      if (exists != (entry.disposition == RescueDisposition.reused)) {
        throw const LegacyIosImportFailure('rescue_target_conflict');
      }
      if (!exists &&
          await (select(rescueEntries)..where(
                (row) =>
                    row.dataKind.equalsValue(candidate.kind) &
                    row.targetId.equals(target),
              ))
              .get()
              .then((rows) => rows.isNotEmpty)) {
        // Never repurpose a missing target, including after JSON replacement.
        throw const LegacyIosImportFailure('rescue_target_conflict');
      }
    }

    // Reserve exactly these history entries before the internal writer runs.
    // SQLite unique constraints also protect concurrent database connections.
    final expectedRun = RescueRunRow(
      id: id,
      kind: kind,
      completion: completion,
      hadCorruption: hadCorruption,
      recordedAtMicros: recordedAt.microsecondsSinceEpoch,
    );
    await into(rescueRuns).insert(expectedRun);
    final expectedEntries = [
      for (final entry in entries)
        RescueEntryRow(
          runId: id,
          dataKind: entry.candidate.kind,
          source: entry.candidate.source,
          originalId: entry.candidate.originalId,
          fingerprintVersion: entry.candidate.fingerprint.version,
          digest: entry.candidate.fingerprint.digest,
          disposition: entry.disposition,
          targetId: entry.targetId,
        ),
    ];
    await batch((batch) => batch.insertAll(rescueEntries, expectedEntries));
    if (adopted.isNotEmpty) await persistAndVerifyTargets();
    for (final (dataKind, target) in targetOrigins.keys) {
      if (!await _rescueTargetExists(dataKind, target)) {
        throw const LegacyIosImportFailure('rescue_target_missing');
      }
    }
    if (kind == RescueRunKind.initial) {
      await into(
        migrationReceipts,
      ).insert(const MigrationReceipt(id: ArticleDatabase._legacyIosReceipt));
    }
    final savedRun = await _read(
      () => (select(
        rescueRuns,
      )..where((row) => row.id.equals(id))).getSingleOrNull(),
    );
    final savedEntries = await listRescueEntries(id);
    if (savedRun != expectedRun ||
        savedEntries.length != expectedEntries.length ||
        !expectedEntries.toSet().containsAll(savedEntries) ||
        !await hasCompletedLegacyIosMigration()) {
      throw const LegacyIosImportFailure('rescue_ledger_mismatch');
    }
    return completion;
  }
}

typedef RescueLocalEvidence = ({
  List<RescueEntryRow> history,
  Map<String, ArticleDraft?> articles,
  Map<String, ({ArticleTemplate template, int position})?> templates,
  bool hasReceipt,
  bool hasLocalDataOrReceipt,
});

// Keep even the two-column history query below old SQLite's bind limit.
Iterable<List<String>> _rescueQueryChunks(List<String> ids) sync* {
  const size = 400;
  for (var start = 0; start < ids.length; start += size) {
    yield ids.skip(start).take(size).toList();
  }
}

T? _decodeRescueRow<T>(T Function() decode) {
  try {
    return decode();
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  } on TypeError {
    return null;
  }
}
