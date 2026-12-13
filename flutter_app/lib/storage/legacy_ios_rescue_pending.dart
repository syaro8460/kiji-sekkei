import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'article_database.dart';

bool get supportsLegacyIosRescue =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// The preference is a hint. SQLite remains authoritative across connections.
class LegacyIosRescuePending {
  static const _key = 'flutter.legacyIosRescue.pendingRun';
  static Future<void>? _tail;
  late final _preferences = SharedPreferencesAsync();

  // Serialize across all instances in this isolate, including disposed pages.
  // SharedPreferences does not provide compare-and-swap across processes.
  Future<T> _ordered<T>(Future<T> Function() operation) {
    final result = _tail?.then((_) => operation()) ?? operation();
    late final Future<void> tail;
    tail = result
        .then<void>((_) {}, onError: (Object _, StackTrace _) {})
        .whenComplete(() {
          if (identical(_tail, tail)) _tail = null;
        });
    _tail = tail;
    return result;
  }

  Future<String?> _read() => _preferences.getString(_key);

  Future<String?> read() => _ordered(_read);

  Future<RescueResumeEvidence> inspect(ArticleDatabase database) =>
      _ordered(() async {
        final String? marker;
        try {
          marker = await _read();
        } catch (_) {
          return database.readRescueResumeEvidence(markerReadFailed: true);
        }
        return database.readRescueResumeEvidence(markerId: marker);
      });

  Future<void> save(String id) => _ordered(() async {
    final current = await _read();
    if (current != null && current != id) {
      throw StateError('Rescue ID changed.');
    }
    await _preferences.setString(_key, id);
    if (await _read() != id) throw StateError('Rescue ID was not saved.');
  });

  Future<void> remove(String id) => _ordered(() async {
    final current = await _read();
    if (current == null) return;
    if (current != id) throw StateError('Rescue ID changed.');
    await _preferences.remove(_key);
    if (await _read() != null) throw StateError('Rescue ID was not cleared.');
  });
}

enum LegacyIosRescueRecoveryStatus { ready, reselect, result, blocked }

typedef LegacyIosRescueRecovery = ({
  LegacyIosRescueRecoveryStatus status,
  bool? hasReceipt,
  bool initialResultNeedsAcknowledgement,
  RescueExecutionResult? result,
});

/// Prevents two routes in this isolate from recovering or submitting the same
/// request. Durable exclusion across connections still belongs to SQLite.
bool legacyIosRescueOperationInFlight = false;

extension LegacyIosRescueRecoveryStorage on LegacyIosRescuePending {
  /// Reconcile on entry or explicit recheck. Never resume from an ID alone.
  Future<LegacyIosRescueRecovery> recover(
    ArticleDatabase database,
    LegacyMigrationAccess access, {
    VoidCallback? onInvalidating,
  }) async {
    bool? hasReceipt;
    var initialNeedsAcknowledgement = false;
    LegacyIosRescueRecovery outcome(
      LegacyIosRescueRecoveryStatus status, [
      RescueExecutionResult? result,
    ]) => (
      status: status,
      hasReceipt: hasReceipt,
      initialResultNeedsAcknowledgement: initialNeedsAcknowledgement,
      result: result,
    );

    if (!supportsLegacyIosRescue) {
      return outcome(LegacyIosRescueRecoveryStatus.blocked);
    }
    if (legacyIosRescueOperationInFlight) {
      final evidence = await database.readRescueResumeEvidence();
      hasReceipt = evidence.hasReceipt;
      initialNeedsAcknowledgement = evidence.initialResultNeedsAcknowledgement;
      return outcome(LegacyIosRescueRecoveryStatus.blocked);
    }
    legacyIosRescueOperationInFlight = true;
    try {
      var retired = false;
      // At most two observed IDs need attention. Re-read after each durable
      // change and leave competing new work alone if the snapshot keeps moving.
      for (var pass = 0; pass < 4; pass++) {
        final evidence = await inspect(database);
        hasReceipt = evidence.hasReceipt;
        initialNeedsAcknowledgement =
            evidence.initialResultNeedsAcknowledgement;
        if (hasReceipt == null ||
            evidence.outstanding.status == RescueAttemptStatus.inconsistent ||
            (evidence.outstanding.attempt == null &&
                evidence.marker?.status == RescueAttemptStatus.inconsistent)) {
          return outcome(LegacyIosRescueRecoveryStatus.blocked);
        }
        final outstanding = evidence.outstanding.attempt;
        final id = outstanding?.id ?? evidence.markerId;
        if (id == null) {
          if (evidence.markerReadFailed) {
            return outcome(LegacyIosRescueRecoveryStatus.blocked);
          }
          return outcome(
            retired
                ? LegacyIosRescueRecoveryStatus.reselect
                : LegacyIosRescueRecoveryStatus.ready,
          );
        }

        final state = outstanding == null
            ? evidence.marker!
            : evidence.outstanding;
        switch (state.status) {
          case RescueAttemptStatus.committed:
            if (state.attempt?.acknowledgedAtMicros != null) {
              await removeIfMatching(id);
              continue;
            }
            final result = await database.findLegacyIosRescueResult(id);
            if (result == null || hasReceipt != true) {
              return outcome(LegacyIosRescueRecoveryStatus.blocked);
            }
            return outcome(LegacyIosRescueRecoveryStatus.result, result);
          case RescueAttemptStatus.pending:
          case RescueAttemptStatus.missing:
            if (isLegacyIosRescueExecuting(id)) {
              return outcome(LegacyIosRescueRecoveryStatus.blocked);
            }
            onInvalidating?.call();
            final change = state.status == RescueAttemptStatus.pending
                ? await database.invalidateRescueAttempt(access, id)
                : await database.invalidateLegacyRescueId(access, id);
            if (change.status == RescueAttemptStatus.invalidated) {
              retired = true;
              await removeIfMatching(id);
              continue;
            }
            if (change.status == RescueAttemptStatus.committed) continue;
            // A commit may have won despite a lost write response.
            final fresh = await database.readRescueAttempt(id);
            if (fresh.status == RescueAttemptStatus.invalidated) {
              retired = true;
              await removeIfMatching(id);
              continue;
            }
            if (fresh.status == RescueAttemptStatus.committed) continue;
            return outcome(LegacyIosRescueRecoveryStatus.blocked);
          case RescueAttemptStatus.invalidated:
            retired = true;
            await removeIfMatching(id);
            continue;
          default:
            return outcome(LegacyIosRescueRecoveryStatus.blocked);
        }
      }
      return outcome(LegacyIosRescueRecoveryStatus.blocked);
    } catch (_) {
      return outcome(LegacyIosRescueRecoveryStatus.blocked);
    } finally {
      legacyIosRescueOperationInFlight = false;
    }
  }

  /// A recovered result can belong to a different ID than the current hint.
  Future<void> removeIfMatching(String id) => _ordered(() async {
    if (await _read() != id) return;
    await _preferences.remove(LegacyIosRescuePending._key);
    if (await _read() == id) throw StateError('Rescue ID was not cleared.');
  });
}
