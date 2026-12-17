import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import '../../models/prescription.dart';
import '../../providers/ai_settings_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/books_provider.dart';
import '../../providers/prescriber_provider.dart';
import '../../providers/zlibrary_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/ai/ai_settings.dart';
import '../../services/ai_service.dart';
import '../../widgets/app_toast.dart';
import '../book_detail/book_detail_args.dart';
import 'finder_journal.dart';
import 'widgets/finder_stack.dart';
import 'widgets/oracle_card.dart';
import 'widgets/prescriber_input_section.dart';
import 'widgets/prescriber_result_section.dart';

class PrescriberScreen extends ConsumerStatefulWidget {
  const PrescriberScreen({super.key});
  @override
  ConsumerState<PrescriberScreen> createState() => _PrescriberScreenState();
}

class _PrescriberScreenState extends ConsumerState<PrescriberScreen> {
  final _input = TextEditingController();
  final _deck = FinderDeck();
  late final FinderJournal _journal;
  late bool _ai;
  bool _opening = false, _saving = false;
  int? _count;
  ReadingTip? _selected;
  final _added = <int>{};
  bool get _zh => Localizations.localeOf(context).languageCode == 'zh';
  bool get _configured => ref.read(aiSettingsProvider)?.isComplete == true;
  PrescriberNotifier get _notifier => ref.read(prescriberProvider.notifier);

