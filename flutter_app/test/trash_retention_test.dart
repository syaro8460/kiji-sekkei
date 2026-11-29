import 'package:flutter_app/models/json_compat.dart';
import 'package:flutter_app/models/trash_retention.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final deletedAt = DateTime.utc(2026, 3, 1, 3, 4, 5, 6, 7);
  const microsecond = Duration(microseconds: 1);
  const day = Duration(days: 1);

  test('uses the exact inclusive 720-hour boundary', () {
    final expiry = deletedAt.add(TrashRetention.duration);
    expect(
      TrashRetention(expiry.subtract(microsecond)).remaining(deletedAt),
      microsecond,
    );
    expect(TrashRetention(expiry).remaining(deletedAt), Duration.zero);
    expect(
      TrashRetention(expiry.add(microsecond)).remaining(deletedAt),
      Duration.zero,
    );
  });

  test('calculates remaining days by rounding up 24-hour periods', () {
    final expiry = deletedAt.add(TrashRetention.duration);
    final atDeletion = TrashRetention(deletedAt).remaining(deletedAt)!;
    final exactlyOneDay = TrashRetention(expiry.subtract(day))
        .remaining(deletedAt)!;
    expect(TrashRetention.roundedUpDays(atDeletion), 30);
    expect(TrashRetention.roundedUpDays(exactlyOneDay), 1);
    expect(TrashRetention.roundedUpDays(exactlyOneDay + microsecond), 2);
    expect(TrashRetention.roundedUpDays(exactlyOneDay - microsecond), 1);
    expect(
      TrashRetention(deletedAt).remaining(deletedAt.add(microsecond)),
      isNull,
    );
    expect(TrashRetention(deletedAt).remaining(null), isNull);
  });

  test('offset and daylight saving changes do not alter elapsed hours', () {
    final beforeDst = DateTime.parse('2026-03-01T09:00:00-05:00');
    final afterDst = DateTime.parse('2026-03-31T09:00:00-04:00');
    expect(
      TrashRetention(afterDst).remaining(beforeDst),
      const Duration(hours: 1),
    );
    expect(
      TrashRetention(afterDst).remaining(DateTime.utc(2026, 3, 1, 14)),
      const Duration(hours: 1),
    );
  });

  test(
    'validates calendar components and keeps valid offsets and fractions',
    () {
      for (final date in [
        '2025-02-29T10:00:00Z',
        '2026-04-31T10:00:00Z',
        '2026-13-01T10:00:00Z',
        '2026-01-00T10:00:00Z',
        '2026-01-01T24:00:00Z',
        '2026-01-01T01:60:00Z',
        '2026-01-01T01:00:60Z',
        '2026-01-01T01:00:00+09:60',
        '2026-01-01T01:00:00-24:00',
      ]) {
        expect(
          () => parseIso8601Date(date, 'deletedAt'),
          throwsFormatException,
        );
      }
      expect(
        parseIso8601Date('2024-02-29T09:00:00.123456+09:00', 'deletedAt'),
        DateTime.utc(2024, 2, 29, 0, 0, 0, 123, 456),
      );
    },
  );

  for (final sign in [-1, 1]) {
    test(
      'latches the clock hold after a wall-clock jump (direction $sign)',
      () {
        var wall = deletedAt;
        var elapsed = Duration.zero;
        final clock = TrashClock(wallNow: () => wall, elapsed: () => elapsed);
        elapsed = const Duration(hours: 1);
        wall = deletedAt.add(elapsed).add(const Duration(seconds: 1));
        expect(clock.now(), wall);
        expect(clock.isHeld, isFalse);
        wall = deletedAt.add(elapsed + TrashClock.tolerance * sign);
        clock.now();
        expect(clock.isHeld, isTrue);
        wall = deletedAt.add(elapsed);
        clock.now();
        expect(clock.isHeld, isTrue);
      },
    );
  }
}
