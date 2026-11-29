import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb, listEquals, mapEquals;

import '../models/article_draft.dart';
import '../models/article_template.dart';
import '../models/backup_data.dart';
import '../models/backup_manager.dart';
import '../models/json_compat.dart';
import '../models/trash_retention.dart';

part 'article_database.g.dart';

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

class TrashDeletionConfirmation {
  TrashDeletionConfirmation._(this.draft);

  final ArticleDraft draft;
  Map<String, Object?>? _persisted;
}

@DriftDatabase(tables: [Drafts, CustomTemplates, MigrationReceipts])
class ArticleDatabase extends _$ArticleDatabase {
  ArticleDatabase(super.executor, {TrashClock? trashClock})
    : trashClock = trashClock ?? TrashClock();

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
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (migrator, from, to) async {
      if (from < 2) await migrator.createTable(migrationReceipts);
    },
  );

  static const _legacyIosReceipt = 'swiftui-ios-1.0';

  Future<bool> hasCompletedLegacyIosMigration() async =>
      await (select(
        migrationReceipts,
      )..where((row) => row.id.equals(_legacyIosReceipt))).getSingleOrNull() !=
      null;

  Future<void> importLegacyIosData(
    List<ArticleDraft> sourceDrafts,
    List<ArticleTemplate> sourceTemplates,
  ) {
    return transaction(() async {
      if (await hasCompletedLegacyIosMigration()) return;

      final expectedDrafts = {
        for (final draft in sourceDrafts) requireUuid(draft.id, 'id'): draft,
      };
      final expectedTemplates = {
        for (final template in sourceTemplates)
          requireUuid(template.id, 'id'): template,
      };
      if (expectedDrafts.length != sourceDrafts.length ||
          expectedTemplates.length != sourceTemplates.length) {
        throw const FormatException('Duplicate IDs in legacy data.');
      }

      final localDrafts = {
        for (final row in await select(drafts).get()) row.id: row,
      };
      for (final entry in expectedDrafts.entries) {
        final existing = localDrafts[entry.key];
        if (existing == null) {
          await into(drafts).insert(_draftRow(entry.value));
        } else if (!_matchesLegacyDraft(existing, entry.value)) {
          throw const FormatException(
            'Legacy article conflicts with local data.',
          );
        }
      }

      final ordered = await _orderedTemplates();
      final localTemplates = {for (final row in ordered) row.id: row};
      var nextPosition = ordered.isEmpty ? 0 : ordered.last.position + 1;
      for (final entry in expectedTemplates.entries) {
        final expected = _templateRow(entry.value, nextPosition);
        final existing = localTemplates[entry.key];
        if (existing == null) {
          await into(customTemplates).insert(expected);
          nextPosition++;
        } else if (!_matchesLegacyTemplate(existing, entry.value)) {
          throw const FormatException(
            'Legacy template conflicts with local data.',
          );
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
          !listEquals(
            verifiedTemplates.map((row) => row.id).toList(),
            expectedTemplates.keys.toList(),
          ) ||
          !verifiedTemplates.every(
            (row) => _matchesLegacyTemplate(row, expectedTemplates[row.id]!),
          )) {
        throw const FormatException('Legacy migration verification failed.');
      }

      await into(migrationReceipts)
          .insert(const MigrationReceipt(id: _legacyIosReceipt));
    });
  }

  Future<void> saveDraft(ArticleDraft draft) async {
    _invalidateTrashConfirmations(requireUuid(draft.id, 'id'));
    await into(drafts).insertOnConflictUpdate(_draftRow(draft));
  }

  Future<List<ArticleDraft>> listDrafts(DraftStatus status) async {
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
  }

  static const _validDeletedAt =
      "typeof(deleted_at) = 'integer' AND deleted_at BETWEEN "
      "-${TrashRetention.maxDateMicros} AND ${TrashRetention.maxDateMicros}";

  DateTime _checkedTrashTime({DateTime? now}) {
    final wall = trashClock.now();
    if (trashClock.isHeld) throw const TrashClockChanged();
    return now ?? wall;
  }

  Future<void> moveToTrash(String id, {DateTime? now}) async {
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

  Future<int> deleteConfirmedTrash(TrashDeletionConfirmation confirmation) {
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

  Future<int> _deletePermanently(String id, ArticleDraft? expected) {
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
    if (!autoRemovesExpiredTrash) {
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

  Future<TrashCleanupResult> _deleteExpiredTrash({DateTime? now}) {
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

  Future<List<ArticleTemplate>> listCustomTemplates() async {
    return (await _orderedTemplates()).map(_template).toList();
  }

  Future<void> saveCustomTemplate(ArticleTemplate template) {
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

  Future<int> deleteCustomTemplate(String id) {
    return (delete(
      customTemplates,
    )..where((row) => row.id.equals(requireUuid(id, 'id')))).go();
  }

  Future<void> reorderCustomTemplates(List<String> ids) {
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

  Future<List<int>> exportBackup({DateTime? now}) {
    return transaction(() async {
      final rows = await (select(
        drafts,
      )..orderBy([(row) => OrderingTerm.asc(row.id)])).get();
      return BackupManager().encode(
        BackupData(
          schemaVersion: BackupManager.supportedSchemaVersion,
          exportedAt: now ?? DateTime.now(),
          drafts: rows.map(_draft).toList(),
          templates: await listCustomTemplates(),
        ),
      );
    });
  }

  Future<void> restoreBackup(List<int> bytes) async {
    await restoreBackupData(BackupManager().decode(bytes));
  }

  Future<void> restoreBackupData(BackupData backup) async {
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
  answers: (jsonDecode(row.answers) as Map<String, dynamic>)
      .cast<String, String>(),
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
    (jsonDecode(value) as List<dynamic>).cast<String>();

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
