import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/storage/article_database.dart';
import 'package:flutter_app/storage/legacy_ios_migration.dart';
import 'package:flutter_app/storage/legacy_ios_rescue.dart';
import 'package:flutter_app/storage/rescue_history.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('kijisekkei/legacy_ios_migration');
const _id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _templateId = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

Map<String, Object?> _article(String bits, {bool explicitNull = false}) => {
  'originalId': _id.toUpperCase(),
  'comparison': {
    'title': '',
    'articleType': '日記',
    'updatedAtBits': bits,
    if (explicitNull) 'answers': null,
  },
  'registration': {
    'id': _id,
    'title': '',
    'articleType': '日記',
    'updatedAtMicros': 1700000000123456,
    'answers': <String, String>{},
    'tags': <String>[],
    'status': 'active',
  },
};

Map<String, Object?> _template(int position) {
  final fields = {
    'name': '旧テンプレート',
    'questions': ['質問'],
    'iconName': 'doc.text',
    'isBuiltIn': false,
  };
  return {
    'originalId': _templateId,
    'comparison': fields,
    'registration': {'id': _templateId, ...fields},
    'position': position,
  };
}

Map<String, Object?> _section(String status, [List<Object?> rows = const []]) =>
    {'status': status, 'candidates': rows};

Map<String, Object?> _reply() => {
  'applicable': true,
  'version': 1,
  'swiftDataArticles': _section('available', [_article('41c0000000000001')]),
  'userDefaultsArticles': _section('corrupt', [
    _article('41c0000000000002', explicitNull: true),
  ]),
  'userDefaultsTemplates': _section('available', [_template(4)]),
  'legacyCompletionFlag': {'status': 'available', 'completed': false},
};

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  test('keeps source, pre-rounding fields, partial candidates and template position', () async {
    messenger.setMockMethodCallHandler(_channel, (call) async {
      expect(call.method, 'readRescueCandidates');
      return _reply();
    });
    final snapshot = (await readLegacyIosRescueCandidates())!;
    final swift = snapshot.swiftDataArticles.candidates.single;
    final defaults = snapshot.userDefaultsArticles.candidates.single;
    expect(swift.identity.source, RescueSource.swiftData);
    expect(defaults.identity.source, RescueSource.userDefaults);
    expect(swift.sourceUuid, _id.toUpperCase());
    expect(swift.identity.originalId, _id);
    expect(swift.comparison['title'], '');
    expect(swift.comparison.containsKey('answers'), isFalse);
    expect(defaults.comparison.containsKey('answers'), isTrue);
    expect(defaults.comparison['answers'], isNull);
    expect(swift.registration.updatedAt, defaults.registration.updatedAt);
    expect(
      swift.identity.fingerprint.digest,
      isNot(defaults.identity.fingerprint.digest),
    );
    expect(snapshot.userDefaultsArticles.status, RescueReadStatus.corrupt);
    expect(snapshot.userDefaultsTemplates.candidates.single.position, 4);
    expect(
      snapshot.userDefaultsTemplates.candidates.single.identity.kind,
      RescueDataKind.template,
    );
    expect(snapshot.legacyCompletionFlag.completed, isFalse);
  });

  test(
    'distinguishes unavailable, missing, empty and excluded bundle',
    () async {
      messenger.setMockMethodCallHandler(
        _channel,
        (_) async => {
          ..._reply(),
          'swiftDataArticles': _section('unavailable'),
          'userDefaultsArticles': _section('missing'),
          'userDefaultsTemplates': _section('available'),
          'legacyCompletionFlag': {'status': 'missing'},
        },
      );
      final snapshot = (await readLegacyIosRescueCandidates())!;
      expect(snapshot.swiftDataArticles.status, RescueReadStatus.unavailable);
      expect(snapshot.userDefaultsArticles.status, RescueReadStatus.missing);
      expect(snapshot.userDefaultsTemplates.status, RescueReadStatus.available);
      expect(snapshot.userDefaultsTemplates.candidates, isEmpty);
      expect(snapshot.legacyCompletionFlag.completed, isNull);
      messenger.setMockMethodCallHandler(
        _channel,
        (_) async => {'applicable': false},
      );
      expect(await readLegacyIosRescueCandidates(), isNull);
    },
  );

  test(
    'checks bridge consistency and never exposes native exception text',
    () async {
      for (final section in [
        _section('unavailable', [_article('41c0000000000001')]),
        _section('available', [
          _article('41c0000000000001'),
          _article('41c0000000000002'),
        ]),
        _section('available', [_article('bad precision')]),
      ]) {
        messenger.setMockMethodCallHandler(
          _channel,
          (_) async => {..._reply(), 'swiftDataArticles': section},
        );
        await expectLater(
          readLegacyIosRescueCandidates(),
          throwsA(
            isA<LegacyIosMigrationFailure>().having(
              (e) => e.code,
              'code',
              'legacy_snapshot_invalid',
            ),
          ),
        );
      }
      messenger.setMockMethodCallHandler(
        _channel,
        (_) async => throw PlatformException(
          code: 'private code',
          message: 'private article',
        ),
      );
      await expectLater(
        readLegacyIosRescueCandidates(),
        throwsA(
          isA<LegacyIosMigrationFailure>().having(
            (e) => e.code,
            'code',
            'legacy_read_failed',
          ),
        ),
      );
    },
  );

  test('candidate and receipt reads never write rescue history, even after auto-import', () async {
    final database = ArticleDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    expect(
      (await readLegacyIosRescueHistory(database)).state,
      RescueStartupState.pending,
    );
    await database.importLegacyIosData([], []);
    database.holdNormalWritesForLegacyMigration();
    messenger.setMockMethodCallHandler(_channel, (_) async => _reply());
    final source = (await readLegacyIosRescueCandidates())!
        .swiftDataArticles
        .candidates
        .single;
    expect(
      (await database.lookupRescueCandidate(source.identity)).state,
      RescueCandidateState.unknown,
    );
    final history = await readLegacyIosRescueHistory(database);
    expect(history.state, RescueStartupState.historyUnknown);
    expect(history.initial, isNull);
    expect(history.rescuedAgain, isFalse);
    expect(await database.listRescueRuns(), isEmpty);
    expect(await database.hasCompletedLegacyIosMigration(), isTrue);
  });
}
