import 'package:material_ui/material_ui.dart';

import '../models/article_draft.dart';
import '../models/trash_retention.dart';
import '../storage/article_database.dart';
import 'content_page_frame.dart';

enum _TrashAction { restore, delete }

class TrashPage extends StatefulWidget {
  const TrashPage({super.key, required this.database});

  final ArticleDatabase database;

  @override
  State<TrashPage> createState() => _TrashPageState();
}

typedef _TrashContents = ({
  List<ArticleDraft>? drafts,
  TrashRetention retention,
  String? cleanupMessage,
});

class _TrashPageState extends State<TrashPage> {
  late Future<_TrashContents> _drafts = _loadDrafts(checkExpiry: true);
  bool _busy = false;
  String? _cleanupMessage;

  Future<_TrashContents> _loadDrafts({required bool checkExpiry}) async {
    final database = widget.database;
    var retention = TrashRetention(database.trashClock.now());
    if (checkExpiry && database.autoRemovesExpiredTrash) {
      try {
        final result = await database.removeExpiredTrash(refreshIfNewer: true);
        retention = result.retention;
        _cleanupMessage = null;
      } on TrashClockChanged {
        _cleanupMessage = TrashClockChanged.notice;
      } catch (_) {
        _cleanupMessage = '期限切れの記事を削除できませんでした。';
      }
    }
    List<ArticleDraft>? drafts;
    try {
      drafts = await database.listDrafts(DraftStatus.trashed);
    } catch (_) {
      // Return the read failure even if it happened before the next build.
    }
    return (
      drafts: drafts,
      retention: retention,
      cleanupMessage: _cleanupMessage,
    );
  }

  void _reload({bool checkExpiry = false}) {
    setState(() {
      _drafts = _loadDrafts(checkExpiry: checkExpiry);
    });
  }

  Future<void> _apply(_TrashAction action, ArticleDraft draft) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final int affected;
      switch (action) {
        case _TrashAction.restore:
          affected = await widget.database.restoreDraft(
            draft.id,
            expected: draft,
          );
        case _TrashAction.delete:
          final database = widget.database;
          final confirmation = database.beginTrashDeletion(draft);
          try {
            final prepared = await database.prepareTrashDeletion(confirmation);
            if (!mounted) return;
            if (!prepared) {
              affected = 0;
              break;
            }
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('記事を完全に削除しますか？'),
                content: Text('「${draft.title}」を削除すると復元できません。'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('キャンセル'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('完全に削除'),
                  ),
                ],
              ),
            );
            if (!mounted || confirmed != true) return;
            affected = await database.deleteConfirmedTrash(confirmation);
          } finally {
            database.endTrashDeletion(confirmation);
          }
      }
      if (!mounted) return;
      if (affected == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('記事の状態が変わったため、操作できませんでした。')),
        );
      }
      _reload();
    } catch (_) {
      if (!mounted) return;
      final message = switch (action) {
        _TrashAction.restore => '記事を復元できませんでした。',
        _TrashAction.delete => '記事を削除できませんでした。',
      };
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ContentPageFrame(
    title: 'ゴミ箱',
    body: FutureBuilder<_TrashContents>(
      future: _drafts,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final contents = snapshot.data;
        final drafts = contents?.drafts;
        if (contents == null || drafts == null) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('ゴミ箱を読み込めませんでした。'),
                if (contents?.cleanupMessage case final message?) Text(message),
                TextButton(
                  onPressed: () => _reload(checkExpiry: true),
                  child: const Text('再読み込み'),
                ),
              ],
            ),
          );
        }

        final autoRemoves = widget.database.autoRemovesExpiredTrash;
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      autoRemoves
                          ? 'ゴミ箱に移してから30日が経過した記事は、アプリの起動時またはゴミ箱を開いたときに完全に削除されます。'
                          : 'ゴミ箱の記事の自動削除は停止中です。',
                    ),
                    if (contents.cleanupMessage case final message?) ...[
                      const SizedBox(height: 8),
                      Text(
                        message,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => _reload(checkExpiry: true),
                        child: const Text('再読み込み'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (drafts.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Text('ゴミ箱は空です')),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                sliver: SliverList.separated(
                  itemCount: drafts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final draft = drafts[index];
                    return ContentCard(
                      child: ListTile(
                        leading: const Icon(Icons.article_outlined),
                        title: Text(draft.title),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(draft.articleType),
                            if (autoRemoves)
                              _deadlineText(
                                context,
                                contents.retention.remaining(draft.deletedAt),
                              ),
                          ],
                        ),
                        trailing: PopupMenuButton<_TrashAction>(
                          enabled: !_busy,
                          tooltip: 'ゴミ箱の記事の操作',
                          onSelected: (action) => _apply(action, draft),
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: _TrashAction.restore,
                              child: Text('復元'),
                            ),
                            PopupMenuItem(
                              value: _TrashAction.delete,
                              child: Text('完全に削除'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    ),
  );

  Widget _deadlineText(BuildContext context, Duration? remaining) {
    final theme = Theme.of(context);
    final urgent = remaining != null && remaining < const Duration(days: 1);
    final label = switch (remaining) {
      null => '削除期限を確認できません',
      Duration.zero => '削除期限を過ぎています',
      _ when urgent => '完全削除まで24時間未満',
      _ => '完全削除まであと${TrashRetention.roundedUpDays(remaining)}日',
    };
    return Text(
      label,
      style: theme.textTheme.bodySmall?.copyWith(
        color: urgent
            ? theme.colorScheme.error
            : theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
