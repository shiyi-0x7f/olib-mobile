import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/weread_provider.dart';
import '../../services/weread/weread_mobile_client.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/library_panorama.dart';
import 'weread_mobile_hub_screen.dart';
import 'widgets/ask_book_intro.dart';
import 'widgets/weread_answer_text.dart';
import 'widgets/weread_book_cover.dart';
import 'widgets/weread_markdown_answer.dart';

class WereadAskBookScreen extends ConsumerStatefulWidget {
  final String bookId;
  final String title;
  final String? author;
  final String? cover;

  const WereadAskBookScreen({
    super.key,
    required this.bookId,
    required this.title,
    this.author,
    this.cover,
  });

  @override
  ConsumerState<WereadAskBookScreen> createState() =>
      _WereadAskBookScreenState();
}

// 只在本次打开页面期间保留，问答之间不传递上下文。
class _Question {
  _Question(this.text);
  final String text;
  String answer = '';
  String? error;
  bool stopped = false;
}

class _WereadAskBookScreenState extends ConsumerState<WereadAskBookScreen> {
  final _question = TextEditingController();
  final _history = <_Question>[];
  _Question? _current;
  CancelToken? _cancel;
  final _suggestionToken = CancelToken();
  late final _suggestions = _loadSuggestions();

  Future<List<String>> _loadSuggestions() async {
    try {
      return await ref
          .read(wereadMobileClientProvider)
          .suggestions(widget.bookId, cancelToken: _suggestionToken);
    } catch (error) {
      if (!_suggestionToken.isCancelled) {
        debugPrint('WeRead suggestions unavailable: ${error.runtimeType}');
      }
      return const [];
    }
  }

