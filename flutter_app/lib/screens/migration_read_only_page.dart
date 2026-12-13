import 'package:material_ui/material_ui.dart';

import '../export/article_files.dart';
import '../models/article_draft.dart';
import '../models/article_list_query.dart';
import '../models/article_template.dart';
import '../models/backup_data.dart';
import '../models/backup_manager.dart';
import '../storage/legacy_ios_migration.dart';
import 'article_preview_page.dart';
import 'content_page_frame.dart';
import 'migration_error_page.dart';

class MigrationReadOnlyPage extends StatefulWidget {
  const MigrationReadOnlyPage({
    super.key,
    required this.data,
    required this.diagnostic,
    required this.onRetry,
  });

  final BackupData data;
  final MigrationDiagnostic diagnostic;
  final VoidCallback onRetry;

  @override
  State<MigrationReadOnlyPage> createState() => _MigrationReadOnlyPageState();
}

class _MigrationReadOnlyPageState extends State<MigrationReadOnlyPage> {
  late final _active = widget.data.drafts
      .where((draft) => draft.status == DraftStatus.active)
      .toList();
  late final _trash =
      widget.data.drafts
          .where((draft) => draft.status == DraftStatus.trashed)
          .toList()
        ..sort((a, b) {
          final aTime = a.deletedAt?.microsecondsSinceEpoch;
          final bTime = b.deletedAt?.microsecondsSinceEpoch;
          final deletionOrder = switch ((aTime, bTime)) {
            (final int aTime, final int bTime) => bTime.compareTo(aTime),
            (null, int()) => 1,
            (int(), null) => -1,
            _ => 0,
          };
          if (deletionOrder != 0) return deletionOrder;
          final updateOrder = b.updatedAt.compareTo(a.updatedAt);
          return updateOrder == 0 ? a.id.compareTo(b.id) : updateOrder;
        });
  DraftSortOrder _sort = DraftSortOrder.updatedNewest;
  String _search = '';

  void _open(Widget page) {
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final drafts = sortArticleDrafts(
      filterArticleDrafts(_active, _search),
      _sort,
    );
    return ContentPageFrame(
      title: '閲覧専用モード',
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('データ移行が完了していないため、記事の作成・編集・削除はできません。'),
          const SizedBox(height: 8),
          const Text('現在のFlutter版のデータのみ表示しています。'),
          const SizedBox(height: 12),
          FilledButton(onPressed: widget.onRetry, child: const Text('移行を再試行')),
          TextButton(
            onPressed: () =>
                showMigrationDiagnostic(context, widget.diagnostic),
            child: const Text('エラーの詳細を確認する'),
          ),
          ContentCard(
            child: Column(
              children: [
                ListTile(
                  title: const Text('ゴミ箱'),
                  onTap: () => _open(_ReadOnlyTrashPage(drafts: _trash)),
                ),
                ListTile(
                  title: const Text('テンプレート'),
                  onTap: () => _open(
                    _ReadOnlyTemplatesPage(templates: widget.data.templates),
                  ),
                ),
                ListTile(
                  title: const Text('バックアップ'),
                  onTap: () => _open(_ReadOnlyBackupPage(data: widget.data)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            onChanged: (value) => setState(() => _search = value),
            decoration: const InputDecoration(
              labelText: '記事を検索',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<DraftSortOrder>(
            decoration: const InputDecoration(labelText: '並び順（この画面のみ）'),
            initialValue: _sort,
            isExpanded: true,
            items: [
              for (final order in DraftSortOrder.values)
                DropdownMenuItem(value: order, child: Text(order.label)),
            ],
            onChanged: (order) {
              if (order != null) setState(() => _sort = order);
            },
          ),
          const SizedBox(height: 16),
          if (_active.isEmpty)
            const Text('現在のFlutter版に通常記事はありません。移行前の旧データの有無はこの画面では確認できません。')
          else if (drafts.isEmpty)
            const Text('検索条件に一致する記事はありません。'),
          for (final draft in drafts) _ReadOnlyDraftTile(draft: draft),
        ],
      ),
    );
  }
}

class _ReadOnlyDraftTile extends StatelessWidget {
  const _ReadOnlyDraftTile({required this.draft});
  final ArticleDraft draft;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(draft.title.trim().isEmpty ? '無題の記事' : draft.title),
    subtitle: draft.status == DraftStatus.trashed
        ? Text(draft.articleType)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  Text(draft.articleType),
                  Text(formatArticleUpdatedAt(draft.updatedAt)),
                ],
              ),
              if (draft.tags.isNotEmpty)
                Text(
                  draft.tags.length == 1
                      ? draft.tags.first
                      : '${draft.tags.first} +${draft.tags.length - 1}件',
                ),
            ],
          ),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => _ReadOnlyArticlePage(draft: draft)),
    ),
  );
}

