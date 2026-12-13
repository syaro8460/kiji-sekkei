part of 'article_database.dart';

enum RescueAttemptState { pending, committed, invalidated }

enum RescueAttemptStatus {
  registered,
  registrationRejected,
  pending,
  committed,
  invalidated,
  acknowledged,
  outstanding,
  missing,
  inconsistent,
  readFailed,
  busy,
  unavailable,
  uncertain,
}

typedef RescueAttemptResult = ({
  RescueAttemptStatus status,
  RescueAttemptRow? attempt,
});

bool _isRescueSqliteLock(Object error) =>
    error is SqliteException &&
    (error.resultCode == 5 || error.resultCode == 6);

typedef RescueResumeEvidence = ({
  String? markerId,
  bool markerReadFailed,
  bool? hasReceipt,
  bool initialResultNeedsAcknowledgement,
  RescueAttemptResult outstanding,
  RescueAttemptResult? marker,
});

enum LegacyIosMigrationDbState {
  ready,
  autoCommitted,
  rescueCommitted,
  rescuePending,
  inconsistent,
}

RescueAttemptResult _attemptResult(
  RescueAttemptStatus status, [
  RescueAttemptRow? attempt,
]) => (status: status, attempt: attempt);

extension RescueAttemptStorage on ArticleDatabase {
  Future<void> _installRescueAttemptTriggers() async {
    for (final ddl in _rescueAttemptTriggers) {
      await customStatement(ddl);
    }
  }

  Future<RescueAttemptResult> readRescueAttempt(String runId) {
    final id = requireUuid(runId, 'runId');
    return _readAttemptSnapshot(() => _inspectRescueAttempt(id));
  }

  Future<RescueAttemptResult> readOutstandingRescueAttempt() =>
      _readAttemptSnapshot(() async {
        final attempt = await _outstandingRescueAttempt();
        if (attempt == null) return _attemptResult(RescueAttemptStatus.missing);
        return _inspectRescueAttempt(attempt.id);
      });

  /// Both database observations use the same snapshot. The preference is
  /// an independent observation and is never a reservation.
  Future<RescueResumeEvidence> readRescueResumeEvidence({
    String? markerId,
    bool markerReadFailed = false,
  }) async {
    try {
      return await _read(
        () => transaction(() async {
          final attempt = await _outstandingRescueAttempt();
          final outstanding = attempt == null
              ? _attemptResult(RescueAttemptStatus.missing)
              : await _inspectRescueAttempt(attempt.id);
          RescueAttemptResult? marker;
          if (markerId != null) {
            String? id;
            try {
              id = requireUuid(markerId, 'runId');
            } on FormatException {
              marker = _attemptResult(RescueAttemptStatus.inconsistent);
            }
            if (id != null) {
              marker = id == attempt?.id
                  ? outstanding
                  : await _inspectRescueAttempt(id);
            }
          }
          final initialCandidates = {
            if (outstanding.status == RescueAttemptStatus.committed ||
                outstanding.status == RescueAttemptStatus.inconsistent)
              attempt!.id,
            if (marker?.status == RescueAttemptStatus.committed &&
                marker?.attempt?.acknowledgedAtMicros == null)
              requireUuid(markerId, 'runId'),
            if (marker?.status == RescueAttemptStatus.inconsistent &&
                marker?.attempt != null)
              marker!.attempt!.id,
          };
          final initialNeedsAcknowledgement =
              initialCandidates.isNotEmpty &&
              await (select(rescueRuns)..where(
                        (run) =>
                            run.kind.equalsValue(RescueRunKind.initial) &
                            run.id.isIn(initialCandidates),
                      ))
                      .getSingleOrNull() !=
                  null;
          return (
            markerId: markerId,
            markerReadFailed: markerReadFailed,
            hasReceipt: await hasCompletedLegacyIosMigration(),
            initialResultNeedsAcknowledgement: initialNeedsAcknowledgement,
            outstanding: outstanding,
            marker: marker,
          );
        }),
      );
    } catch (_) {
      return (
        markerId: markerId,
        markerReadFailed: markerReadFailed,
        hasReceipt: null,
        initialResultNeedsAcknowledgement: false,
        outstanding: _attemptResult(RescueAttemptStatus.readFailed),
        marker: markerId == null
            ? null
            : _attemptResult(RescueAttemptStatus.readFailed),
      );
    }
  }

  Future<LegacyIosMigrationDbState> readLegacyIosMigrationDbState() =>
      _read(() => transaction(_legacyIosMigrationDbState));

