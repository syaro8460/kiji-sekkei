import 'package:material_ui/material_ui.dart';

import '../models/article_draft.dart';
import '../models/article_template.dart';
import '../storage/article_database.dart';
import '../storage/legacy_ios_rescue.dart';
import '../storage/legacy_ios_rescue_assessment.dart';
import '../storage/rescue_history.dart';
import '../storage/legacy_ios_rescue_pending.dart';
import 'content_page_frame.dart';

/// The caller owns migration access and the app's startup state.
enum LegacyIosRescueExit { initialMigrationCompleted, returned }

class LegacyIosRescuePage extends StatefulWidget {
  const LegacyIosRescuePage({
    super.key,
    required this.database,
    required this.access,
    required this.initialMigration,
    this.verifyInitialCompletion,
    this.initialRecovery,
  });

  final ArticleDatabase database;
  final LegacyMigrationAccess access;
  final bool initialMigration;
  final LegacyIosRescueRecovery? initialRecovery;
  final Future<bool> Function(String runId)? verifyInitialCompletion;

  @override
  State<LegacyIosRescuePage> createState() => _LegacyIosRescuePageState();
}

enum _Phase { guide, loading, review, running, uncertain, result, unavailable }

class _LegacyIosRescuePageState extends State<LegacyIosRescuePage> {
  final _pending = LegacyIosRescuePending();
  final _choices = <RescueSelectionKey, RescueSelection>{};
  RescueExecutionPreview? _preview;
  RescueExecutionRequest? _request;
  RescueExecutionResult? _result;
  String? _pendingId;
  String? _notice;
  bool _receiptVerified = false;
  bool _confirming = false;
  bool _checkingRecovery = false;
  bool _endingPrevious = false;
  bool _canRetryRequest = false;
  bool _requestRegistered = false;
  _Phase _phase = _Phase.guide;

  bool get _supported => supportsLegacyIosRescue;
  bool get _working => _phase == _Phase.running || _checkingRecovery;
  bool get _canResume =>
      widget.initialMigration &&
      _result?.createdReceipt == true &&
      _receiptVerified;
  LegacyRescueAssessment get _assessment => _preview!.assessment;

  @override
  void initState() {
    super.initState();
    if (_supported) {
      final recovery = widget.initialRecovery;
      if (recovery == null) {
        _load(onlyPending: true);
      } else {
        _phase = _Phase.loading;
        _applyRecovery(recovery);
      }
    }
  }

  Iterable<List<RescueVariant<Object>>> get _groups sync* {
    for (final group in _assessment.articlesByOriginalId) {
      yield group.variants;
    }
    for (final template in _assessment.templates) {
      yield [
        [template],
      ];
    }
  }

  bool _recorded(RescueVariant<Object> variant) => variant.every(
    (row) =>
        !row.conflictingHistory &&
        (row.history == RescueHistoryMatch.rescued ||
            row.history == RescueHistoryMatch.targetMissing),
  );

  RescueSelectionKey _key(RescueVariant<Object> variant) =>
      rescueSelectionKey(variant.first.candidate.identity);

  bool _blocked(RescueVariant<Object> variant) =>
      variant.any((row) => row.blocksRescue);

  static const _reselectNotice =
      '前回の取り込みは完了していません。以前のデータをもう一度確認し、取り込む内容を選択してください。';

  Future<bool> _applyRecovery(LegacyIosRescueRecovery recovery) async {
    if (!mounted) return false;
    switch (recovery.status) {
      case LegacyIosRescueRecoveryStatus.ready:
      case LegacyIosRescueRecoveryStatus.reselect:
        _pendingId = null;
        _request = null;
        _result = null;
        _requestRegistered = false;
        _canRetryRequest = false;
        _preview = null;
        _choices.clear();
        if (recovery.status == LegacyIosRescueRecoveryStatus.ready) return true;
        setState(() {
          _notice = _reselectNotice;
          _phase = _Phase.guide;
        });
        return false;
      case LegacyIosRescueRecoveryStatus.result:
        _pendingId = recovery.result!.run!.id;
        await _showResult(recovery.result!);
        return false;
      case LegacyIosRescueRecoveryStatus.blocked:
        _showUncertain('前回の取り込み結果を確認できませんでした。もう一度確認してください。');
        return false;
    }
  }