class _ReadOnlyArticlePage extends StatefulWidget {
  const _ReadOnlyArticlePage({required this.draft});
  final ArticleDraft draft;

  @override
  State<_ReadOnlyArticlePage> createState() => _ReadOnlyArticlePageState();
}

class _ReadOnlyArticlePageState extends State<_ReadOnlyArticlePage> {
  bool _exporting = false;

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      await exportMarkdownFile(context, widget.draft);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    return ContentPageFrame(
      title: '記事詳細',
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SelectableText(
            draft.title,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          SelectableText(draft.articleType),
          if (draft.tags.isNotEmpty)
            Wrap(
              spacing: 8,
              children: [for (final tag in draft.tags) Chip(label: Text(tag))],
            ),
          for (final question in draft.questions) ...[
            const Divider(),
            SelectableText(
              question,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            SelectableText(draft.answers[question] ?? ''),
          ],
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => ArticlePreviewPage(draft: draft),
              ),
            ),
            child: const Text('記事構成をプレビュー'),
          ),
          OutlinedButton(
            onPressed: _exporting ? null : _export,
            child: const Text('Markdownを書き出す'),
          ),
        ],
      ),
    );
  }
}

class _ReadOnlyTrashPage extends StatelessWidget {
  const _ReadOnlyTrashPage({required this.drafts});
  final List<ArticleDraft> drafts;

  @override
  Widget build(BuildContext context) => ContentPageFrame(
    title: 'ゴミ箱',
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (drafts.isEmpty) const Text('現在のFlutter版のゴミ箱に記事はありません。'),
        for (final draft in drafts) _ReadOnlyDraftTile(draft: draft),
      ],
    ),
  );
}

class _ReadOnlyTemplatesPage extends StatelessWidget {
  const _ReadOnlyTemplatesPage({required this.templates});
  final List<ArticleTemplate> templates;

  @override
  Widget build(BuildContext context) => ContentPageFrame(
    title: 'テンプレート',
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        for (final template in [
          ...ArticleTemplate.builtInTemplates,
          ...templates,
        ])
          ExpansionTile(
            title: Text(template.name),
            subtitle: Text(template.isBuiltIn ? '標準テンプレート' : 'カスタムテンプレート'),
            children: [
              for (final question in template.questions)
                ListTile(title: Text(question)),
            ],
          ),
      ],
    ),
  );
}

class _ReadOnlyBackupPage extends StatefulWidget {
  const _ReadOnlyBackupPage({required this.data});
  final BackupData data;

  @override
  State<_ReadOnlyBackupPage> createState() => _ReadOnlyBackupPageState();
}

class _ReadOnlyBackupPageState extends State<_ReadOnlyBackupPage> {
  bool _saving = false;

  Future<void> _export() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final day = now.toIso8601String().split('T').first;
      final bytes = BackupManager().encode(
        BackupData(
          schemaVersion: widget.data.schemaVersion,
          exportedAt: now,
          drafts: widget.data.drafts,
          templates: widget.data.templates,
        ),
      );
      if (await saveJsonBackup('kiji-sekkei-$day.json', bytes) && mounted) {
        _notify('バックアップを書き出しました。');
      }
    } catch (_) {
      if (mounted) _notify('バックアップを書き出せませんでした。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _notify(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) => ContentPageFrame(
    title: 'バックアップ',
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('このバックアップには、現在のFlutter版のデータのみが含まれます。移行前の旧データは含まれません。'),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _export,
          child: const Text('バックアップを書き出す'),
        ),
      ],
    ),
  );
}