  @override
  void initState() {
    super.initState();
    _journal = FinderJournal(
      ref.read(authProvider).user?.id.toString() ?? 'guest',
    );
    _ai = _journal.aiFirst && _configured;
    _input.text = ref.read(prescriberProvider).question;
    _deal();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _warmCovers();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(const AssetImage(coastArt), context);
    precacheImage(const ResizeImage(AssetImage(cardArt), width: 640), context);
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<bool> _config({bool guide = false}) async {
    if (_opening) return false;
    _opening = true;
    try {
      final result = await Navigator.pushNamed(
        context,
        AppRoutes.aiConfig,
        arguments: guide,
      );
      if (!mounted || result != true || !_configured) return false;
      setState(() => _count = null);
      return true;
    } finally {
      _opening = false;
    }
  }

  Future<void> _swap() async {
    FocusScope.of(context).unfocus();
    if (!_ai && !_configured) {
      if (!await _config(guide: true) || !mounted) return;
    }
    setState(() => _ai = !_ai);
    _journal.aiFirst = _ai;
    _journal.save();
  }

  void _deal() {
    final recommended =
        ref.read(recommendedBooksProvider).valueOrNull ?? const <Book>[];
    final saved = ref.read(savedBooksProvider).valueOrNull ?? const <Book>[];
    _deck.deal(recommended, saved, _journal.draws);
  }

  void _redeal() {
    setState(() {
      _selected = null;
      _deal();
    });
    _warmCovers();
  }

  void _warmCovers() {
    for (final tip in {
      ..._deck.cards.take(4),
      ..._deck.cards.reversed.take(3),
    }) {
      final url = tip.matchedBook?.cover;
      if (url != null && url.isNotEmpty) {
        precacheImage(
          ResizeImage.resizeIfNeeded(
            512,
            null,
            CachedNetworkImageProvider(url),
          ),
          context,
          onError: (_, _) {
            debugPrint('[Finder] Cover unavailable, using typeset cover');
          },
        );
      }
    }
  }

  void _draw(int index) {
    final tip = _deck.draw(index);
    setState(() => _selected = tip);
    _journal.rememberDraw(tip);
  }

  Future<Book?> _resolve(ReadingTip tip) async {
    if (tip.matchedBook != null) return tip.matchedBook;
    try {
      final response = await ref
          .read(zlibraryApiProvider)
          .search(message: '${tip.bookName} ${tip.author}', limit: 8);
      if (!mounted) return null;
      for (final b in response.data ?? const <Book>[]) {
        if (b.title.trim() != tip.bookName.trim()) continue;
        if (tip.author.isNotEmpty && !(b.author ?? '').contains(tip.author)) {
          continue;
        }
        setState(() => tip.matchedBook = b);
        _journal.save();
        return b;
      }
    } on Exception catch (e) {
      debugPrint('[Finder] Catalog lookup failed: ${e.runtimeType}');
    }
    return null;
  }

  Future<void> _save() async {
    final tip = _selected;
    if (tip == null || _saving) return;
    setState(() => _saving = true);
    try {
      final book = await _resolve(tip);
      if (!mounted || tip != _selected) return;
      if (book == null) {
        AppToast.show(
          _zh
              ? '未找到相符的版本，请搜索后选择'
              : 'No exact match. Pick an edition in search.',
        );
        _search(tip);
        return;
      }
      if (_isSaved(book)) {
        AppToast.show(_zh ? '已在书架中' : 'Already on your shelf');
        return;
      }
      final ok = await ref
          .read(savedBooksProvider.notifier)
          .saveBook(book.id.toString());
      if (!mounted) return;
      if (ok) {
        ref.invalidate(isBookFavoritedProvider(book.id.toString()));
        setState(() => _added.add(book.id));
        AppToast.success(_zh ? '已加入书架' : 'Added to shelf');
      } else {
        AppToast.error(
          _zh
              ? '加入书架失败，请检查账号和网络'
              : 'Could not save. Check your account and connection.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool _isSaved(Book book) =>
      _added.contains(book.id) ||
      book.isUserSavedBook == true ||
      (ref.read(savedBooksProvider).valueOrNull?.any((b) => b.id == book.id) ??
          false);

  void _search(ReadingTip tip) =>
      Navigator.pushNamed(context, AppRoutes.search, arguments: tip.bookName);
  void _open(ReadingTip tip, String tag) {
    if (tip.isSearching) return;
    final b = tip.matchedBook;
    if (b == null) {
      _search(tip);
      return;
    }
    Navigator.pushNamed(
      context,
      AppRoutes.bookDetail,
      arguments: BookDetailArgs(book: b, heroTag: tag),
    );
  }

  Future<void> _openDraw() async {
    final tip = _selected;
    if (tip == null || _saving) return;
    if (tip.matchedBook == null) {
      setState(() => _saving = true);
      try {
        await _resolve(tip);
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }
    if (mounted &&
        _ai == false &&
        _selected == tip &&
        ModalRoute.of(context)?.isCurrent == true) {
      _open(tip, 'fate-cover');
    }
  }

  Future<void> _ask({String? adjustment}) async {
    final question = _input.text.trim();
    if (question.isEmpty) {
      AppToast.show(_zh ? '先说说你想读什么' : 'Describe what you want to read');
      return;
    }
    FocusScope.of(context).unfocus();
    if (!_configured && (!await _config(guide: true) || !mounted)) return;
    final previous = ref.read(prescriberProvider).result;
    final prompt = adjustment == null || previous == null
        ? question
        : '$question\n上一份书单：${previous.tips.map((t) => t.bookName).join('、')}。请结合补充要求推荐不同的书。';
    try {
      await _notifier.diagnose(
        input: prompt,
        inputType: 'free',
        question: question,
        tipCount: _count,
      );
    } on AiNotConfigured {
      if (mounted && await _config(guide: true) && mounted) {
        await _ask(adjustment: adjustment);
      }
    }
  }

  Future<void> _refine() async {
    final zh = _zh;
    String request = '';
    final value = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 22,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                zh ? '继续追问' : 'Refine recommendations',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextField(
                autofocus: true,
                onChanged: (v) => request = v,
                maxLength: 150,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: zh
                      ? '比如，更想读自然随笔'
                      : 'For example, more nature writing',
                ),
              ),
              FilledButton(
                onPressed: () {
                  if (request.trim().isNotEmpty) {
                    Navigator.pop(context, request.trim());
                  }
                },
                child: Text(zh ? '更新书单' : 'Update list'),
              ),
            ],
          ),
        ),
      ),
    );
    if (value == null || !mounted) return;
    _input.text = '${_input.text.trim()}\n$value';
    await _ask(adjustment: value);
  }