  @override
  void dispose() {
    _suggestionToken.cancel();
    _cancel?.cancel();
    _question.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const WereadMobileHubScreen()),
    );
    if (mounted) await ref.read(wereadConnectionProvider.notifier).refresh();
  }

  void _stop() {
    final token = _cancel;
    if (token == null) return;
    token.cancel();
    setState(() {
      _current!.stopped = true;
      _cancel = null;
    });
  }

  void _back() {
    FocusScope.of(context).unfocus();
    _stop();
    setState(() => _current = null);
  }

  Future<void> _ask({String? prompt, _Question? retry}) async {
    final query = (retry?.text ?? prompt ?? _question.text).trim();
    if (query.isEmpty || query.length > 1000 || _cancel != null) return;
    final t = AppLocalizations.of(context);
    FocusScope.of(context).unfocus();
    if (prompt == null && retry == null) _question.clear();
    final entry = retry ?? _Question(query);
    final token = CancelToken();
    setState(() {
      _cancel = token;
      _current = entry;
      if (retry == null) _history.insert(0, entry);
      entry.stopped = false;
      entry.error = null;
    });
    bool active() => mounted && identical(_cancel, token);
    try {
      final response = await ref
          .read(wereadMobileClientProvider)
          .askBook(
            widget.bookId,
            query,
            cancelToken: token,
            onProgress: (text) {
              if (!active()) return;
              final answer = wereadAnswerText(text, streaming: true);
              if (answer.isNotEmpty && answer != entry.answer) {
                setState(() => entry.answer = answer);
              }
            },
          );
      if (!active()) return;
      final answer = wereadAnswerText(response);
      if (answer.trim().isEmpty) {
        entry.error = t.get('weread_ask_failed');
      } else {
        entry.answer = answer;
      }
    } catch (error) {
      if (!active()) return;
      entry.error = error is WereadMobileException
          ? error.message
          : t.get('weread_ask_failed');
      debugPrint('WeRead answer failed: ${error.runtimeType}');
    } finally {
      if (active()) setState(() => _cancel = null);
    }
  }

  Future<void> _copyAnswer(String answer) async {
    try {
      await Clipboard.setData(ClipboardData(text: answer));
      if (!mounted) return;
      AppToast.success(AppLocalizations.of(context).get('weread_ask_copied'));
    } catch (error) {
      debugPrint('Could not copy WeRead AI answer: ${error.runtimeType}');
      if (!mounted) return;
      AppToast.error(
        AppLocalizations.of(context).get('weread_ask_copy_failed'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final connection = ref.watch(wereadConnectionProvider);
    final connected = connection.valueOrNull == true;
    final entry = _current;
    final compact =
        entry != null || MediaQuery.viewInsetsOf(context).bottom > 0;
    final paper = LibraryPanorama.paper(context);
    final ink = LibraryPanorama.ink(context);
    return PopScope(
      canPop: entry == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _current != null) _back();
      },
      child: Scaffold(
        backgroundColor: paper,
        appBar: AppBar(
          centerTitle: true,
          backgroundColor: paper,
          foregroundColor: ink,
          titleTextStyle: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: ink,
            fontWeight: FontWeight.w600,
            fontSize: compact ? 16 : 18,
          ),
          scrolledUnderElevation: 0,
          leading: entry == null ? null : BackButton(onPressed: _back),
          title: compact
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: WereadBookCover(
                        imageUrl: widget.cover,
                        title: widget.title,
                        author: widget.author,
                        width: 23,
                        height: 33,
                        radius: 3,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        widget.title,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                  ],
                )
              : Text(
                  t.get('weread_ask_title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
          actions: [
            if (entry != null && entry.answer.isNotEmpty)
              IconButton(
                tooltip: t.get('weread_ask_copy_answer'),
                icon: const Icon(Icons.copy_rounded, size: 20),
                onPressed: () => _copyAnswer(entry.answer),
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: entry == null
                    ? _home(t, connection, compact)
                    : _answer(t, entry),
              ),
              if (connected || entry != null) _composer(t),
            ],
          ),
        ),
      ),
    );
  }

  Widget _home(AppLocalizations t, AsyncValue<bool> connection, bool compact) {
    final cs = Theme.of(context).colorScheme;
    final connected = connection.valueOrNull == true;
    return ListView(
      key: const PageStorageKey('book-questions'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.zero,
      children: [
        if (!compact)
          AskBookIntro(
            title: widget.title,
            author: widget.author,
            cover: widget.cover,
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(24, compact ? 6 : 28, 24, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (connected) ...[
                if (_history.isNotEmpty) ...[
                  Text(
                    t.get('weread_ask_recent'),
                    style: TextStyle(
                      color: LibraryPanorama.ink(context),
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final item in _history)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      minLeadingWidth: 22,
                      leading: Icon(
                        Icons.history_rounded,
                        size: 20,
                        color: cs.onSurfaceVariant,
                      ),
                      title: Text(
                        item.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () {
                        FocusScope.of(context).unfocus();
                        setState(() => _current = item);
                      },
                    ),
                  const SizedBox(height: 12),
                ],
                AskBookPrompts(
                  suggestions: _suggestions,
                  onAsk: (text) => _ask(prompt: text),
                ),
              ] else if (connection.isLoading)
                const LinearProgressIndicator()
              else ...[
                Text(
                  t.get(
                    connection.hasError
                        ? 'weread_ask_connection_failed'
                        : 'weread_ask_connect_hint',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.onSurfaceVariant, height: 1.65),
                ),
                const SizedBox(height: 18),
                Center(
                  child: FilledButton(
                    onPressed: connection.hasError
                        ? () => ref
                              .read(wereadConnectionProvider.notifier)
                              .refresh()
                        : _connect,
                    child: Text(
                      t.get(
                        connection.hasError
                            ? 'retry'
                            : 'weread_not_configured_title',
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _answer(AppLocalizations t, _Question item) {
    final cs = Theme.of(context).colorScheme;
    final writing = _cancel != null;
    return ListView(
      key: ObjectKey(item),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
      children: [
        SelectableText(
          item.text,
          style: LibraryPanorama.titleStyle(
            context,
          ).copyWith(fontSize: 22, height: 1.5),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            if (writing)
              const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(Icons.auto_stories_outlined, size: 19, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t.get(writing ? 'weread_ask_writing' : 'weread_ask_answer'),
                style: TextStyle(
                  color: cs.primary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (item.answer.isNotEmpty) WereadMarkdownAnswer(markdown: item.answer),
        if (item.stopped || item.error != null)
          Row(
            children: [
              Expanded(
                child: Text(
                  item.error ?? t.get('weread_ask_stopped'),
                  style: TextStyle(
                    color: item.error == null ? cs.onSurfaceVariant : cs.error,
                  ),
                ),
              ),
              TextButton(
                onPressed: writing ? null : () => _ask(retry: item),
                child: Text(t.get('retry')),
              ),
            ],
          ),
        if (!writing)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _back,
              icon: const Icon(Icons.format_list_bulleted_rounded, size: 19),
              label: Text(t.get('weread_ask_back')),
            ),
          ),
      ],
    );
  }

  Widget _composer(AppLocalizations t) {
    final cs = Theme.of(context).colorScheme;
    final writing = _cancel != null;
    // Scaffold 会从 body 的 MediaQuery 中扣掉键盘高度。
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final available = MediaQuery.sizeOf(context).height - keyboard;
    return ValueListenableBuilder(
      valueListenable: _question,
      builder: (context, value, _) {
        final long = value.text.trim().length > 1000;
        final enabled = !long && value.text.trim().isNotEmpty;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: cs.surface,
                  border: Border.all(color: cs.primary.withValues(alpha: .14)),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: cs.shadow.withValues(alpha: .055),
                      blurRadius: 18,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(17, 7, 7, 7),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _question,
                          minLines: 1,
                          maxLines: available < 360
                              ? 1
                              : (available < 600 ? 2 : 4),
                          maxLength: 1000,
                          decoration: InputDecoration(
                            counterText: '',
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                            hintText: t.get('weread_ask_placeholder'),
                            hintMaxLines: 1,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (writing)
                        IconButton.filled(
                          onPressed: _stop,
                          tooltip: t.get('weread_ask_cancel'),
                          icon: const Icon(Icons.stop_rounded),
                        )
                      else
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(58, 46),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            disabledBackgroundColor: cs.primary.withValues(
                              alpha: .09,
                            ),
                            disabledForegroundColor: cs.primary.withValues(
                              alpha: .7,
                            ),
                          ),
                          onPressed: enabled ? () => _ask() : null,
                          child: Text(t.get('weread_ask_send')),
                        ),
                    ],
                  ),
                ),
              ),
              if (long || keyboard == 0) ...[
                const SizedBox(height: 9),
                Text(
                  t.get(long ? 'weread_ask_too_long' : 'weread_ask_disclaimer'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: long ? cs.error : cs.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
