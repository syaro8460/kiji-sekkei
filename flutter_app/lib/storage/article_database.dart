import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
// Use Drift's SQLite error type to distinguish lock failures.
// ignore: depend_on_referenced_packages
import 'package:sqlite3/common.dart' show SqliteException;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb, listEquals, mapEquals;

import '../models/article_draft.dart';
import '../models/article_template.dart';
import '../models/backup_data.dart';
import '../models/backup_manager.dart';
import '../models/json_compat.dart';
import '../models/trash_retention.dart';

import 'legacy_ios_rescue.dart';
import 'legacy_ios_rescue_assessment.dart';
import 'rescue_history.dart';

part 'article_database.g.dart';
part 'rescue_history_storage.dart';
part 'rescue_attempt_storage.dart';
part 'legacy_ios_rescue_execution.dart';

@DataClassName('DraftRow')
class Drafts extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get articleType => text()();
  TextColumn get questions => text()();
  TextColumn get answers => text()();
  TextColumn get tags => text()();
  IntColumn get updatedAt => integer()();
  TextColumn get status => text()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TemplateRow')
class CustomTemplates extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get questions => text()();
  TextColumn get iconName => text()();
  IntColumn get position => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

class MigrationReceipts extends Table {
  TextColumn get id => text()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('RescueRunRow')
@TableIndex.sql(
  "CREATE UNIQUE INDEX rescue_initial_run ON rescue_runs (kind) WHERE kind = 'initial'",
)
class RescueRuns extends Table {
  TextColumn get id => text()();
  TextColumn get kind => textEnum<RescueRunKind>()();
  TextColumn get completion => textEnum<RescueCompletion>()();
  BoolColumn get hadCorruption => boolean()();
  IntColumn get recordedAtMicros => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('RescueEntryRow')
@TableIndex.sql(
  "CREATE UNIQUE INDEX rescue_adopted_source ON rescue_entries "
  "(data_kind, source, original_id, fingerprint_version, digest) WHERE disposition <> 'excluded'",
)
@TableIndex.sql(
  "CREATE INDEX rescue_origin ON rescue_entries "
  "(data_kind, original_id, fingerprint_version, digest)",
)
@TableIndex.sql(
  'CREATE INDEX rescue_target ON rescue_entries (data_kind, target_id)',
)
class RescueEntries extends Table {
  TextColumn get runId => text().references(RescueRuns, #id)();
  TextColumn get dataKind => textEnum<RescueDataKind>()();
  TextColumn get source => textEnum<RescueSource>()();
  TextColumn get originalId => text()();
  IntColumn get fingerprintVersion => integer()();
  TextColumn get digest => text()();
  TextColumn get disposition => textEnum<RescueDisposition>()();
  TextColumn get targetId => text().nullable()();

  @override
  Set<Column> get primaryKey => {runId, dataKind, source, originalId};

  @override
  List<String> get customConstraints => [
    "CHECK ((disposition = 'excluded') = (target_id IS NULL))",
    "CHECK (fingerprint_version > 0 AND length(digest) = 64 AND digest NOT GLOB '*[^0-9a-f]*')",
  ];
}

@DataClassName('RescueAttemptRow')
@TableIndex.sql(
  "CREATE UNIQUE INDEX rescue_attempt_outstanding ON rescue_attempts ((1)) "
  "WHERE state = 'pending' OR "
  "(state = 'committed' AND acknowledged_at_micros IS NULL)",
)
class RescueAttempts extends Table {
  TextColumn get id => text()();
  TextColumn get state => textEnum<RescueAttemptState>()();
  TextColumn get committedRunId => text().nullable().unique()();
  IntColumn get registeredAtMicros => integer()();
  IntColumn get stateChangedAtMicros => integer()();
  IntColumn get acknowledgedAtMicros => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    "CHECK (length(id) = 36 AND substr(id,9,1) = '-' AND substr(id,14,1) = '-' "
        "AND substr(id,19,1) = '-' AND substr(id,24,1) = '-' "
        "AND length(\"replace\"(id,'-','')) = 32 "
        "AND \"replace\"(id,'-','') NOT GLOB '*[^0-9a-f]*')",
    "CHECK (state IN ('pending','committed','invalidated'))",
    "CHECK ((state = 'committed' AND committed_run_id IS NOT NULL "
        "AND committed_run_id = id) OR "
        "(state IN ('pending','invalidated') AND committed_run_id IS NULL))",
    "CHECK (acknowledged_at_micros IS NULL OR state = 'committed')",
    "FOREIGN KEY (committed_run_id) REFERENCES rescue_runs(id) "
        "DEFERRABLE INITIALLY DEFERRED",
  ];
}

class LegacyIosImportFailure extends FormatException {
  const LegacyIosImportFailure(this.code) : super(code);

