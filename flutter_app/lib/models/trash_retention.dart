class TrashRetention {
  TrashRetention(DateTime now) : now = now.toUtc();

  static const duration = Duration(days: 30);
  // Dart DateTime supports 100 million days on either side of the Unix epoch.
  static const maxDateMicros = 8640000000000000000;

  final DateTime now;

  int get cutoffMicros => now.microsecondsSinceEpoch - duration.inMicroseconds;

  bool hasStarted(DateTime? deletedAt) =>
      deletedAt != null && !deletedAt.isAfter(now);

  Duration? remaining(DateTime? deletedAt) {
    if (deletedAt == null || !hasStarted(deletedAt)) return null;
    if (deletedAt.microsecondsSinceEpoch <= cutoffMicros) return Duration.zero;
    return duration - now.difference(deletedAt);
  }

  static int roundedUpDays(Duration remaining) {
    const day = Duration.microsecondsPerDay;
    return (remaining.inMicroseconds + day - 1) ~/ day;
  }
}

typedef TrashCleanupResult = ({int deletedCount, TrashRetention retention});

class TrashClock {
  TrashClock({DateTime Function()? wallNow, Duration Function()? elapsed})
    : _wallNow = wallNow ?? DateTime.now,
      _elapsed = elapsed ?? _monotonicClock() {
    _baseline = _wallNow().toUtc();
    _baselineElapsed = _elapsed();
  }

  static const tolerance = Duration(minutes: 5);
  final DateTime Function() _wallNow;
  final Duration Function() _elapsed;
  late final DateTime _baseline;
  late final Duration _baselineElapsed;
  bool _held = false;

  bool get isHeld => _held;

  DateTime now() {
    final current = _wallNow().toUtc();
    final elapsed = _elapsed() - _baselineElapsed;
    final drift = current.difference(_baseline) - elapsed;
    if (drift.abs() >= tolerance) _held = true;
    return current;
  }

  static Duration Function() _monotonicClock() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsed;
  }
}

class TrashClockChanged implements Exception {
  const TrashClockChanged();

  static const title = '端末の日時を確認してください';
  static const instructions =
      '端末の日時に大きな変更が検出されたため、データ保護のためにこの操作を一時停止しています。'
      '端末の日時を正しく設定し、アプリを再起動してから再度お試しください。';

  static const notice = '端末時刻の変更を検出したため、自動削除を保留しました。';
}