  Future<void> _load({bool onlyPending = false, String? notice}) async {
    if (!_supported || !mounted || _checkingRecovery) return;
    setState(() {
      _checkingRecovery = true;
      _endingPrevious = false;
      _phase = _Phase.loading;
      _preview = null;
      _choices.clear();
      _notice = notice;
    });
    try {
      final recovery = await _pending.recover(
        widget.database,
        widget.access,
        onInvalidating: () {
          if (mounted) setState(() => _endingPrevious = true);
        },
      );
      if (!await _applyRecovery(recovery) || !mounted) return;
      setState(() => _checkingRecovery = false);
      if (onlyPending) {
        setState(() => _phase = _Phase.guide);
        return;
      }
      final preview = await widget.database.prepareLegacyIosRescue();
      if (!mounted) return;
      if (preview == null) {
        _showUnavailable('この端末では旧データの救出を利用できません。');
        return;
      }
      setState(() {
        _preview = preview;
        _phase = _Phase.review;
        for (final group in _groups) {
          if (group.length != 1 || _assessment.hasCorruptSource) continue;
          final variant = group.single;
          if (!_blocked(variant) &&
              variant.every((row) => !row.requiresExplicitSelection)) {
            _choices[_key(variant)] = RescueSelection.adopt;
          }
        }
      });
    } catch (_) {
      if (!mounted) return;
      if (_pendingId != null) {
        _showUncertain();
      } else {
        _showUnavailable('旧データまたは現在のデータを確認できませんでした。');
      }
    } finally {
      if (mounted && _checkingRecovery) {
        setState(() => _checkingRecovery = false);
      }
    }
  }

  void _showUnavailable(String message) => setState(() {
    _phase = _Phase.unavailable;
    _notice = message;
  });

  void _showUncertain([String? message]) {
    if (!mounted) return;
    setState(() {
      _phase = _Phase.uncertain;
      _notice = message ?? '救出結果をまだ確認できません。結果を確認してから操作を続けてください。';
    });
  }

  Future<bool> _lookup({bool showMissing = true}) async {
    final id = _pendingId;
    if (id == null) return false;
    try {
      final result = await widget.database.findLegacyIosRescueResult(id);
      if (!mounted) return false;
      if (result != null && result.run?.id == id) {
        await _showResult(result);
        return true;
      }
    } catch (_) {
      if (showMissing) _showUncertain();
      return false;
    }
    if (showMissing) _showUncertain();
    return false;
  }

  Future<void> _showResult(RescueExecutionResult result) async {
    if (result.run == null || result.run!.id != _pendingId) {
      _showUncertain();
      return;
    }
    var receipt = false;
    try {
      receipt = await widget.database.hasCompletedLegacyIosMigration();
    } catch (_) {
      // Leave the app held if the initial receipt cannot be verified.
    }
    if (!mounted) return;
    setState(() {
      _result = result;
      _receiptVerified = receipt;
      _phase = _Phase.result;
    });
  }

