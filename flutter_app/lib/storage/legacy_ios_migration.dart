import 'package:flutter/services.dart';

import '../models/article_draft.dart';
import '../models/article_template.dart';
import 'article_database.dart';

const _channel = MethodChannel('kijisekkei/legacy_ios_migration');

enum LegacyIosMigrationOutcome {
  imported,
  empty,
  notApplicable,
  alreadyCompleted,
  completedByRescue,
}

enum LegacyIosMigrationStage { nativeRead, bridgeValidation, database }

class LegacyIosMigrationFailure implements Exception {
  const LegacyIosMigrationFailure(this.stage, this.code);

  final LegacyIosMigrationStage stage;
  final String code;
}

const _nativeCodes = {
  'protected_data_unavailable',
  'legacy_unsupported_system',
  'legacy_articles_invalid',
  'legacy_templates_invalid',
  'legacy_flag_invalid',
  'legacy_defaults_read_failed',
  'legacy_store_invalid',
  'legacy_store_read_failed',
  'legacy_store_sidecars_only',
  'legacy_flag_inconsistent',
  'legacy_source_ambiguous',
  'legacy_read_failed',
};

const _diagnosticCodes = {
  ..._nativeCodes,
  'legacy_channel_unavailable',
  'legacy_snapshot_invalid',
  'legacy_receipt_read_failed',
  'legacy_receipt_unconfirmed',
  'legacy_rescue_pending',
  'legacy_rescue_state_unknown',
  'legacy_duplicate_ids',
  'legacy_article_conflict',
  'legacy_template_conflict',
  'legacy_template_order_conflict',
  'legacy_verification_failed',
  'legacy_receipt_write_failed',
  'legacy_import_failed',
};

class MigrationDiagnostic {
  const MigrationDiagnostic._(this.code, this.stage);

  factory MigrationDiagnostic.fromError(Object error) {
    if (error is! LegacyIosMigrationFailure) {
      return const MigrationDiagnostic._('legacy_unknown_error', '移行処理');
    }
    final stage = switch (error.stage) {
      LegacyIosMigrationStage.nativeRead => '旧データの読み取り',
      LegacyIosMigrationStage.bridgeValidation => '移行データの検証',
      LegacyIosMigrationStage.database => 'Flutterデータベース',
    };
    return MigrationDiagnostic._(
      _diagnosticCodes.contains(error.code)
          ? error.code
          : 'legacy_unknown_error',
      stage,
    );
  }

  final String code;
  final String stage;

  String format(({String app, String os}) versions) =>
      'エラーコード：$code\n処理段階：$stage\n'
      'アプリバージョン：${_safeVersion(versions.app)}\nOSバージョン：${_safeVersion(versions.os)}';
}

String _safeVersion(String value) =>
    RegExp(r'^[0-9]{1,6}(\.[0-9]{1,6}){0,3}$').hasMatch(value)
    ? value
    : '取得できません';

Future<({String app, String os})> readMigrationVersions() async {
  try {
    final data = await const MethodChannel('kijisekkei/migration_diagnostics')
        .invokeMapMethod<String, String>('versions')
        .timeout(const Duration(seconds: 2));
    return (app: data?['app'] ?? '', os: data?['os'] ?? '');
  } catch (_) {
    return (app: '', os: '');
  }
}