  final String code;
}

class TrashDeletionConfirmation {
  TrashDeletionConfirmation._(this.draft);

  final ArticleDraft draft;
  Map<String, Object?>? _persisted;
}

/// The startup coordinator owns this capability. A stale coordinator cannot
/// unlock a database after a new startup has taken ownership.
class LegacyMigrationAccess {
  LegacyMigrationAccess._(this._gate);
  final _DatabaseWriteGate _gate;

  bool get permitsNormalWrites => identical(_gate.owner, this) && !_gate.locked;

  Future<T> runMigration<T>(Future<T> Function() operation) async {
    if (!identical(_gate.owner, this) || !_gate.locked) {
      throw StateError('Migration access is unavailable.');
    }
    return _runExclusiveMigration(operation);
  }

  Future<T> _runExclusiveMigration<T>(Future<T> Function() operation) async {
    if (_gate.migrationAttempt != null) {
      throw StateError('Migration is already in progress.');
    }
    final attempt = Object();
    _gate.migrationAttempt = attempt;
    try {
      return await runZoned(
        operation,
        zoneValues: {_gate.migrationScope: attempt},
      );
    } finally {
      if (identical(_gate.migrationAttempt, attempt)) {
        _gate.migrationAttempt = null;
      }
    }
  }

  void allowNormalWrites() {
    if (identical(_gate.owner, this) && _gate.migrationAttempt == null) {
      _gate.locked = false;
    }
  }

  void revoke() {
    if (!identical(_gate.owner, this)) return;
    _gate.locked = true;
    _gate.owner = null;
    _gate.migrationAttempt = null;
    _gate.generation++;
  }
}

class _DatabaseWriteGate extends QueryInterceptor {
  final readScope = Object();
  final migrationScope = Object();
  final schemaScope = Object();
  LegacyMigrationAccess? owner;
  Object? migrationAttempt;
  bool locked = false;
  int generation = 0;
  final _transactions = Expando<int>();
  final _written = Expando<bool>();

  bool get _canMigrate =>
      migrationAttempt != null &&
      identical(Zone.current[migrationScope], migrationAttempt);

  @override
  TransactionExecutor beginTransaction(QueryExecutor parent) {
    final transaction = parent.beginTransaction();
    _transactions[transaction] = generation;
    return transaction;
  }

  @override
  Future<void> commitTransaction(TransactionExecutor transaction) async {
    if (_written[transaction] == true) _checkStatement(transaction);
    await transaction.send();
  }

  void checkNormalWrite() {
    if (locked) throw StateError('Normal database writes are unavailable.');
  }

  void _checkStatement(QueryExecutor executor) {
    final started = _transactions[executor];
    if (started != null && started != generation) {
      throw StateError('Database access changed during the transaction.');
    }
    if (!_canMigrate && Zone.current[schemaScope] != true) checkNormalWrite();
    if (started != null) _written[executor] = true;
  }

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String sql,
    List<Object?> args,
  ) async {
    _checkStatement(executor);
    return executor.runInsert(sql, args);
  }

  @override
  Future<int> runUpdate(
    QueryExecutor executor,
    String sql,
    List<Object?> args,
  ) async {
    _checkStatement(executor);
    return executor.runUpdate(sql, args);
  }