  Future<void> _submit(
    RescueExecutionRequest request, {
    required bool first,
  }) async {
    if (!mounted ||
        _working ||
        !_supported ||
        legacyIosRescueOperationInFlight) {
      return;
    }
    legacyIosRescueOperationInFlight = true;
    var ownsOperation = true;
    void releaseOperation() {
      if (ownsOperation) {
        ownsOperation = false;
        legacyIosRescueOperationInFlight = false;
      }
    }

    _canRetryRequest = false;
    setState(() => _phase = _Phase.running);
    try {
      final evidence = await _pending.inspect(widget.database);
      if (!mounted) return;
      final other = evidence.outstanding.attempt?.id;
      if (other != null && other != request.runId) {
        _pendingId = other;
        await _lookup();
        return;
      }
      if (evidence.markerReadFailed ||
          evidence.outstanding.status == RescueAttemptStatus.readFailed ||
          evidence.outstanding.status == RescueAttemptStatus.inconsistent) {
        _showUncertain();
        return;
      }
      if (first && evidence.markerId != null) {
        _pendingId = evidence.markerId;
        await _lookup();
        return;
      }
      _request = request;
      _pendingId = request.runId;
      if (!_requestRegistered) {
        final admission = await widget.database.registerRescueAttempt(
          widget.access,
          request.runId,
        );
        if (!mounted) return;
        if (admission.status != RescueAttemptStatus.registered) {
          _canRetryRequest = admission.status == RescueAttemptStatus.busy;
          if (_canRetryRequest) {
            _showUncertain('データを処理中です。少し待ってから結果を確認してください。');
          } else if (admission.status ==
              RescueAttemptStatus.registrationRejected) {
            _pendingId = null;
            _request = null;
            _showUnavailable('取り込みの準備を保存できませんでした。');
          } else {
            if (admission.status == RescueAttemptStatus.outstanding) {
              _pendingId = admission.attempt!.id;
            }
            await _lookup();
          }
          return;
        }
        _requestRegistered = true;
        try {
          await _pending.save(request.runId);
        } catch (_) {
          await _retireAfterMarkerFailure(request.runId);
          return;
        }
      } else if (evidence.markerId != request.runId) {
        _showUncertain();
        return;
      }
      if (!mounted) return;
      final result = await widget.database.executeLegacyIosRescue(
        widget.access,
        request,
      );
      if (!mounted) return;
      switch (result.status) {
        case RescueExecutionStatus.committed:
        case RescueExecutionStatus.replayed:
          await _showResult(result);
        case RescueExecutionStatus.busy:
          _canRetryRequest = true;
          if (!await _lookup(showMissing: false)) {
            _showUncertain('データを処理中です。少し待ってから結果を確認してください。');
          }
        case RescueExecutionStatus.rolledBack:
          _canRetryRequest = true;
          if (!await _lookup(showMissing: false)) {
            _showUncertain('取り込みを取り消しました。同じ内容で再試行できます。');
          }
        case RescueExecutionStatus.databaseFailure:
        case RescueExecutionStatus.accessUnavailable:
          await _lookup();
        case RescueExecutionStatus.reviewRequired:
        case RescueExecutionStatus.invalidSelection:
        case RescueExecutionStatus.confirmationRequired:
        case RescueExecutionStatus.alreadyRescued:
        case RescueExecutionStatus.sourceUnavailable:
        case RescueExecutionStatus.sourceCorrupt:
          final retired = await widget.database.invalidateRescueAttempt(
            widget.access,
            request.runId,
          );
          if (!mounted) return;
          if (retired.status != RescueAttemptStatus.invalidated) {
            await _lookup();
            return;
          }
          _request = null;
          await _clearPending();
          releaseOperation();
          await _load(notice: _rejectionMessage(result.status));
      }
    } catch (_) {
      _showUncertain();
    } finally {
      releaseOperation();
    }
  }

  Future<void> _retireAfterMarkerFailure(String id) async {
    final retired = await widget.database.invalidateRescueAttempt(
      widget.access,
      id,
    );
    if (retired.status != RescueAttemptStatus.invalidated) {
      if (mounted) await _lookup();
      return;
    }
    // The database retired this request. Clear only its own marker.
    final marker = await _pending.read();
    if (marker != null && marker != id) {
      _pendingId = marker;
      if (mounted) await _lookup();
      return;
    }
    await _clearPending();
    if (mounted) {
      _showUnavailable('取り込みを再確認するための情報を保存できませんでした。');
    }
  }

  Future<void> _clearPending() async {
    final id = _pendingId;
    if (id != null) await _pending.remove(id);
    _pendingId = null;
    _request = null;
    _requestRegistered = false;
  }

