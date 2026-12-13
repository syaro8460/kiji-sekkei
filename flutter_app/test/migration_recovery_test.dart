import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_app/main.dart';
import 'package:flutter_app/models/article_draft.dart';
import 'package:flutter_app/models/article_template.dart';
import 'package:flutter_app/models/backup_manager.dart';
import 'package:flutter_app/screens/startup_screen.dart';
import 'package:flutter_app/storage/app_preferences.dart';
import 'package:flutter_app/storage/appearance_preferences.dart';
import 'package:flutter_app/storage/article_database.dart';
import 'package:flutter_app/storage/legacy_ios_migration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

const _migration = MethodChannel('kijisekkei/legacy_ios_migration');
const _versions = MethodChannel('kijisekkei/migration_diagnostics');
const _id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _other = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _third = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';

ArticleDraft _draft(String id, String title) => ArticleDraft(
  id: id,
  title: title,
  articleType: '日記',
  questions: ['質問'],
  answers: {'質問': '回答 📝'},
  tags: ['タグ'],
  updatedAt: DateTime.utc(2020, 1, 2, 0, 0, 0, 0, 123),
);

ArticleTemplate _template() =>
    ArticleTemplate(id: _third, name: '保存済みテンプレート', questions: ['テンプレート質問']);

Never _held([String code = 'legacy_source_ambiguous']) =>
    throw PlatformException(
      code: code,
      message: 'private title',
      details: {'path': '/private/article.json', 'id': _id},
    );

Map<String, Object?> _snapshot(ArticleDraft draft) => {
  'applicable': true,
  'version': 1,
  'outcome': 'ready',
  'drafts': [
    {
      ...draft.toJson(),
      'updatedAtMicros': draft.updatedAt.microsecondsSinceEpoch,
    },
  ],
  'templates': [],
};

class _SavePicker extends FilePickerPlatform {
  final files = <String, Uint8List>{};

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    Function(FilePickerStatus)? onFileSaving,
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    files[fileName] = bytes;
    return Uri.file('/tmp/export');
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _ios(WidgetTester tester, Future<Object?> Function(MethodCall) handler) {
  debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_migration, handler);
  messenger.setMockMethodCallHandler(
    _versions,
    (_) async => {'app': '1.1.0', 'os': '26.5'},
  );
  addTearDown(() {
    messenger.setMockMethodCallHandler(_migration, null);
    messenger.setMockMethodCallHandler(_versions, null);
  });
}