  @override
  Future<int> runDelete(
    QueryExecutor executor,
    String sql,
    List<Object?> args,
  ) async {
    _checkStatement(executor);
    return executor.runDelete(sql, args);
  }

  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String sql,
    List<Object?> args,
  ) async {
    _checkStatement(executor);
    await executor.runCustom(sql, args);
  }

  @override
  Future<void> runBatched(
    QueryExecutor executor,
    BatchedStatements statements,
  ) async {
    _checkStatement(executor);
    await executor.runBatched(statements);
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String sql,
    List<Object?> args,
  ) async {
    // A raw 'select' can also execute mutating SQL such as DELETE RETURNING.
    if (Zone.current[readScope] != true) _checkStatement(executor);
    return executor.runSelect(sql, args);
  }
}

@DriftDatabase(
  tables: [
    Drafts,
    CustomTemplates,
    MigrationReceipts,
    RescueRuns,
    RescueEntries,
    RescueAttempts,
  ],
)
class ArticleDatabase extends _$ArticleDatabase {
  ArticleDatabase(QueryExecutor executor, {TrashClock? trashClock})
    : this._(executor, _DatabaseWriteGate(), trashClock);

  ArticleDatabase._(QueryExecutor executor, this._writeGate, TrashClock? clock)
    : trashClock = clock ?? TrashClock(),
      super(executor.interceptWith(_writeGate));

  final _DatabaseWriteGate _writeGate;
  final _transactionScope = Object();

  @override
  Future<T> transaction<T>(
    Future<T> Function() action, {
    bool requireNew = false,
  }) => super.transaction(
    () => runZoned(action, zoneValues: {_transactionScope: true}),
    requireNew: requireNew,
  );

  LegacyMigrationAccess holdNormalWritesForLegacyMigration() {
    _writeGate.locked = true;
    _writeGate.migrationAttempt = null;
    _writeGate.generation++;
    _trashConfirmations.clear();
    return _writeGate.owner = LegacyMigrationAccess._(_writeGate);
  }

  Future<T> _read<T>(Future<T> Function() read) =>
      runZoned(read, zoneValues: {_writeGate.readScope: true});

  final TrashClock trashClock;
  Future<TrashCleanupResult>? _purgingTrash;
  Future<TrashCleanupResult>? _followupPurge;
  DateTime? _latestFollowupRequest;
  final _trashConfirmations = <String, Set<TrashDeletionConfirmation>>{};