  Future<void> _closeResult() async {
    if (_working || legacyIosRescueOperationInFlight) return;
    // Serialize acknowledgement with submission, including on another route.
    legacyIosRescueOperationInFlight = true;
    setState(() => _phase = _Phase.running);
    final canResume = _canResume;
    try {
      if (canResume &&
          widget.verifyInitialCompletion != null &&
          !await widget.verifyInitialCompletion!(_result!.run!.id)) {
        _showUncertain('引き継ぎの完了状態を確認できませんでした。再試行してください。');
        return;
      }
      if (widget.initialMigration && !_receiptVerified) {
        // A later startup can recheck the receipt using the same saved ID.
        if (mounted) Navigator.pop(context, LegacyIosRescueExit.returned);
        return;
      }
      final acknowledgement = await widget.database.acknowledgeRescueAttempt(
        widget.access,
        _result!.run!.id,
      );
      if (acknowledgement.status != RescueAttemptStatus.acknowledged &&
          !(acknowledgement.status == RescueAttemptStatus.committed &&
              acknowledgement.attempt == null)) {
        _showUncertain('結果は記録されています。結果確認を再試行してください。');
        return;
      }
      await _pending.removeIfMatching(_result!.run!.id);
    } catch (_) {
      _showUncertain('結果は記録されています。結果確認を再試行してください。');
      return;
    } finally {
      legacyIosRescueOperationInFlight = false;
    }
    if (!mounted) return;
    if (widget.initialMigration && !canResume) {
      // In a mismatch, acknowledge the SQLite result first, then let the
      // still-held screen offer the earlier initial result using its marker.
      await _load(onlyPending: true);
      return;
    }
    Navigator.pop(
      context,
      canResume
          ? LegacyIosRescueExit.initialMigrationCompleted
          : LegacyIosRescueExit.returned,
    );
  }

  String _rejectionMessage(RescueExecutionStatus status) => switch (status) {
    RescueExecutionStatus.sourceUnavailable => '旧データを読み取れませんでした。再試行してください。',
    RescueExecutionStatus.sourceCorrupt => '旧データを安全に取り込める状態ではありません。',
    RescueExecutionStatus.alreadyRescued => '救出済みの候補が含まれていました。最新の状態を確認してください。',
    RescueExecutionStatus.confirmationRequired =>
      '必要な確認が完了していません。もう一度選択してください。',
    _ => 'データの状態や選択内容が変わりました。候補を確認し直してください。',
  };

  String? get _sourceProblem {
    if (_assessment.localReadUnavailable || _assessment.hasUnavailableSource) {
      return 'データを読み取れません。時間をおいて再試行してください。';
    }
    final source = _assessment.source;
    if (_assessment.hasFlutterReceipt == false &&
        _assessment.legacyFlagConflictsWithSources) {
      return '旧データの保存状況を確認できないため、初回の引き継ぎを保留しています。';
    }
    if ((source.swiftDataArticles.status == RescueReadStatus.corrupt &&
            source.userDefaultsArticles.status == RescueReadStatus.corrupt) ||
        (_assessment.hasCorruptSource && _groups.isEmpty)) {
      return '旧データの破損により、安全に取り込める状態を確認できません。';
    }
    return null;
  }

