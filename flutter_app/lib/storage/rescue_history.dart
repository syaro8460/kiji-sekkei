import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/json_compat.dart';

enum RescueRunKind { initial, subsequent }

enum RescueCompletion {
  complete,
  empty,
  withExclusions,
  allExcluded,
  partial,
  partialWithExclusions,
}

enum RescueDataKind { article, template }

enum RescueSource { swiftData, userDefaults }

enum RescueDisposition { excluded, reused, originalId, newId }

enum RescueCandidateState {
  unrecorded,
  unknown,
  excluded,
  rescued,
  targetMissing,
}

enum RescueStartupState { pending, held, historyUnknown, completed }

final _sha256Hex = RegExp(r'^[0-9a-f]{64}$');
final _timestampBits = RegExp(r'^[0-9a-f]{16}$');

/// V1 compares unconverted source data. Dates are fixed-width binary64 bits
/// (Swift Date's reference-date seconds), before bridge rounding.
class RescueFingerprint {
  RescueFingerprint(this.version, this.digest) {
    if (version < 1 || digest.length != 64 || !_sha256Hex.hasMatch(digest)) {
      throw const FormatException('Invalid rescue fingerprint.');
    }
  }

  factory RescueFingerprint.sourceV1(
    RescueDataKind kind,
    Map<String, Object?> fields,
  ) {
    final allowed = switch (kind) {
      RescueDataKind.article => const {
        'title',
        'articleType',
        'questions',
        'answers',
        'tags',
        'updatedAtBits',
        'status',
        'deletedAtBits',
      },
      RescueDataKind.template => const {
        'name',
        'questions',
        'iconName',
        'isBuiltIn',
      },
    };
    if (!allowed.containsAll(fields.keys)) {
      throw const FormatException('Invalid rescue fingerprint field.');
    }
    for (final key in const ['updatedAtBits', 'deletedAtBits']) {
      final value = fields[key];
      if (value != null &&
          (value is! String ||
              value.length != 16 ||
              !_timestampBits.hasMatch(value))) {
        throw const FormatException('Invalid rescue timestamp.');
      }
    }
    final keys = fields.keys.toList()..sort();
    final canonical = jsonEncode([
      1,
      kind.name,
      {for (final key in keys) key: _canonicalValue(fields[key])},
    ]);
    return RescueFingerprint(
      1,
      sha256.convert(utf8.encode(canonical)).toString(),
    );
  }

  final int version;
  final String digest;
}

Object? _canonicalValue(Object? value) => switch (value) {
  null || String() || bool() => value,
  List<Object?>() => value.map(_canonicalValue).toList(),
  Map() => _canonicalMap(value),
  _ => throw const FormatException('Invalid rescue fingerprint value.'),
};

Map<String, Object?> _canonicalMap(Map<Object?, Object?> value) {
  if (value.keys.any((key) => key is! String)) {
    throw const FormatException('Invalid rescue fingerprint key.');
  }
  final keys = value.keys.cast<String>().toList()..sort();
  return {for (final key in keys) key: _canonicalValue(value[key])};
}

class RescueCandidate {
  RescueCandidate({
    required this.kind,
    required this.source,
    required String originalId,
    required this.fingerprint,
  }) : originalId = requireUuid(originalId, 'originalId') {
    if (kind == RescueDataKind.template &&
        source != RescueSource.userDefaults) {
      throw const FormatException('Invalid template rescue source.');
    }
  }

  final RescueDataKind kind;
  final RescueSource source;
  final String originalId;
  final RescueFingerprint fingerprint;
}

class RescueDecision {
  RescueDecision({
    required this.candidate,
    required this.disposition,
    String? targetId,
  }) : targetId = targetId == null ? null : requireUuid(targetId, 'targetId') {
    final target = this.targetId;
    final original = candidate.originalId;
    final valid = switch (disposition) {
      RescueDisposition.excluded => target == null,
      RescueDisposition.reused => target != null,
      RescueDisposition.originalId => target == original,
      RescueDisposition.newId => target != null && target != original,
    };
    if (!valid) throw const FormatException('Invalid rescue target.');
  }

  final RescueCandidate candidate;
  final RescueDisposition disposition;
  final String? targetId;
}