  Future<LegacyIosMigrationDbState> _legacyIosMigrationDbState() async {
    final receipt = await hasCompletedLegacyIosMigration();
    final initial =
        await (select(rescueRuns)
              ..where((row) => row.kind.equalsValue(RescueRunKind.initial)))
            .getSingleOrNull();
    if (initial != null) {
      final state = await _inspectRescueAttempt(initial.id);
      return receipt && state.status == RescueAttemptStatus.committed
          ? LegacyIosMigrationDbState.rescueCommitted
          : LegacyIosMigrationDbState.inconsistent;
    }
    if (receipt) return LegacyIosMigrationDbState.autoCommitted;
    if (await (select(rescueRuns)..limit(1)).getSingleOrNull() != null) {
      return LegacyIosMigrationDbState.inconsistent;
    }
    final outstanding = await _outstandingRescueAttempt();
    if (outstanding == null) return LegacyIosMigrationDbState.ready;
    final result = await _inspectRescueAttempt(outstanding.id);
    return result.status == RescueAttemptStatus.pending
        ? LegacyIosMigrationDbState.rescuePending
        : LegacyIosMigrationDbState.inconsistent;
  }

  Future<RescueAttemptResult> _readAttemptSnapshot(
    Future<RescueAttemptResult> Function() read,
  ) async {
    try {
      return await _read(() => transaction(read));
    } catch (_) {
      return _attemptResult(RescueAttemptStatus.readFailed);
    }
  }

  Future<RescueAttemptRow?> _outstandingRescueAttempt() =>
      (select(rescueAttempts)..where(
            (row) =>
                row.state.equalsValue(RescueAttemptState.pending) |
                (row.state.equalsValue(RescueAttemptState.committed) &
                    row.acknowledgedAtMicros.isNull()),
          ))
          .getSingleOrNull();

