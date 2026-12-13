import 'package:flutter/services.dart';

import '../models/article_draft.dart';
import '../models/article_template.dart';
import '../models/json_compat.dart';
import 'article_database.dart';
import 'legacy_ios_migration.dart';
import 'rescue_history.dart';

enum RescueReadStatus { available, missing, corrupt, unavailable }

typedef LegacyRescueCandidate<T> = ({
  String sourceUuid,
  RescueCandidate identity,
  Map<String, Object?> comparison,
  T registration,
  int? position,
});

typedef LegacyRescueSection<T> = ({
  RescueReadStatus status,
  List<LegacyRescueCandidate<T>> candidates,
});

typedef LegacyRescueSnapshot = ({
  LegacyRescueSection<ArticleDraft> swiftDataArticles,
  LegacyRescueSection<ArticleDraft> userDefaultsArticles,
  LegacyRescueSection<ArticleTemplate> userDefaultsTemplates,
  ({RescueReadStatus status, bool? completed}) legacyCompletionFlag,
});

const _channel = MethodChannel('kijisekkei/legacy_ios_migration');

/// Returns null for an excluded bundle ID. The native read takes no write
/// capability and can run independently of the local migration receipt.
Future<LegacyRescueSnapshot?> readLegacyIosRescueCandidates() async {
  final Map<String, Object?>? response;
  try {
    response = await _channel.invokeMapMethod<String, Object?>(
      'readRescueCandidates',
    );
  } catch (_) {
    throw const LegacyIosMigrationFailure(
      LegacyIosMigrationStage.nativeRead,
      'legacy_read_failed',
    );
  }

  try {
    if (response?['applicable'] == false) return null;
    if (response == null ||
        response['applicable'] != true ||
        response['version'] != 1) {
      throw const FormatException('Unexpected rescue reply.');
    }
    final flag = response['legacyCompletionFlag'] as Map;
    final status = RescueReadStatus.values.byName(flag['status'] as String);
    final completed = flag['completed'] as bool?;
    if ((status == RescueReadStatus.available) != (completed != null)) {
      throw const FormatException('Unexpected legacy flag.');
    }
    return (
      swiftDataArticles: _decodeSection(
        response['swiftDataArticles'],
        RescueSource.swiftData,
        RescueDataKind.article,
        decodeLegacyIosRegistrationDraft,
      ),
      userDefaultsArticles: _decodeSection(
        response['userDefaultsArticles'],
        RescueSource.userDefaults,
        RescueDataKind.article,
        decodeLegacyIosRegistrationDraft,
      ),
      userDefaultsTemplates: _decodeSection(
        response['userDefaultsTemplates'],
        RescueSource.userDefaults,
        RescueDataKind.template,
        (item) =>
            ArticleTemplate.fromJson(Map<String, dynamic>.from(item as Map)),
      ),
      legacyCompletionFlag: (status: status, completed: completed),
    );
  } catch (_) {
    throw const LegacyIosMigrationFailure(
      LegacyIosMigrationStage.bridgeValidation,
      'legacy_snapshot_invalid',
    );
  }
}

/// Reads the Flutter startup receipt and ledger summary. A receipt without
/// an initial run has no proven candidate-level history.
Future<({RescueStartupState state, RescueRunRow? initial, bool rescuedAgain})>
readLegacyIosRescueHistory(ArticleDatabase database) =>
    database.readRescueProgress();

LegacyRescueSection<T> _decodeSection<T>(
  Object? value,
  RescueSource source,
  RescueDataKind kind,
  T Function(Object?) decodeRegistration,
) {
  final section = value as Map;
  final status = RescueReadStatus.values.byName(section['status'] as String);
  final ids = <String>{};
  var lastPosition = -1;
  final candidates = <LegacyRescueCandidate<T>>[
    for (final raw in section['candidates'] as List)
      _decodeCandidate(raw as Map, source, kind, decodeRegistration),
  ];
  for (final candidate in candidates) {
    if (!ids.add(candidate.identity.originalId) ||
        (candidate.position != null && candidate.position! <= lastPosition)) {
      throw const FormatException('Unexpected rescue section ordering.');
    }
    lastPosition = candidate.position ?? lastPosition;
  }
  if (candidates.isNotEmpty &&
      (status == RescueReadStatus.missing ||
          status == RescueReadStatus.unavailable)) {
    throw const FormatException('Unexpected rescue section state.');
  }
  return (status: status, candidates: List.unmodifiable(candidates));
}

LegacyRescueCandidate<T> _decodeCandidate<T>(
  Map raw,
  RescueSource source,
  RescueDataKind kind,
  T Function(Object?) decodeRegistration,
) {
  final uuid = raw['originalId'] as String;
  final originalId = requireUuid(uuid, 'originalId');
  final fields = raw['registration'] as Map;
  final position = raw['position'] as int?;
  if (requireUuid(fields['id'], 'id') != originalId ||
      (kind == RescueDataKind.template) != (position != null)) {
    throw const FormatException('Unexpected rescue candidate.');
  }
  final comparison = _freeze(raw['comparison']) as Map<String, Object?>;
  final registration = decodeRegistration(fields);
  if (kind == RescueDataKind.article &&
      (comparison['title'] is! String ||
          comparison['articleType'] is! String ||
          comparison['updatedAtBits'] is! String)) {
    throw const FormatException('Incomplete article comparison.');
  }
  if (registration is ArticleTemplate &&
      (registration.isBuiltIn ||
          ArticleTemplate.builtInTemplates.any(
            (template) => template.id == originalId,
          ) ||
          comparison['name'] is! String ||
          comparison['questions'] is! List ||
          comparison['iconName'] is! String ||
          comparison['isBuiltIn'] != false)) {
    throw const FormatException('Invalid rescue template.');
  }
  return (
    sourceUuid: uuid,
    identity: RescueCandidate(
      kind: kind,
      source: source,
      originalId: originalId,
      fingerprint: RescueFingerprint.sourceV1(kind, comparison),
    ),
    comparison: comparison,
    registration: registration,
    position: position,
  );
}

Object? _freeze(Object? value) => switch (value) {
  Map() => Map<String, Object?>.unmodifiable({
    for (final entry in value.entries)
      entry.key as String: _freeze(entry.value),
  }),
  List() => List<Object?>.unmodifiable(value.map(_freeze)),
  _ => value,
};