  ArticleDatabase.local()
    : this(
        driftDatabase(
          name: 'kiji_sekkei',
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.js'),
            onResult: (result) {
              if (result.chosenImplementation ==
                  WasmStorageImplementation.inMemory) {
                unawaited(result.resolvedExecutor.close());
                throw UnsupportedError(
                  'Persistent browser storage is unavailable.',
                );
              }
            },
          ),
        ),
      );

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) => runZoned(
      () => transaction(() async {
        await migrator.createAll();
        await _installRescueAttemptTriggers();
        await customStatement('PRAGMA user_version = $schemaVersion');
      }),
      zoneValues: {_writeGate.schemaScope: true},
    ),
    onUpgrade: (migrator, from, to) => runZoned(
      () => transaction(() async {
        if (from > to) {
          throw UnsupportedError('Database downgrade is unsupported.');
        }
        if (from < 2) await migrator.createTable(migrationReceipts);
        if (from < 3) {
          await migrator.createTable(rescueRuns);
          await migrator.createTable(rescueEntries);
          for (final index in [
            rescueInitialRun,
            rescueAdoptedSource,
            rescueOrigin,
            rescueTarget,
          ]) {
            await migrator.createIndex(index);
          }
        }
        if (from < 4) {
          await migrator.createTable(rescueAttempts);
          await migrator.createIndex(rescueAttemptOutstanding);
          await _installRescueAttemptTriggers();
        }
        // Keep the version and DDL atomic, including abrupt termination after
        // commit but before Drift finishes opening the connection.
        await customStatement('PRAGMA user_version = $to');
      }),
      zoneValues: {_writeGate.schemaScope: true},
    ),
    beforeOpen: (_) => runZoned(
      () => customStatement('PRAGMA foreign_keys = ON'),
      zoneValues: {_writeGate.schemaScope: true},
    ),
  );

  static const _legacyIosReceipt = 'swiftui-ios-1.0';

  Future<bool> hasCompletedLegacyIosMigration() => _read(
    () async =>
        await (select(migrationReceipts)
              ..where((row) => row.id.equals(_legacyIosReceipt)))
            .getSingleOrNull() !=
        null,
  );

  Future<bool> importLegacyIosData(
    List<ArticleDraft> sourceDrafts,
    List<ArticleTemplate> sourceTemplates,
  ) async {
    if (!_writeGate._canMigrate) _writeGate.checkNormalWrite();
    return transaction(() async {
      switch (await _legacyIosMigrationDbState()) {
        case LegacyIosMigrationDbState.autoCommitted:
        case LegacyIosMigrationDbState.rescueCommitted:
          return false;
        case LegacyIosMigrationDbState.rescuePending:
          throw const LegacyIosImportFailure('legacy_rescue_pending');
        case LegacyIosMigrationDbState.inconsistent:
          throw const LegacyIosImportFailure('legacy_rescue_state_unknown');
        case LegacyIosMigrationDbState.ready:
          break;
      }

      final expectedDrafts = {
        for (final draft in sourceDrafts) requireUuid(draft.id, 'id'): draft,
      };
      final expectedTemplates = {
        for (final template in sourceTemplates)
          requireUuid(template.id, 'id'): template,
      };
      if (expectedDrafts.length != sourceDrafts.length ||
          expectedTemplates.length != sourceTemplates.length) {
        throw const LegacyIosImportFailure('legacy_duplicate_ids');
      }

      // Validate all rows before the first insert.
      final draftRows = expectedDrafts.map(
        (id, draft) => MapEntry(id, _draftRow(draft)),
      );
      for (final template in expectedTemplates.values) {
        _templateRow(template, 0);
      }

      final localDrafts = {
        for (final row in await select(drafts).get())
          if (expectedDrafts.containsKey(row.id.toLowerCase())) row.id: row,
      };
      if (localDrafts.keys.any((id) => id != id.toLowerCase())) {
        throw const LegacyIosImportFailure('legacy_article_conflict');
      }
      for (final entry in expectedDrafts.entries) {
        final existing = localDrafts[entry.key];
        if (existing == null) {
          await into(drafts).insert(draftRows[entry.key]!);
        } else if (!_matchesLegacyDraft(existing, entry.value)) {
          throw const LegacyIosImportFailure('legacy_article_conflict');
        }
      }

      final ordered = await _orderedTemplates();
      final localTemplates = {for (final row in ordered) row.id: row};
      if (localTemplates.keys.any(
        (id) =>
            id != id.toLowerCase() &&
            expectedTemplates.containsKey(id.toLowerCase()),
      )) {
        throw const LegacyIosImportFailure('legacy_template_conflict');
      }
      var nextPosition = ordered.isEmpty ? 0 : ordered.last.position + 1;
      for (final entry in expectedTemplates.entries) {
        final expected = _templateRow(entry.value, nextPosition);
        final existing = localTemplates[entry.key];
        if (existing == null) {
          await into(customTemplates).insert(expected);
          nextPosition++;
        } else if (!_matchesLegacyTemplate(existing, entry.value)) {
          throw const LegacyIosImportFailure('legacy_template_conflict');
        }
      }

      final verifiedDrafts = {
        for (final row in await select(drafts).get()) row.id: row,
      };
      final verifiedTemplates = (await _orderedTemplates())
          .where((row) => expectedTemplates.containsKey(row.id))
          .toList();
      if (!expectedDrafts.entries.every((entry) {
            final row = verifiedDrafts[entry.key];
            return row != null && _matchesLegacyDraft(row, entry.value);
          }) ||
          !verifiedTemplates.every(
            (row) => _matchesLegacyTemplate(row, expectedTemplates[row.id]!),
          )) {
        throw const LegacyIosImportFailure('legacy_verification_failed');
      }
      if (!listEquals(
        verifiedTemplates.map((row) => row.id).toList(),
        expectedTemplates.keys.toList(),
      )) {
        throw const LegacyIosImportFailure('legacy_template_order_conflict');
      }

      try {
        await into(migrationReceipts)
            .insert(const MigrationReceipt(id: _legacyIosReceipt));
      } catch (_) {
        throw const LegacyIosImportFailure('legacy_receipt_write_failed');
      }
      return true;
    });
  }

  Future<void> saveDraft(ArticleDraft draft) async {
    _writeGate.checkNormalWrite();
    _invalidateTrashConfirmations(requireUuid(draft.id, 'id'));
    await into(drafts).insertOnConflictUpdate(_draftRow(draft));
  }

  Future<List<ArticleDraft>> listDrafts(DraftStatus status) => _read(() async {
    // SQLite's integer affinity can still hold corrupted non-integer values.
    // Read those rows without attempting to decode their deletion timestamps.
    final order = status == DraftStatus.trashed ? 'deleted_at DESC, ' : '';
    final rows = await customSelect(
      'SELECT id, title, article_type, questions, answers, tags, updated_at, '
      'status, CASE WHEN $_validDeletedAt THEN deleted_at END AS deleted_at '
      'FROM drafts WHERE status = ? ORDER BY ${order}updated_at DESC, id ASC',
      variables: [Variable<String>(status.name)],
      readsFrom: {drafts},
    ).get();
    return rows.map((row) => _draft(drafts.map(row.data))).toList();
  });

  static const _validDeletedAt =
      "typeof(deleted_at) = 'integer' AND deleted_at BETWEEN "
      "-${TrashRetention.maxDateMicros} AND ${TrashRetention.maxDateMicros}";

  DateTime _checkedTrashTime({DateTime? now}) {
    final wall = trashClock.now();
    if (trashClock.isHeld) throw const TrashClockChanged();
    return now ?? wall;
  }

  Future<void> moveToTrash(String id, {DateTime? now}) async {
    _writeGate.checkNormalWrite();
    final key = requireUuid(id, 'id');
    final affected = await transaction(() async {
      final deletedAt = _checkedTrashTime(now: now);
      final query = update(drafts)
        ..where(
          (row) =>
              row.id.equals(key) & row.status.equals(DraftStatus.active.name),
        );
      final changed = await query.write(
        DraftsCompanion(
          status: Value(DraftStatus.trashed.name),
          deletedAt: Value(deletedAt.microsecondsSinceEpoch),
        ),
      );
      _checkedTrashTime();
      return changed;
    });
    if (affected != 0) _invalidateTrashConfirmations(key);
  }

  Future<int> restoreDraft(
    String id, {
    DateTime? now,
    ArticleDraft? expected,
  }) async {
    final key = requireUuid(id, 'id');
    _invalidateTrashConfirmations(key);
    final query = update(drafts)
      ..where((row) => _trashTarget(row, key, expected));
    return query.write(
      DraftsCompanion(
        status: Value(DraftStatus.active.name),
        deletedAt: const Value(null),
        updatedAt: Value((now ?? DateTime.now()).microsecondsSinceEpoch),
      ),
    );
  }

  TrashDeletionConfirmation beginTrashDeletion(ArticleDraft draft) {
    _writeGate.checkNormalWrite();
    final confirmation = TrashDeletionConfirmation._(draft);
    final id = requireUuid(draft.id, 'id');
    (_trashConfirmations[id] ??= {}).add(confirmation);
    return confirmation;
  }

  void endTrashDeletion(TrashDeletionConfirmation confirmation) {
    final id = requireUuid(confirmation.draft.id, 'id');
    final confirmations = _trashConfirmations[id];
    confirmations?.remove(confirmation);
    if (confirmations?.isEmpty ?? false) _trashConfirmations.remove(id);
  }

  void _invalidateTrashConfirmations(String id) {
    _trashConfirmations.remove(id);
  }

  Future<Map<String, Object?>?> _readTrashEntry(String id) async {
    final row = await customSelect(
      'SELECT *, CASE WHEN $_validDeletedAt THEN deleted_at END AS valid_deleted_at '
      'FROM drafts WHERE id = ? AND status = ?',
      variables: [
        Variable<String>(id),
        Variable<String>(DraftStatus.trashed.name),
      ],
      readsFrom: {drafts},
    ).getSingleOrNull();
    return row?.data;
  }

  Future<bool> prepareTrashDeletion(
    TrashDeletionConfirmation confirmation,
  ) async {
    final draft = confirmation.draft;
    final id = requireUuid(draft.id, 'id');
    final stored = await _readTrashEntry(id);
    if (stored == null ||
        !(_trashConfirmations[id]?.contains(confirmation) ?? false) ||
        !_matchesLegacyDraft(
          drafts.map({...stored, 'deleted_at': stored['valid_deleted_at']}),
          draft,
        )) {
      return false;
    }
    confirmation._persisted = stored;
    return true;
  }

  Future<int> deleteConfirmedTrash(
    TrashDeletionConfirmation confirmation,
  ) async {
    _writeGate.checkNormalWrite();
    return transaction(() async {
      final id = requireUuid(confirmation.draft.id, 'id');
      final expected = confirmation._persisted;
      if (expected == null ||
          !(_trashConfirmations[id]?.contains(confirmation) ?? false)) {
        return 0;
      }
      final stored = await _readTrashEntry(id);
      if (stored == null ||
          !expected.entries.every((entry) {
            final current = stored[entry.key];
            final previous = entry.value;
            return previous is List<int> && current is List<int>
                ? listEquals(previous, current)
                : previous.runtimeType == current.runtimeType &&
                      previous == current;
          }) ||
          !(_trashConfirmations[id]?.contains(confirmation) ?? false)) {
        return 0;
      }
      // SQLite cannot upgrade an invalidated read snapshot to a write.
      return _deletePermanently(id, confirmation.draft);
    });
  }

  Future<int> deletePermanently(String id) => _deletePermanently(id, null);

  Future<int> _deletePermanently(String id, ArticleDraft? expected) async {
    _writeGate.checkNormalWrite();
    final key = requireUuid(id, 'id');
    return (delete(
      drafts,
    )..where((row) => _trashTarget(row, key, expected))).go();
  }

  Expression<bool> _trashTarget(Drafts row, String id, ArticleDraft? expected) {
    final target =
        row.id.equals(id) & row.status.equals(DraftStatus.trashed.name);
    if (expected == null) return target;
    final deletedAt = expected.deletedAt;
    return target &
        row.updatedAt.equals(expected.updatedAt.microsecondsSinceEpoch) &
        (deletedAt == null
            ? const CustomExpression<bool>('NOT ($_validDeletedAt)')
            : row.deletedAt.equals(deletedAt.microsecondsSinceEpoch));
  }

  bool get autoRemovesExpiredTrash =>
      kIsWeb || defaultTargetPlatform != TargetPlatform.iOS;

  Future<TrashCleanupResult> removeExpiredTrash({
    DateTime? now,
    bool refreshIfNewer = false,
  }) {
    if (_writeGate.locked || !autoRemovesExpiredTrash) {
      return Future.value((
        deletedCount: 0,
        retention: TrashRetention(now ?? trashClock.now()),
      ));
    }
    final wall = trashClock.now();
    if (trashClock.isHeld) return Future.error(const TrashClockChanged());

    final requestedAt = now ?? wall;
    final followup = _followupPurge;
    if (followup != null) {
      final pending = _latestFollowupRequest;
      if (refreshIfNewer && pending != null && requestedAt.isAfter(pending)) {
        _latestFollowupRequest = requestedAt;
      }
      return followup;
    }
    final active = _purgingTrash;
    if (active == null) {
      return _purgingTrash = _deleteExpiredTrash(now: now).whenComplete(() {
        _purgingTrash = null;
      });
    }

    if (!refreshIfNewer) return active;
    _latestFollowupRequest = requestedAt;
    return _followupPurge = active
        .then<TrashCleanupResult>((result) {
          final latestRequest = _latestFollowupRequest!;
          _latestFollowupRequest = null;
          if (!latestRequest.isAfter(result.retention.now)) return result;
          return _deleteExpiredTrash(now: now == null ? null : latestRequest);
        })
        .whenComplete(() {
          _latestFollowupRequest = null;
          _followupPurge = null;
        });
  }

  Future<TrashCleanupResult> _deleteExpiredTrash({DateTime? now}) async {
    _writeGate.checkNormalWrite();
    return transaction(() async {
      final retention = TrashRetention(_checkedTrashTime(now: now));
      final deletedCount =
          await (delete(drafts)..where(
                (row) =>
                    row.status.equals(DraftStatus.trashed.name) &
                    const CustomExpression<bool>('($_validDeletedAt)') &
                    row.deletedAt.isSmallerOrEqualValue(retention.cutoffMicros),
              ))
              .go();
      _checkedTrashTime();
      return (deletedCount: deletedCount, retention: retention);
    });
  }

  Future<List<ArticleTemplate>> listCustomTemplates() =>
      _read(() async => (await _orderedTemplates()).map(_template).toList());

  Future<void> saveCustomTemplate(ArticleTemplate template) async {
    _writeGate.checkNormalWrite();
    return transaction(() async {
      final id = requireUuid(template.id, 'id');
      final rows = await _orderedTemplates();
      final existing = rows.where((row) => row.id == id).firstOrNull;
      final nextPosition = rows.isEmpty ? 0 : rows.last.position + 1;
      await into(customTemplates).insertOnConflictUpdate(
        _templateRow(template, existing?.position ?? nextPosition),
      );
    });
  }

  Future<int> deleteCustomTemplate(String id) async {
    _writeGate.checkNormalWrite();
    return (delete(
      customTemplates,
    )..where((row) => row.id.equals(requireUuid(id, 'id')))).go();
  }

  Future<void> reorderCustomTemplates(List<String> ids) async {
    _writeGate.checkNormalWrite();
    final order = ids.map((id) => requireUuid(id, 'id')).toList();
    return transaction(() async {
      final existingIds = (await _orderedTemplates())
          .map((row) => row.id)
          .toSet();
      if (order.length != existingIds.length ||
          order.toSet().length != existingIds.length ||
          !existingIds.containsAll(order)) {
        throw ArgumentError('Provide each custom template ID exactly once.');
      }
      for (final (position, id) in order.indexed) {
        await (update(customTemplates)..where((row) => row.id.equals(id)))
            .write(CustomTemplatesCompanion(position: Value(position)));
      }
    });
  }

  Future<List<int>> exportBackup({DateTime? now}) async =>
      BackupManager().encode(await readBackupData(now: now));

  Future<BackupData> readBackupData({DateTime? now}) => _read(
    () => transaction(() async {
      final rows = await (select(
        drafts,
      )..orderBy([(row) => OrderingTerm.asc(row.id)])).get();
      return BackupData(
        schemaVersion: BackupManager.supportedSchemaVersion,
        exportedAt: now ?? DateTime.now(),
        drafts: rows.map(_draft).toList(),
        templates: await listCustomTemplates(),
      );
    }),
  );

  Future<void> restoreBackup(List<int> bytes) async {
    _writeGate.checkNormalWrite();
    await restoreBackupData(BackupManager().decode(bytes));
  }

  Future<void> restoreBackupData(BackupData backup) async {
    _writeGate.checkNormalWrite();
    await transaction(() async {
      TrashRetention? retention;
      if (autoRemovesExpiredTrash) {
        final now = trashClock.now();
        // Even future dates require a trustworthy clock to classify them.
        if (backup.drafts.any(
          (draft) =>
              draft.status == DraftStatus.trashed && draft.deletedAt != null,
        )) {
          if (trashClock.isHeld) throw const TrashClockChanged();
          retention = TrashRetention(now);
        }
      }
      final draftRows = [
        for (final draft in backup.drafts)
          _draftRow(draft, retention: retention),
      ];
      final templateRows = [
        for (final (position, template) in backup.templates.indexed)
          _templateRow(template, position),
      ];
      _trashConfirmations.clear();
      await delete(drafts).go();
      await delete(customTemplates).go();
      await batch((batch) {
        batch.insertAll(drafts, draftRows);
        batch.insertAll(customTemplates, templateRows);
      });
      if (retention != null) _checkedTrashTime();
      _trashConfirmations.clear();
    });
  }

  Future<List<TemplateRow>> _orderedTemplates() {
    return (select(
      customTemplates,
    )..orderBy([(row) => OrderingTerm.asc(row.position)])).get();
  }
}

