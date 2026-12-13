import 'dart:math' show min;

import 'article_draft.dart';

enum DraftSortOrder {
  updatedNewest('更新日（新しい順）'),
  updatedOldest('更新日（古い順）'),
  titleAscending('タイトル（昇順）'),
  titleDescending('タイトル（降順）');

  const DraftSortOrder(this.label);

  final String label;
}

List<ArticleDraft> sortArticleDrafts(
  List<ArticleDraft> drafts,
  DraftSortOrder sortOrder,
) {
  return List<ArticleDraft>.of(drafts)..sort((a, b) {
    final comparison = switch (sortOrder) {
      DraftSortOrder.updatedNewest => b.updatedAt.compareTo(a.updatedAt),
      DraftSortOrder.updatedOldest => a.updatedAt.compareTo(b.updatedAt),
      DraftSortOrder.titleAscending => a.title.toLowerCase().compareTo(
        b.title.toLowerCase(),
      ),
      DraftSortOrder.titleDescending => b.title.toLowerCase().compareTo(
        a.title.toLowerCase(),
      ),
    };
    return comparison != 0 ? comparison : a.id.compareTo(b.id);
  });
}

String _normalizeSearch(String text) {
  return String.fromCharCodes(
    text.runes.map((character) {
      if (character >= 0xff01 && character <= 0xff5e) {
        return character - 0xfee0; // Full-width ASCII.
      }
      if (character >= 0x3041 && character <= 0x3096) {
        return character + 0x60; // Hiragana to katakana.
      }
      return character == 0x3000 ? 0x20 : character;
    }),
  ).toLowerCase();
}

bool _containsSearchKeyword(String field, String keyword) {
  if (field.contains(keyword)) return true;

  final characters = keyword.runes.toList();
  if (characters.length < 3) return false;

  final allowedDistance = characters.length ~/ 3;
  final distances = List.generate(characters.length + 1, (index) => index);
  for (final targetCharacter in field.runes) {
    var diagonal = distances[0];
    for (var index = 1; index < distances.length; index++) {
      final previous = distances[index];
      final insertion = distances[index - 1] + 1;
      final deletion = previous + 1;
      final substitution =
          diagonal + (targetCharacter == characters[index - 1] ? 0 : 1);
      distances[index] = min(min(insertion, deletion), substitution);
      diagonal = previous;
    }
    if (distances.last <= allowedDistance) return true;
  }
  return false;
}

List<ArticleDraft> filterArticleDrafts(
  List<ArticleDraft> drafts,
  String search,
) {
  final query = _normalizeSearch(search).trim();
  if (query.isEmpty) return drafts;
  final keywords = query.split(RegExp(r'\s+'));
  return drafts.where((draft) {
    final fields = [
      draft.title,
      draft.articleType,
      ...draft.questions,
      ...draft.answers.values,
      ...draft.tags,
    ].map(_normalizeSearch).toList();
    return keywords.every(
      (word) => fields.any((field) => _containsSearchKeyword(field, word)),
    );
  }).toList();
}

String formatArticleUpdatedAt(DateTime updatedAt) {
  final local = updatedAt.toLocal();
  final date =
      '${local.year.toString().padLeft(4, '0')}/'
      '${local.month.toString().padLeft(2, '0')}/'
      '${local.day.toString().padLeft(2, '0')}';
  final time =
      '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
  return '$date $time';
}