  Future<RescueAttemptResult> _inspectRescueAttempt(String id) async {
    final attempt = await (select(
      rescueAttempts,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
    final hasRun = await _hasRescueRun(id);
    if (attempt == null) {
      // v3 history is already committed and is never backfilled.
      return _attemptResult(
        hasRun ? RescueAttemptStatus.committed : RescueAttemptStatus.missing,
      );
    }
    final state = attempt.state;
    if (hasRun != (state == RescueAttemptState.committed) ||
        (state == RescueAttemptState.committed
            ? attempt.committedRunId != id
            : attempt.committedRunId != null ||
                  attempt.acknowledgedAtMicros != null)) {
      return _attemptResult(RescueAttemptStatus.inconsistent, attempt);
    }
    return _attemptResult(switch (state) {
      RescueAttemptState.pending => RescueAttemptStatus.pending,
      RescueAttemptState.committed => RescueAttemptStatus.committed,
      RescueAttemptState.invalidated => RescueAttemptStatus.invalidated,
    }, attempt);
  }

  Future<bool> _hasRescueRun(String id) async =>
      await (select(
        rescueRuns,
      )..where((row) => row.id.equals(id))).getSingleOrNull() !=
      null;

  Future<RescueAttemptResult> registerRescueAttempt(
    LegacyMigrationAccess access,
    String runId, {
    DateTime? now,
  }) {
    final id = requireUuid(runId, 'runId');
    final micros = (now ?? DateTime.now()).microsecondsSinceEpoch;
    return _mutateRescueAttempt(access, id, () async {
      final changed = await customUpdate(
        '''
        INSERT INTO rescue_attempts
          (id, state, registered_at_micros, state_changed_at_micros)
        SELECT ?, 'pending', ?, ?
        WHERE NOT EXISTS (SELECT 1 FROM rescue_attempts WHERE id = ?)
          AND NOT EXISTS (SELECT 1 FROM rescue_runs WHERE id = ?)
          AND NOT EXISTS (
            SELECT 1 FROM rescue_attempts
            WHERE state = 'pending' OR
                  (state = 'committed' AND acknowledged_at_micros IS NULL)
          )
        ''',
        variables: [
          Variable(id),
          Variable(micros),
          Variable(micros),
          Variable(id),
          Variable(id),
        ],
        updates: {rescueAttempts},
      );
      final inspected = await _inspectRescueAttempt(id);
      if (changed == 1) {
        if (inspected.status != RescueAttemptStatus.pending) {
          throw const LegacyIosImportFailure('rescue_attempt_registration');
        }
        return _attemptResult(
          RescueAttemptStatus.registered,
          inspected.attempt,
        );
      }
      if (inspected.status != RescueAttemptStatus.missing) return inspected;
      final outstanding = await _outstandingRescueAttempt();
      if (outstanding == null) {
        return _attemptResult(RescueAttemptStatus.registrationRejected);
      }
      final current = await _inspectRescueAttempt(outstanding.id);
      return current.status == RescueAttemptStatus.inconsistent
          ? current
          : _attemptResult(RescueAttemptStatus.outstanding, outstanding);
    }, registering: true);
  }

  Future<RescueAttemptResult> invalidateRescueAttempt(
    LegacyMigrationAccess access,
    String runId, {
    DateTime? now,
  }) {
    final id = requireUuid(runId, 'runId');
    final micros = (now ?? DateTime.now()).microsecondsSinceEpoch;
    return _mutateRescueAttempt(access, id, () async {
      await customUpdate(
        '''
        UPDATE rescue_attempts SET state = 'invalidated', state_changed_at_micros = ?
        WHERE id = ? AND state = 'pending'
          AND NOT EXISTS (SELECT 1 FROM rescue_runs WHERE id = ?)
        ''',
        variables: [Variable(micros), Variable(id), Variable(id)],
        updates: {rescueAttempts},
      );
      // A zero-row update is classified from the same transaction's evidence.
      return _inspectRescueAttempt(id);
    });
  }

  /// Only for an ID recovered from the v3 preference marker.
  Future<RescueAttemptResult> invalidateLegacyRescueId(
    LegacyMigrationAccess access,
    String runId, {
    DateTime? now,
  }) {
    final id = requireUuid(runId, 'runId');
    final micros = (now ?? DateTime.now()).microsecondsSinceEpoch;
    return _mutateRescueAttempt(access, id, () async {
      await customUpdate(
        '''
        INSERT INTO rescue_attempts
          (id, state, registered_at_micros, state_changed_at_micros)
        SELECT ?, 'invalidated', ?, ?
        WHERE NOT EXISTS (SELECT 1 FROM rescue_attempts WHERE id = ?)
          AND NOT EXISTS (SELECT 1 FROM rescue_runs WHERE id = ?)
        ''',
        variables: [
          Variable(id),
          Variable(micros),
          Variable(micros),
          Variable(id),
          Variable(id),
        ],
        updates: {rescueAttempts},
      );
      return _inspectRescueAttempt(id);
    });
  }

  Future<RescueAttemptResult> acknowledgeRescueAttempt(
    LegacyMigrationAccess access,
    String runId, {
    DateTime? now,
  }) {
    final id = requireUuid(runId, 'runId');
    final micros = (now ?? DateTime.now()).microsecondsSinceEpoch;
    return _mutateRescueAttempt(access, id, () async {
      await customUpdate(
        '''
        UPDATE rescue_attempts SET acknowledged_at_micros = ?
        WHERE id = ? AND state = 'committed' AND committed_run_id = id
          AND acknowledged_at_micros IS NULL
          AND EXISTS (SELECT 1 FROM rescue_runs WHERE id = ?)
        ''',
        variables: [Variable(micros), Variable(id), Variable(id)],
        updates: {rescueAttempts},
      );
      final result = await _inspectRescueAttempt(id);
      return result.status == RescueAttemptStatus.committed &&
              result.attempt?.acknowledgedAtMicros != null
          ? _attemptResult(RescueAttemptStatus.acknowledged, result.attempt)
          : result;
    });
  }

  Future<RescueAttemptResult> _mutateRescueAttempt(
    LegacyMigrationAccess access,
    String id,
    Future<RescueAttemptResult> Function() write, {
    bool registering = false,
  }) async {
    if (!identical(_writeGate.owner, access) ||
        Zone.current[_transactionScope] == true) {
      return _attemptResult(RescueAttemptStatus.unavailable);
    }
    if (_writeGate.migrationAttempt != null) {
      return _attemptResult(RescueAttemptStatus.busy);
    }
    try {
      return await access._runExclusiveMigration(() => transaction(write));
    } catch (error) {
      // Reopen the snapshot after a failed write/COMMIT. A missing/pending
      // row cannot prove rollback or permission to start another request.
      final current = await readRescueAttempt(id);
      if (registering && current.status == RescueAttemptStatus.missing) {
        if (_isRescueSqliteLock(error)) {
          return _attemptResult(RescueAttemptStatus.busy);
        }
        if (error is SqliteException && error.resultCode == 19) {
          return _attemptResult(RescueAttemptStatus.registrationRejected);
        }
      }
      return switch (current.status) {
        RescueAttemptStatus.committed ||
        RescueAttemptStatus.invalidated ||
        RescueAttemptStatus.inconsistent ||
        RescueAttemptStatus.readFailed => current,
        _ => _attemptResult(RescueAttemptStatus.uncertain, current.attempt),
      };
    }
  }

  Future<void> _claimRescueAttempt(String id, DateTime now) async {
    if (Zone.current[_transactionScope] != true || !_writeGate._canMigrate) {
      throw StateError('Rescue commit requires a migration transaction.');
    }
    final changed = await customUpdate(
      '''
      UPDATE rescue_attempts
      SET state = 'committed', committed_run_id = id, state_changed_at_micros = ?
      WHERE id = ? AND state = 'pending'
        AND NOT EXISTS (SELECT 1 FROM rescue_runs WHERE id = ?)
      ''',
      variables: [
        Variable(now.microsecondsSinceEpoch),
        Variable(id),
        Variable(id),
      ],
      updates: {rescueAttempts},
    );
    if (changed != 1) {
      throw const LegacyIosImportFailure('rescue_attempt_not_pending');
    }
  }
}

const _rescueAttemptTriggers = [
  // BEFORE INSERT runs even with OR REPLACE and recursive_triggers disabled.
  // Reject both conflict keys before SQLite can delete the conflicting row.
  '''
  CREATE TRIGGER rescue_attempt_insert_guard BEFORE INSERT ON rescue_attempts
  WHEN NEW.state = 'committed'
    OR EXISTS (SELECT 1 FROM rescue_attempts WHERE id = NEW.id)
    OR EXISTS (SELECT 1 FROM rescue_runs WHERE id = NEW.id)
    OR (NEW.state = 'pending' AND EXISTS (
      SELECT 1 FROM rescue_attempts
      WHERE state = 'pending' OR
            (state = 'committed' AND acknowledged_at_micros IS NULL)
    ))
  BEGIN SELECT RAISE(ABORT, 'rescue_attempt_insert_denied'); END
  ''',
  '''
  CREATE TRIGGER rescue_attempt_transition_guard BEFORE UPDATE ON rescue_attempts
  WHEN OLD.id IS NOT NEW.id
    OR OLD.registered_at_micros IS NOT NEW.registered_at_micros
    OR NOT (
      (OLD.state = 'pending' AND NEW.state IN ('committed','invalidated')
       AND NEW.acknowledged_at_micros IS NULL
       AND NOT EXISTS (SELECT 1 FROM rescue_runs WHERE id = OLD.id))
      OR
      (OLD.state = 'committed' AND NEW.state = 'committed'
       AND OLD.committed_run_id IS NEW.committed_run_id
       AND OLD.state_changed_at_micros IS NEW.state_changed_at_micros
       AND OLD.acknowledged_at_micros IS NULL
       AND NEW.acknowledged_at_micros IS NOT NULL
       AND EXISTS (SELECT 1 FROM rescue_runs WHERE id = OLD.id))
    )
  BEGIN SELECT RAISE(ABORT, 'rescue_attempt_transition_denied'); END
  ''',
  '''
  CREATE TRIGGER rescue_attempt_delete_guard BEFORE DELETE ON rescue_attempts
  BEGIN SELECT RAISE(ABORT, 'rescue_attempt_delete_denied'); END
  ''',
  '''
  CREATE TRIGGER rescue_run_insert_guard BEFORE INSERT ON rescue_runs
  WHEN EXISTS (SELECT 1 FROM rescue_runs WHERE id = NEW.id)
    OR (NEW.kind = 'initial' AND EXISTS (SELECT 1 FROM rescue_runs WHERE kind = 'initial'))
    OR NOT EXISTS (
      SELECT 1 FROM rescue_attempts
      WHERE id = NEW.id AND state = 'committed' AND committed_run_id = NEW.id
    )
  BEGIN SELECT RAISE(ABORT, 'rescue_run_insert_denied'); END
  ''',
  '''
  CREATE TRIGGER rescue_receipt_pending_guard BEFORE INSERT ON migration_receipts
  WHEN NEW.id = 'swiftui-ios-1.0' AND EXISTS (
    SELECT 1 FROM rescue_attempts WHERE state = 'pending'
  )
  BEGIN SELECT RAISE(ABORT, 'rescue_attempt_pending'); END
  ''',
];