DraftsCompanion _draftRow(ArticleDraft draft, {TrashRetention? retention}) =>
    DraftsCompanion.insert(
      id: requireUuid(draft.id, 'id'),
      title: draft.title,
      articleType: draft.articleType,
      questions: jsonEncode(draft.questions),
      answers: jsonEncode(draft.answers),
      tags: jsonEncode(draft.tags),
      updatedAt: draft.updatedAt.microsecondsSinceEpoch,
      status: draft.status.name,
      deletedAt: Value(
        (draft.status == DraftStatus.trashed &&
                    retention != null &&
                    retention.hasStarted(draft.deletedAt)
                ? retention.now
                : draft.deletedAt)
            ?.microsecondsSinceEpoch,
      ),
    );

ArticleDraft _draft(DraftRow row) => ArticleDraft(
  id: row.id,
  title: row.title,
  articleType: row.articleType,
  questions: _decodeList(row.questions),
  answers: Map<String, String>.from(jsonDecode(row.answers) as Map),
  tags: _decodeList(row.tags),
  updatedAt: DateTime.fromMicrosecondsSinceEpoch(row.updatedAt, isUtc: true),
  status: DraftStatus.values.byName(row.status),
  deletedAt: row.deletedAt == null
      ? null
      : DateTime.fromMicrosecondsSinceEpoch(row.deletedAt!, isUtc: true),
);