  Future<void> _history() async {
    final zh = _zh, ai = _ai;
    final rows = ai ? _journal.queries.length : _journal.draws.length;
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Text(
                ai
                    ? (zh ? '寻书记录' : 'Search history')
                    : (zh ? '抽书记录' : 'Draw history'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (rows == 0)
              Padding(
                padding: const EdgeInsets.all(22),
                child: Text(zh ? '还没有记录' : 'No history yet'),
              ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: rows,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final tip = ai ? null : _journal.draws[i];
                  final entry = ai ? _journal.queries[i] : null;
                  return ListTile(
                    onTap: () => Navigator.pop(context, i),
                    leading: tip == null
                        ? null
                        : FinderCover(tip: tip, width: 36),
                    title: Text(
                      tip?.bookName ?? entry!.question,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      tip?.author ??
                          entry!.bag.tips.map((t) => t.bookName).join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return;
    if (ai) {
      final entry = _journal.queries[selected];
      _input.text = entry.question;
      _notifier.restore(entry.question, entry.bag, entry.format);
    } else {
      setState(() => _selected = _journal.draws[selected]);
    }
  }

  Widget _finder(PrescriberState state, bool zh, int count) {
    switch (state.status) {
      case PrescriberStatus.done:
        return PrescriberResultSection(
          zh: zh,
          question: state.question,
          bag: state.result!,
          onRepeat: () => _ask(adjustment: ''),
          onEdit: _notifier.reset,
          onNew: () {
            _input.clear();
            _notifier.reset();
          },
          onRefine: _refine,
          onOpen: _open,
        );
      case PrescriberStatus.loading:
        return PrescriberLoading(zh: zh, onCancel: _notifier.reset);
      case PrescriberStatus.error:
      case PrescriberStatus.idle:
        return PrescriberInputSection(
          zh: zh,
          input: _input,
          count: count,
          format: state.preferredFormat,
          onCount: (n) => setState(() => _count = n),
          onFormat: _notifier.setFormat,
          onSubmit: _ask,
          error: state.errorMessage,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = _zh;
    final cs = Theme.of(context).colorScheme;
    final state = ref.watch(prescriberProvider);
    final config = ref.watch(aiSettingsProvider);
    final b = _selected?.matchedBook;
    ref.watch(savedBooksProvider);
    ref.listen(prescriberProvider, (old, next) {
      if (old?.status == PrescriberStatus.loading &&
          next.status == PrescriberStatus.done) {
        _journal.rememberList((
          question: next.question,
          format: next.preferredFormat,
          bag: next.result!,
        ));
      }
    });
    final hint = _ai
        ? (_selected == null
              ? (zh ? '凭直觉，抽一本书' : 'Pick a card')
              : (zh ? '抽到了《${_selected!.bookName}》' : _selected!.bookName))
        : config?.isComplete != true
        ? (zh ? '点此设置 API Key，开启寻书' : 'Set up your API key')
        : state.status == PrescriberStatus.loading
        ? (zh ? '正在为你选书…' : 'Finding books…')
        : state.result != null
        ? (zh
              ? '继续查看 ${state.result!.tips.length} 本推荐'
              : 'Continue with your list')
        : _input.text.trim().isNotEmpty
        ? (zh ? '继续编辑寻书要求' : 'Continue editing')
        : (zh ? '说说想法，定制一份书单' : 'Describe your ideal book');
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              cs.surface,
              Color.alphaBlend(cs.primary.withValues(alpha: .09), cs.surface),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 510),
              child: Column(
                children: [
                  SizedBox(
                    height: 56,
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left_rounded),
                          tooltip: MaterialLocalizations.of(
                            context,
                          ).backButtonTooltip,
                          onPressed: () => Navigator.maybePop(context),
                        ),
                        Expanded(
                          child: Text(
                            zh ? '寻书' : 'Find books',
                            style: TextStyle(
                              color: cs.onSurface,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: _history,
                          tooltip: zh ? '寻书记录' : 'History',
                          icon: const Icon(Icons.access_time_rounded),
                        ),
                        IconButton(
                          key: const Key('finderSettings'),
                          onPressed: () => _config(),
                          tooltip: zh
                              ? 'AI 寻书设置 · API Key'
                              : 'AI settings · API key',
                          icon: const Icon(Icons.settings_outlined),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 3, 12, 14),
                      child: FinderStack(
                        ai: _ai,
                        onSwap: _swap,
                        title: _ai
                            ? (zh ? '命运之书' : 'Book of Fate')
                            : (zh ? 'AI 寻书' : 'AI Finder'),
                        hint: hint,
                        oracle: OracleCard(
                          zh: zh,
                          selected: _selected,
                          count: _deck.cards.length,
                          onDraw: _draw,
                          onDeal: _redeal,
                          saved: b != null && _isSaved(b),
                          saving: _saving,
                          onSave: _save,
                          onOpen: _openDraw,
                        ),
                        finder: _finder(
                          state,
                          zh,
                          _count ?? config?.tipCount ?? defaultTipCount,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