  Future<void> _confirm() async {
    final preview = _preview;
    if (preview == null ||
        _confirming ||
        _phase != _Phase.review ||
        _sourceProblem != null) {
      return;
    }
    final choices = Map<RescueSelectionKey, RescueSelection>.of(_choices);
    final dual = <String>{};
    final excluded = <String>[];
    var newArticles = 0;
    var newTemplates = 0;
    var reused = 0;
    var unknownHistory = false;
    for (final group in _groups) {
      final selected = <RescueVariant<Object>>[];
      for (final variant in group) {
        final choice = choices[_key(variant)];
        if (choice == RescueSelection.exclude) {
          final candidate = variant.first.candidate;
          final title = _title(candidate.registration);
          excluded.add(
            group.length > 1
                ? '$title（${_source(candidate.identity.source)}）'
                : title,
          );
        } else if (choice != null) {
          selected.add(variant);
          unknownHistory |= variant.any(
            (row) =>
                row.history == RescueHistoryMatch.unknown &&
                !row.canReuseOriginal,
          );
        }
      }
      if (selected.isEmpty) continue;
      final identity = selected.first.first.candidate.identity;
      if (selected.length > 1) dual.add(identity.originalId);
      // At most one variant in a group can reuse the matching existing row.
      final willReuse = selected.any(
        (variant) => variant.first.canReuseOriginal,
      );
      final newCount = selected.length - (willReuse ? 1 : 0);
      if (willReuse) reused++;
      if (identity.kind == RescueDataKind.article) {
        newArticles += newCount;
      } else {
        newTemplates += newCount;
      }
    }
    final allExcluded =
        excluded.isNotEmpty && newArticles + newTemplates + reused == 0;
    _confirming = true;
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(allExcluded ? '全件除外の確認' : '救出内容の最終確認'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('新規登録予定　記事 $newArticles 件、自作テンプレート $newTemplates 件'),
              Text('既存データの再利用予定　$reused 件'),
              if (excluded.isNotEmpty) ...[
                Text('明示的に除外　${excluded.length} 件'),
                for (final title in excluded) Text('・$title'),
              ],
              if (dual.isNotEmpty) const Text('選んだ両方の版を別々のデータとして取り込みます。'),
              if (unknownHistory)
                const Text('過去の取り込み状況を確認できなかった候補が含まれます。同じ内容がすでにある可能性があります。'),
              if (_assessment.hasCorruptSource)
                const Text('読み取れなかった旧データがあります。確認できた候補だけを対象にします。'),
              if (allExcluded)
                const Text('選んだ候補は取り込みません。旧データは残り、後から救出を検討できます。'),
              if (widget.initialMigration)
                const Text('引き継ぎが確定すると、次回から自動移行を繰り返さず通常利用へ進みます。'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('戻る'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(allExcluded ? '全件除外を確定する' : '確認して実行する'),
          ),
        ],
      ),
    );
    _confirming = false;
    if (!mounted ||
        approved != true ||
        _phase != _Phase.review ||
        !identical(preview, _preview)) {
      return;
    }
    final request = preview.createRequest(
      selections: choices,
      confirmedBothVersions: dual,
      confirmedCorruption: _assessment.hasCorruptSource,
      confirmedAllExcluded: allExcluded,
    );
    await _submit(request, first: true);
  }

  Future<void> _choose(
    RescueVariant<Object> variant,
    RescueSelection? choice,
  ) async {
    if (_phase != _Phase.review || _recorded(variant)) return;
    final key = _key(variant);
    if (choice == RescueSelection.adopt &&
        variant.any((row) => row.requiresExplicitSelection)) {
      final preview = _preview;
      final unknown = variant.any(
        (row) =>
            row.history == RescueHistoryMatch.unknown && !row.canReuseOriginal,
      );
      final approved = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('この候補を取り込む'),
          content: Text(
            unknown
                ? '過去に取り込んだか確認できません。同じ内容のデータがすでにある可能性があります。この候補を取り込みますか？'
                : '「${_title(variant.first.candidate.registration)}」を取り込みますか？',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('戻る'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('取り込む'),
            ),
          ],
        ),
      );
      if (!mounted || approved != true || !identical(preview, _preview)) return;
      choice = RescueSelection.adoptExplicitly;
    }
    setState(() {
      if (choice == null) {
        _choices.remove(key);
      } else {
        _choices[key] = choice;
      }
    });
  }

  Future<void> _checkPending() async {
    if (_working || legacyIosRescueOperationInFlight) return;
    if (_request == null || !_canRetryRequest) {
      await _load(onlyPending: true);
      return;
    }
    setState(() => _phase = _Phase.running);
    if (!await _lookup() && mounted && _phase == _Phase.running) {
      _showUncertain();
    }
  }

  String _status(RescueVariant<Object> variant) {
    final row = variant.first;
    final target = row.pastTarget;
    if (row.history == RescueHistoryMatch.targetMissing) {
      return '救出済み・現在は見つかりません';
    }
    if (row.history == RescueHistoryMatch.rescued) {
      return [
        '救出済み',
        if (target?.content != RescueContentMatch.exact) '現在の内容が異なります',
        if (target?.draftStatus == DraftStatus.trashed) 'ゴミ箱内',
      ].join('・');
    }
    if (_blocked(variant)) return '安全に取り込めないため選択できません';
    if (row.canReuseOriginal) return '同じ内容があるため、既存データを再利用します';
    if (row.history == RescueHistoryMatch.unknown) return '過去に取り込んだか確認できません';
    if (row.history == RescueHistoryMatch.excluded) return '以前に除外した候補';
    return '新規登録の候補';
  }

  Widget _choice(
    RescueVariant<Object> variant,
    String label,
    RescueSelection? choice,
  ) {
    final current = _choices[_key(variant)];
    final selected = choice == RescueSelection.adopt
        ? current == RescueSelection.adopt ||
              current == RescueSelection.adoptExplicitly
        : choice == current;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) {
        if (!selected) _choose(variant, choice);
      },
    );
  }

  Widget _candidate(RescueVariant<Object> variant, {required bool comparing}) {
    final candidate = variant.first.candidate;
    final item = candidate.registration;
    final enabled = _sourceProblem == null && !_blocked(variant);
    final heading = _title(item);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading, style: Theme.of(context).textTheme.titleMedium),
          if (comparing) Text(_source(candidate.identity.source)),
          if (item is ArticleDraft) ...[
            Text('更新日時　${_date(context, item.updatedAt)}'),
            if (item.status == DraftStatus.trashed)
              const Text('ゴミ箱内の記事です。新規登録後もゴミ箱に入ります。'),
          ],
          Text(_status(variant)),
          if (!comparing)
            TextButton(
              onPressed: () => _details([variant]),
              child: const Text('内容を確認'),
            ),
          if (enabled)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                _choice(variant, '取り込む', RescueSelection.adopt),
                _choice(variant, '除外する', RescueSelection.exclude),
                _choice(variant, '未判断', null),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _details(List<RescueVariant<Object>> group) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) => ContentPageFrame(
            title: group.length > 1 ? '内容の異なる版を比較' : '候補の内容',
            body: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (group.length > 1)
                  const Text('異なる版が見つかりました。日時の精度など、表示だけでは差が分かりにくい場合もあります。'),
                for (final variant in group)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: ContentCard(
                      child: _CandidateDetails(
                        variant.first.candidate,
                        showSource: group.length > 1,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

  Widget _review() {
    final groups = _groups.toList();
    final problem = _sourceProblem;
    final onlyRecorded =
        groups.isNotEmpty && groups.expand((group) => group).every(_recorded);
    final ready =
        problem == null &&
        !onlyRecorded &&
        (groups.isNotEmpty || widget.initialMigration) &&
        groups
            .expand((group) => group)
            .every(
              (variant) =>
                  _recorded(variant) || _choices.containsKey(_key(variant)),
            );
    final itemCount = groups.length + 2;
    return ContentPageFrame(
      title: '救出候補',
      bottomAction: FilledButton(
        onPressed: ready ? _confirm : null,
        child: const Text('最終確認へ'),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: itemCount,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_notice != null) Text(_notice!),
                if (problem != null) ...[
                  Semantics(liveRegion: true, child: Text(problem)),
                  OutlinedButton(
                    onPressed: () => _load(),
                    child: const Text('再試行'),
                  ),
                ] else if (groups.isEmpty)
                  const Text('確認できた旧データは0件です。')
                else if (onlyRecorded)
                  const Text('すべての候補に救出記録があります。')
                else ...[
                  if (_assessment.hasCorruptSource)
                    const Text('一部の旧データを読み取れませんでした。確認できた項目だけが救出候補です。'),
                  const Text('各候補を取り込むか、除外するかを選んでください。'),
                ],
              ],
            );
          }
          if (index == itemCount - 1) {
            return ready || groups.isEmpty || onlyRecorded || problem != null
                ? const SizedBox.shrink()
                : const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('未判断の候補が残っている間は最終確認に進めません。'),
                  );
          }
          final group = groups[index - 1];
          final isTemplate =
              group.first.first.candidate.registration is ArticleTemplate;
          final firstOfSection =
              index == 1 ||
              (isTemplate &&
                  groups[index - 2].first.first.candidate.registration
                      is ArticleDraft);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (firstOfSection)
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Semantics(
                    header: true,
                    child: Text(isTemplate ? '自作テンプレート' : '記事'),
                  ),
                ),
              ContentCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (group.length > 1)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: OutlinedButton(
                          onPressed: () => _details(group),
                          child: const Text('内容の異なる版を比較'),
                        ),
                      ),
                    for (var i = 0; i < group.length; i++) ...[
                      if (i > 0) const Divider(),
                      _candidate(group[i], comparing: group.length > 1),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _summary(RescueExecutionResult result) {
    final completion = result.run!.completion;
    final exclusions = {
      for (final row in result.entries)
        if (row.disposition == RescueDisposition.excluded)
          (row.dataKind, row.originalId, row.fingerprintVersion, row.digest),
    }.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (result.status == RescueExecutionStatus.replayed)
          const Text('記録済みの結果を表示しています。'),
        Text(switch (completion) {
          RescueCompletion.empty => '確認できた旧データは0件でした。',
          RescueCompletion.allExcluded => '全件を明示的に除外しました。',
          RescueCompletion.partial || RescueCompletion.partialWithExclusions =>
            '確認できた範囲の救出結果を記録しました。読み取れなかった旧データがあります。',
          _ => '選択した救出内容を記録しました。',
        }),
        Text(
          '新規登録　記事 ${result.inserted(RescueDataKind.article)} 件、自作テンプレート ${result.inserted(RescueDataKind.template)} 件',
        ),
        Text(
          '既存データの再利用　記事 ${result.reused(RescueDataKind.article)} 件、自作テンプレート ${result.reused(RescueDataKind.template)} 件',
        ),
        if (exclusions > 0) Text('明示的に除外　$exclusions 件'),
        if (widget.initialMigration && !_receiptVerified)
          const Text('初回の引き継ぎ完了は確認できていません。移行保留画面に戻ります。'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_supported) {
      return const ContentPageFrame(
        title: '旧データの救出',
        body: Padding(
          padding: EdgeInsets.all(20),
          child: Text('この端末では旧データの救出を利用できません。'),
        ),
      );
    }
    if (_phase == _Phase.review) return _review();
    final result = _result;
    final title = _phase == _Phase.result ? '救出結果' : '旧データの救出';
    return PopScope(
      canPop: !_working,
      child: ContentPageFrame(
        title: title,
        showBackButton: !_working,
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_phase == _Phase.guide) ...[
              if (_notice != null)
                Semantics(liveRegion: true, child: Text(_notice!)),
              const Text('以前のバージョンで保存した記事や自作テンプレートを確認し、必要なデータを取り込めます。'),
              const Text(
                '現在のデータはそのまま残ります。内容の異なる版は自分で選べます。旧データの状態によっては、取り込めない場合があります。',
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => _load(),
                child: const Text('旧データを確認する'),
              ),
            ],
            if (_phase == _Phase.loading || _working) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  _checkingRecovery
                      ? _endingPrevious
                            ? '前回の取り込み処理を終了しています。'
                            : '前回の取り込み結果を確認しています。'
                      : _working
                      ? '救出処理を確認しています…'
                      : '旧データを読み込んでいます…',
                ),
              ),
              const LinearProgressIndicator(),
            ],
            if (_phase == _Phase.unavailable || _phase == _Phase.uncertain) ...[
              Semantics(liveRegion: true, child: Text(_notice!)),
              const SizedBox(height: 12),
              if (_phase == _Phase.unavailable)
                OutlinedButton(
                  onPressed: () => _load(),
                  child: const Text('再試行'),
                )
              else ...[
                FilledButton(
                  onPressed: _checkPending,
                  child: const Text('結果を確認する'),
                ),
                if (_canRetryRequest && _request != null)
                  OutlinedButton(
                    onPressed: () => _submit(_request!, first: false),
                    child: const Text('同じ内容で再試行'),
                  ),
              ],
            ],
            if (_phase == _Phase.result && result != null) ...[
              _summary(result),
              const SizedBox(height: 16),
              if (widget.initialMigration && !_receiptVerified)
                OutlinedButton(
                  onPressed: _checkPending,
                  child: const Text('完了状態を確認し直す'),
                ),
              FilledButton(
                onPressed: _closeResult,
                child: Text(
                  _canResume
                      ? '通常利用へ進む'
                      : widget.initialMigration && !_receiptVerified
                      ? '移行保留に戻る'
                      : '閉じる',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _title(Object item) {
  final title = switch (item) {
    ArticleDraft() => item.title,
    ArticleTemplate() => item.name,
    _ => '',
  };
  return title.isEmpty ? '（名前なし）' : title;
}

String _source(RescueSource source) => switch (source) {
  RescueSource.swiftData => '旧アプリの記事ストア',
  RescueSource.userDefaults => '以前の保存データ',
};

String _date(BuildContext context, DateTime date) {
  final local = date.toLocal();
  final format = MaterialLocalizations.of(context);
  return '${format.formatMediumDate(local)} ${local.toIso8601String().split('T').last}';
}

class _CandidateDetails extends StatelessWidget {
  const _CandidateDetails(this.candidate, {required this.showSource});

  final LegacyRescueCandidate<Object> candidate;
  final bool showSource;

  Widget _field(String label, String? value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: SelectableText(
      '$label\n${value == null
          ? '記録なし'
          : value.isEmpty
          ? '（空欄）'
          : value}',
    ),
  );

  @override
  Widget build(BuildContext context) {
    final item = candidate.registration;
    final fields = candidate.comparison;
    final questions = fields['questions'] is List
        ? switch (item) {
            ArticleDraft() => item.questions,
            ArticleTemplate() => item.questions,
            _ => null,
          }
        : null;
    final answers = item is ArticleDraft && fields['answers'] is Map
        ? item.answers
        : null;
    final questionKeys = questions?.toSet() ?? {};
    final tags = item is ArticleDraft && fields['tags'] is List
        ? item.tags
        : null;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_title(item), style: Theme.of(context).textTheme.titleMedium),
          if (showSource) Text(_source(candidate.identity.source)),
          if (item is ArticleDraft) ...[
            _field('記事の種類', item.articleType),
            _field('更新日時', _date(context, item.updatedAt)),
            _field(
              '保存状態',
              fields['status'] == null
                  ? null
                  : item.status == DraftStatus.trashed
                  ? 'ゴミ箱'
                  : '通常',
            ),
            if (item.deletedAt case final date?)
              _field('削除日時', _date(context, date)),
            _field('タグ', tags?.join('\n')),
          ],
          if (item is ArticleTemplate) _field('アイコン名', item.iconName),
          if (questions == null || questions.isEmpty)
            _field('質問', questions == null ? null : ''),
          if (questions != null)
            for (final (index, question) in questions.indexed) ...[
              _field('質問 ${index + 1}', question),
              if (item is ArticleDraft) _field('回答', answers?[question]),
            ],
          if (answers != null)
            for (final answer in answers.entries)
              if (!questionKeys.contains(answer.key))
                _field('回答　${answer.key}', answer.value),
        ],
      ),
    );
  }
}