Future<LegacyIosMigrationOutcome> migrateLegacyIosData(
  ArticleDatabase database,
) async {
  final completed = await _checkAutomaticMigration(database);
  if (completed != null) return completed;

  final Map<String, Object?>? snapshot;
  try {
    snapshot = await _channel.invokeMapMethod<String, Object?>('read');
  } on PlatformException catch (error) {
    final concurrent = await _checkAutomaticMigration(database);
    if (concurrent != null) return concurrent;
    throw LegacyIosMigrationFailure(
      LegacyIosMigrationStage.nativeRead,
      _nativeCodes.contains(error.code) ? error.code : 'legacy_read_failed',
    );
  } on MissingPluginException {
    final concurrent = await _checkAutomaticMigration(database);
    if (concurrent != null) return concurrent;
    throw const LegacyIosMigrationFailure(
      LegacyIosMigrationStage.nativeRead,
      'legacy_channel_unavailable',
    );
  } catch (_) {
    final concurrent = await _checkAutomaticMigration(database);
    if (concurrent != null) return concurrent;
    throw const LegacyIosMigrationFailure(
      LegacyIosMigrationStage.bridgeValidation,
      'legacy_snapshot_invalid',
    );
  }

  final concurrent = await _checkAutomaticMigration(database);
  if (concurrent != null) return concurrent;
  if (snapshot?['applicable'] == false) {
    return LegacyIosMigrationOutcome.notApplicable;
  }
  final List<ArticleDraft> drafts;
  final List<ArticleTemplate> templates;
  final bool empty;
  try {
    if (snapshot == null ||
        snapshot['applicable'] != true ||
        snapshot['version'] != 1) {
      throw const FormatException('Unexpected migration reply.');
    }
    drafts = (snapshot['drafts'] as List)
        .map(decodeLegacyIosRegistrationDraft)
        .toList();
    templates = (snapshot['templates'] as List)
        .map(
          (item) =>
              ArticleTemplate.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
    empty = drafts.isEmpty && templates.isEmpty;
    if (snapshot['outcome'] != (empty ? 'empty' : 'ready')) {
      throw const FormatException('Unexpected migration outcome.');
    }
  } catch (_) {
    throw const LegacyIosMigrationFailure(
      LegacyIosMigrationStage.bridgeValidation,
      'legacy_snapshot_invalid',
    );
  }

  final bool imported;
  try {
    imported = await database.importLegacyIosData(drafts, templates);
  } catch (error) {
    // A writer may have won during the native read or a SQLite lock race.
    // Use a new database snapshot before classifying the failure.
    final concurrent = await _checkAutomaticMigration(database);
    if (concurrent != null) return concurrent;
    throw LegacyIosMigrationFailure(
      LegacyIosMigrationStage.database,
      error is LegacyIosImportFailure ? error.code : 'legacy_import_failed',
    );
  }
  if (!imported) {
    final concurrent = await _checkAutomaticMigration(database);
    if (concurrent != null) return concurrent;
    throw const LegacyIosMigrationFailure(
      LegacyIosMigrationStage.database,
      'legacy_rescue_state_unknown',
    );
  }
  return empty
      ? LegacyIosMigrationOutcome.empty
      : LegacyIosMigrationOutcome.imported;
}

Future<LegacyIosMigrationOutcome?> _checkAutomaticMigration(
  ArticleDatabase database,
) async {
  final LegacyIosMigrationDbState state;
  try {
    state = await database.readLegacyIosMigrationDbState();
  } catch (_) {
    throw const LegacyIosMigrationFailure(
      LegacyIosMigrationStage.database,
      'legacy_receipt_read_failed',
    );
  }
  return switch (state) {
    LegacyIosMigrationDbState.ready => null,
    LegacyIosMigrationDbState.autoCommitted =>
      LegacyIosMigrationOutcome.alreadyCompleted,
    LegacyIosMigrationDbState.rescueCommitted =>
      LegacyIosMigrationOutcome.completedByRescue,
    LegacyIosMigrationDbState.rescuePending =>
      throw const LegacyIosMigrationFailure(
        LegacyIosMigrationStage.database,
        'legacy_rescue_pending',
      ),
    LegacyIosMigrationDbState.inconsistent =>
      throw const LegacyIosMigrationFailure(
        LegacyIosMigrationStage.database,
        'legacy_rescue_state_unknown',
      ),
  };
}

ArticleDraft decodeLegacyIosRegistrationDraft(Object? item) {
  final fields = Map<String, dynamic>.from(item as Map);
  if (fields['status'] is! String ||
      fields['tags'] is! List ||
      fields['answers'] is! Map) {
    throw const FormatException('Missing migration article fields.');
  }
  final updatedAt = fields.remove('updatedAtMicros') as int;
  final deletedAt = fields.remove('deletedAtMicros') as int?;
  fields['updatedAt'] = DateTime.fromMicrosecondsSinceEpoch(
    updatedAt,
    isUtc: true,
  ).toIso8601String();
  fields['deletedAt'] = deletedAt == null
      ? null
      : DateTime.fromMicrosecondsSinceEpoch(
          deletedAt,
          isUtc: true,
        ).toIso8601String();
  return ArticleDraft.fromJson(fields);
}