Future<void> _startHeld(
  WidgetTester tester,
  ArticleDatabase db, {
  AppPreferences? preferences,
}) async {
  await tester.pumpWidget(MyApp(database: db, preferences: preferences));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
  expect(find.text('データを引き継げませんでした'), findsOneWidget);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final previous = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = previous);
  });

  test('rejects application and raw SQL writes while held, including delayed and confirmed writes', () async {
    final db = ArticleDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.saveDraft(_draft(_id, '元の記事'));
    await db.saveDraft(_draft(_other, 'ゴミ箱'));
    await db.moveToTrash(_other, now: DateTime.utc(2020));
    await db.saveCustomTemplate(_template());
    final trash = (await db.listDrafts(DraftStatus.trashed)).single;
    final confirmation = db.beginTrashDeletion(trash);
    expect(await db.prepareTrashDeletion(confirmation), isTrue);
    final before = await db.exportBackup(now: DateTime.utc(2026));
    final access = db.holdNormalWritesForLegacyMigration();
    final preferences = AppPreferences()
      ..setWritePermission(() => access.permitsNormalWrites);
    final appearance = AppearancePreferences(preferences: preferences);
    final delayed = Completer<void>();
    final saveAfterDialog = delayed.future.then(
      (_) => db.saveDraft(_draft(_id, '遅延保存')),
    );
    final delayedExpectation = expectLater(saveAfterDialog, throwsStateError);
    delayed.complete();
    await delayedExpectation;
    for (final write in <Future<dynamic> Function()>[
      () => db.saveDraft(_draft(_id, '更新')),
      () => db.moveToTrash(_id),
      () => db.restoreDraft(_other),
      () => db.deletePermanently(_other),
      () => db.deleteConfirmedTrash(confirmation),
      () => db.saveCustomTemplate(_template()),
      () => db.deleteCustomTemplate(_third),
      () => db.reorderCustomTemplates([_third]),
      () => db.restoreBackup(before),
      () => db.importLegacyIosData([], []),
      () => db.customStatement('DELETE FROM drafts'),
      () => db.customSelect('DELETE FROM drafts RETURNING id').get(),
      () => db.batch((batch) => batch.deleteAll(db.drafts)),
      () => preferences.save(AppPreferences.draftSortOrderKey, 'updatedOldest'),
      () => appearance.save(AppearanceMode.dark),
      () => access.runMigration(() => db.saveDraft(_draft(_id, '通常保存'))),
    ]) {
      await expectLater(write(), throwsStateError);
    }
    expect(
      (await db.removeExpiredTrash(now: DateTime.utc(2026))).deletedCount,
      0,
    );
    expect(await db.exportBackup(now: DateTime.utc(2026)), before);
    expect(await db.hasCompletedLegacyIosMigration(), isFalse);
    expect(await preferences.load(AppPreferences.draftSortOrderKey), isNull);
    expect(await appearance.load(), AppearanceMode.system);
    await access.runMigration(
      () => db.importLegacyIosData([_draft(_third, '移行')], []),
    );
    expect(await db.hasCompletedLegacyIosMigration(), isTrue);
    await expectLater(db.saveDraft(_draft(_id, '未解除')), throwsStateError);
    access.allowNormalWrites();
    await db.saveDraft(_draft(_id, '解除後'));
    expect(
      (await db.listDrafts(DraftStatus.active)).map((draft) => draft.title),
      containsAll(['移行', '解除後']),
    );
  });

  test('a transaction with pending commit is rolled back when startup takes control', () async {
    final db = ArticleDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.saveDraft(_draft(_id, '保存済み'));
    final written = Completer<void>();
    final finish = Completer<void>();
    final transaction = db.transaction(() async {
      await db.saveDraft(_draft(_id, '未コミット'));
      written.complete();
      await finish.future;
    });
    final rejected = expectLater(transaction, throwsStateError);
    await written.future;
    db.holdNormalWritesForLegacyMigration();
    finish.complete();
    await rejected;
    expect((await db.listDrafts(DraftStatus.active)).single.title, '保存済み');
  });

  test(
    'queued preference writes recheck permissions after an asynchronous read',
    () async {
      final store = _DelayedPreferenceStore();
      final preferences = AppPreferences(store: store);
      var permitted = true;
      preferences.setWritePermission(() => permitted);
      final save = preferences.save(
        AppPreferences.draftSortOrderKey,
        'updatedOldest',
      );
      final rejected = expectLater(save, throwsStateError);
      await store.started.future;
      permitted = false;
      store.finish.complete();
      await rejected;
      expect(await preferences.load(AppPreferences.draftSortOrderKey), isNull);
    },
  );

  test(
    'a fresh database completes its existing schema setup while guarded',
    () async {
      final db = ArticleDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final access = db.holdNormalWritesForLegacyMigration();
      expect(await db.hasCompletedLegacyIosMigration(), isFalse);
      expect((await db.readBackupData()).drafts, isEmpty);
      await access.runMigration(() => db.importLegacyIosData([], []));
      expect(await db.hasCompletedLegacyIosMigration(), isTrue);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'shows error and safe diagnostics on a small scaled $brightness screen',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 410));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final dispatcher = tester.platformDispatcher;
        dispatcher.platformBrightnessTestValue = brightness;
        dispatcher.textScaleFactorTestValue = 1.7;
        addTearDown(dispatcher.clearPlatformBrightnessTestValue);
        addTearDown(dispatcher.clearTextScaleFactorTestValue);
        final db = ArticleDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        await tester.runAsync(db.hasCompletedLegacyIosMigration);
        _ios(tester, (_) async => _held());
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(
          _versions,
          (_) async => {'app': '1.1.0', 'os': '/private/article.json'},
        );
        addTearDown(() => messenger.setMockMethodCallHandler(_versions, null));
        final logged = <String>[];
        final previousDebugPrint = debugPrint;
        debugPrint = (message, {wrapWidth}) {
          if (message != null) logged.add(message);
        };
        addTearDown(() => debugPrint = previousDebugPrint);
        String? copied;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method != 'Clipboard.setData') return null;
          copied = (call.arguments as Map)['text'] as String;
          if (brightness == Brightness.dark) {
            throw PlatformException(code: 'failed', message: 'private title');
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );

        await _startHeld(tester, db);
        expect(find.text('以前のバージョンからのデータ移行を完了できませんでした。'), findsOneWidget);
        expect(
          find.text('移行処理による旧データの削除は行っていません。再試行するか、現在のデータを確認してください。'),
          findsOneWidget,
        );
        expect(find.text('新しい記事を作成'), findsNothing);
        await _tap(tester, find.text('エラーの詳細を確認する'));
        final details = tester
            .widget<SelectableText>(find.byType(SelectableText))
            .data!;
        expect(details, contains('legacy_source_ambiguous'));
        expect(details, contains('旧データの読み取り'));
        expect(details, contains('1.1.0'));
        expect(details, contains('OSバージョン：取得できません'));
        expect(details, isNot(contains('/private')));
        expect(details, isNot(contains('private title')));
        expect(details, isNot(contains(_id)));
        await _tap(tester, find.text('コピー'));
        expect(copied, details);
        expect(logged.join(), isNot(contains('private title')));
        expect(logged.join(), isNot(contains('/private/')));
        expect(logged.join(), isNot(contains(_id)));
        expect(
          find.text(
            brightness == Brightness.dark
                ? 'エラーの詳細をコピーできませんでした。'
                : 'エラーの詳細をコピーしました。',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  test(
    'unexpected diagnostic codes and versions cannot include arbitrary text',
    () {
      final diagnostic = MigrationDiagnostic.fromError(
        const LegacyIosMigrationFailure(
          LegacyIosMigrationStage.database,
          '/private/article.json',
        ),
      );
      final text = diagnostic.format((app: 'private title', os: _id));
      expect(text, contains('legacy_unknown_error'));
      expect(text, isNot(contains('/private')));
      expect(text, isNot(contains('private title')));
      expect(text, isNot(contains(_id)));
      expect(
        MigrationDiagnostic.fromError(StateError('body text')).code,
        'legacy_unknown_error',
      );
    },
  );

  testWidgets('keeps the error page when the current database cannot be read', (
    tester,
  ) async {
    final db = ArticleDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      await db.saveDraft(_draft(_id, '読み取れない記事'));
      await db.customStatement("UPDATE drafts SET answers = 'invalid JSON'");
    });
    _ios(tester, (_) async => _held());
    await _startHeld(tester, db);
    await _tap(tester, find.text('現在のデータを確認する'));
    expect(find.text('現在のFlutter版のデータを読み取れませんでした。'), findsOneWidget);
    expect(find.text('閲覧専用モード'), findsNothing);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, '現在のデータを確認する'),
          )
          .onPressed,
      isNull,
    );
    expect(await db.hasCompletedLegacyIosMigration(), isFalse);
  });

  testWidgets('empty viewer explains that older data has not been checked', (
    tester,
  ) async {
    final db = ArticleDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(db.hasCompletedLegacyIosMigration);
    _ios(tester, (_) async => _held());
    await _startHeld(tester, db);
    await _tap(tester, find.text('現在のデータを確認する'));
    expect(find.textContaining('移行前の旧データの有無'), findsOneWidget);
    expect(find.text('最初の記事を作成してみましょう。'), findsNothing);
    expect(await db.hasCompletedLegacyIosMigration(), isFalse);
  });

  testWidgets(
    'viewer searches, sorts, previews, and exports without modifying persisted data',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 950));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final db = ArticleDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final preferences = AppPreferences();
      final moment = DateTime.utc(2026);
      final before = (await tester.runAsync(() async {
        await db.saveDraft(_draft(_id, 'Zulu記事'));
        await db.saveDraft(_draft(_other, 'Alpha記事'));
        await db.saveDraft(_draft(_third, 'ゴミ箱の記事'));
        await db.moveToTrash(_third, now: DateTime.utc(2020));
        await db.saveCustomTemplate(_template());
        await preferences.save(
          AppPreferences.draftSortOrderKey,
          'updatedOldest',
        );
        await AppearancePreferences(preferences: preferences)
            .save(AppearanceMode.dark);
        return db.exportBackup(now: moment);
      }))!;
      final original = FilePickerPlatform.instance;
      final picker = _SavePicker();
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = original);
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      _ios(tester, (_) async => _held());
      await _startHeld(tester, db, preferences: preferences);
      await _tap(tester, find.text('現在のデータを確認する'));
      expect(find.text('閲覧専用モード'), findsOneWidget);
      expect(find.text('新しい記事を作成'), findsNothing);
      expect(find.text('設定'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Zulu記事')).dy,
        lessThan(tester.getTopLeft(find.text('Alpha記事')).dy),
      );
      await _tap(tester, find.text('更新日（新しい順）'));
      await _tap(tester, find.text('タイトル（昇順）').last);
      expect(
        tester.getTopLeft(find.text('Alpha記事')).dy,
        lessThan(tester.getTopLeft(find.text('Zulu記事')).dy),
      );
      await tester.enterText(find.byType(TextField), 'Zulu');
      await tester.pumpAndSettle();
      expect(find.text('Alpha記事'), findsNothing);

      await _tap(tester, find.text('Zulu記事'));
      expect(find.text('記事詳細'), findsOneWidget);
      expect(find.text('回答 📝'), findsOneWidget);
      expect(
        tester
            .widgetList<EditableText>(find.byType(EditableText))
            .every((field) => field.readOnly),
        isTrue,
      );
      await _tap(tester, find.text('Markdownを書き出す'));
      expect(
        utf8.decode(picker.files['kiji-Zulu記事.md']!),
        '# Zulu記事\n\n## 質問\n\n回答 📝\n\n',
      );
      await _tap(tester, find.text('記事構成をプレビュー'));
      await _tap(tester, find.text('記事構成をコピー'));
      expect(copied, contains('回答 📝'));
      await _tap(tester, find.byType(BackButton));
      await _tap(tester, find.byType(BackButton));

      await _tap(tester, find.text('ゴミ箱'));
      expect(find.text('ゴミ箱の記事'), findsOneWidget);
      expect(find.text('復元する'), findsNothing);
      expect(find.text('完全に削除'), findsNothing);
      await _tap(tester, find.text('ゴミ箱の記事'));
      expect(find.text('記事詳細'), findsOneWidget);
      await _tap(tester, find.byType(BackButton));
      await _tap(tester, find.byType(BackButton));
      await _tap(tester, find.text('テンプレート'));
      await _tap(tester, find.text('保存済みテンプレート'));
      expect(find.text('テンプレート質問'), findsOneWidget);
      expect(find.text('編集'), findsNothing);
      await _tap(tester, find.byType(BackButton));
      await _tap(tester, find.text('バックアップ'));
      expect(find.textContaining('移行前の旧データは含まれません。'), findsOneWidget);
      expect(find.text('バックアップを読み込む'), findsNothing);
      await _tap(tester, find.text('バックアップを書き出す'));
      final exported = BackupManager().decode(
        picker.files.entries
            .singleWhere((entry) => entry.key.endsWith('.json'))
            .value,
      );
      expect(exported.drafts.map((draft) => draft.id), [_id, _other, _third]);
      expect(exported.templates.single.id, _third);
      expect(await db.exportBackup(now: moment), before);
      final persisted = await db.readBackupData();
      expect(
        persisted.drafts.every(
          (draft) =>
              draft.updatedAt.microsecondsSinceEpoch ==
              DateTime.utc(2020, 1, 2, 0, 0, 0, 0, 123).microsecondsSinceEpoch,
        ),
        isTrue,
      );
      expect(
        persisted.drafts.singleWhere((draft) => draft.id == _third).deletedAt,
        DateTime.utc(2020),
      );
      expect(await db.hasCompletedLegacyIosMigration(), isFalse);
      expect(
        await preferences.load(AppPreferences.draftSortOrderKey),
        'updatedOldest',
      );
      expect(
        await AppearancePreferences(preferences: preferences).load(),
        AppearanceMode.dark,
      );
    },
  );

  testWidgets(
    'retry from viewer serializes requests, shows latest failure, then reloads normal data',
    (tester) async {
      final db = ArticleDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.runAsync(() => db.saveDraft(_draft(_id, '既存記事')));
      final second = Completer<Object?>();
      final third = Completer<Object?>();
      var reads = 0;
      _ios(
        tester,
        (_) async => switch (++reads) {
          1 => _held(),
          2 => second.future,
          3 => third.future,
          _ => throw StateError('unexpected duplicate migration'),
        },
      );
      await _startHeld(tester, db);
      await _tap(tester, find.text('現在のデータを確認する'));
      final retry = tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '移行を再試行'))
          .onPressed!;
      retry();
      retry();
      await tester.pump();
      expect(find.byType(StartupScreen), findsOneWidget);
      expect(reads, 2);
      second.completeError(PlatformException(code: 'legacy_store_read_failed'));
      await tester.pumpAndSettle();
      expect(find.text('データを引き継げませんでした'), findsOneWidget);
      expect(await db.hasCompletedLegacyIosMigration(), isFalse);
      await _tap(tester, find.text('エラーの詳細を確認する'));
      expect(
        find.textContaining('legacy_store_read_failed', findRichText: true),
        findsOneWidget,
      );
      await _tap(tester, find.text('閉じる'));
      await tester.tap(find.text('再試行'));
      await tester.pump();
      expect(reads, 3);
      third.complete(_snapshot(_draft(_other, '取り込んだ記事')));
      await tester.pumpAndSettle();
      expect(find.text('取り込んだ記事'), findsOneWidget);
      expect(find.text('既存記事'), findsOneWidget);
      expect(find.text('閲覧専用モード'), findsNothing);
      expect(find.byType(BackButton), findsNothing);
      expect(await db.hasCompletedLegacyIosMigration(), isTrue);
      await db.saveDraft(_draft(_id, '通常モードで保存'));
      expect(
        (await db.listDrafts(DraftStatus.active)).map((draft) => draft.title),
        contains('通常モードで保存'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(MyApp(database: db));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(reads, 3);
      expect(find.text('通常モードで保存'), findsOneWidget);
    },
  );
}

class _DelayedPreferenceStore extends InMemorySharedPreferencesStore {
  _DelayedPreferenceStore() : super.empty();
  final started = Completer<void>();
  final finish = Completer<void>();

  @override
  Future<Map<String, Object>> getAllWithParameters(
    GetAllParameters parameters,
  ) async {
    if (!started.isCompleted) {
      started.complete();
      await finish.future;
    }
    return super.getAllWithParameters(parameters);
  }
}