CustomTemplatesCompanion _templateRow(ArticleTemplate template, int position) {
  final id = requireUuid(template.id, 'id');
  if (template.isBuiltIn ||
      ArticleTemplate.builtInTemplates.any((builtIn) => builtIn.id == id)) {
    throw FormatException(
      'Built-in templates cannot be stored as custom templates.',
    );
  }
  return CustomTemplatesCompanion.insert(
    id: id,
    name: template.name,
    questions: jsonEncode(template.questions),
    iconName: template.iconName,
    position: position,
  );
}

ArticleTemplate _template(TemplateRow row) => ArticleTemplate(
  id: row.id,
  name: row.name,
  questions: _decodeList(row.questions),
  iconName: row.iconName,
);

List<String> _decodeList(String value) =>
    List<String>.from(jsonDecode(value) as List);

bool _matchesLegacyDraft(DraftRow row, ArticleDraft source) {
  final draft = _draft(row);
  return draft.title == source.title &&
      draft.articleType == source.articleType &&
      listEquals(draft.questions, source.questions) &&
      mapEquals(draft.answers, source.answers) &&
      listEquals(draft.tags, source.tags) &&
      draft.updatedAt.isAtSameMomentAs(source.updatedAt) &&
      draft.status == source.status &&
      draft.deletedAt?.microsecondsSinceEpoch ==
          source.deletedAt?.microsecondsSinceEpoch;
}

bool _matchesLegacyTemplate(TemplateRow row, ArticleTemplate source) =>
    row.name == source.name &&
    row.iconName == source.iconName &&
    listEquals(_decodeList(row.questions), source.questions);
