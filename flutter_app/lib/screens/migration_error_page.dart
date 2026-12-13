import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../storage/legacy_ios_migration.dart';
import 'content_page_frame.dart';

class MigrationErrorPage extends StatelessWidget {
  const MigrationErrorPage({
    super.key,
    required this.diagnostic,
    required this.onRetry,
    required this.onReadOnly,
    this.onRescue,
    required this.checkingData,
    required this.dataUnavailable,
  });

  final MigrationDiagnostic diagnostic;
  final VoidCallback? onRetry;
  final VoidCallback? onReadOnly;
  final VoidCallback? onRescue;
  final bool checkingData;
  final bool dataUnavailable;

  @override
  Widget build(BuildContext context) => ContentPageFrame(
    title: 'データ移行',
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'データを引き継げませんでした',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          const Text('以前のバージョンからのデータ移行を完了できませんでした。'),
          const SizedBox(height: 8),
          const Text('移行処理による旧データの削除は行っていません。再試行するか、現在のデータを確認してください。'),
          const SizedBox(height: 24),
          FilledButton(onPressed: onRetry, child: const Text('再試行')),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: onReadOnly,
            child: const Text('現在のデータを確認する'),
          ),
          if (onRescue != null)
            OutlinedButton(
              onPressed: onRescue,
              child: const Text('以前のデータを取り込む'),
            ),
          if (checkingData) const LinearProgressIndicator(),
          if (dataUnavailable)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('現在のFlutter版のデータを読み取れませんでした。'),
            ),
          TextButton(
            onPressed: () => showMigrationDiagnostic(context, diagnostic),
            child: const Text('エラーの詳細を確認する'),
          ),
        ],
      ),
    ),
  );
}

Future<void> showMigrationDiagnostic(
  BuildContext context,
  MigrationDiagnostic diagnostic,
) {
  final versions = readMigrationVersions();
  return showDialog<void>(
    context: context,
    builder: (context) => FutureBuilder<({String app, String os})>(
      future: versions,
      builder: (context, snapshot) {
        final details = diagnostic.format(snapshot.data ?? (app: '', os: ''));
        return AlertDialog(
          title: const Text('エラーの詳細'),
          content: SingleChildScrollView(child: SelectableText(details)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('閉じる'),
            ),
            TextButton(
              onPressed: snapshot.connectionState != ConnectionState.done
                  ? null
                  : () => _copyDiagnostic(context, details),
              child: const Text('コピー'),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> _copyDiagnostic(BuildContext context, String details) async {
  var success = false;
  try {
    await Clipboard.setData(ClipboardData(text: details));
    success = true;
  } catch (_) {
    // Platform exception messages are not diagnostic content.
  }
  if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) return;
  final messenger = ScaffoldMessenger.of(context);
  Navigator.pop(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(success ? 'エラーの詳細をコピーしました。' : 'エラーの詳細をコピーできませんでした。'),
      ),
    );
}
