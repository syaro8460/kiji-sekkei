import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../models/article_draft.dart';
import 'markdown_exporter.dart';

Future<void> exportMarkdownFile(
  BuildContext context,
  ArticleDraft draft,
) async {
  try {
    final safeTitle = draft.title.replaceAll(
      RegExp(r'[<>:"/\\|?*\x00-\x1F]'),
      '_',
    );
    final shortTitle = String.fromCharCodes(safeTitle.trim().runes.take(40));
    final filename = shortTitle.isEmpty ? 'kiji.md' : 'kiji-$shortTitle.md';
    final saved = await FilePicker.saveFile(
      fileName: filename,
      mimeType: 'text/markdown',
      bytes: utf8.encode(exportMarkdown(draft)),
    );
    if (!context.mounted || (!kIsWeb && saved == null)) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(kIsWeb ? '記事ファイルのダウンロードを開始しました。' : '記事を書き出しました。')),
    );
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('記事を書き出せませんでした。')));
  }
}

Future<bool> saveJsonBackup(String filename, Uint8List bytes) async {
  final saved = await FilePicker.saveFile(
    fileName: filename,
    mimeType: 'application/json',
    bytes: bytes,
  );
  return kIsWeb || saved != null;
}
