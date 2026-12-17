import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../widgets/library_panorama.dart';
import '../../widgets/loading_widget.dart';
import '../../widgets/empty_state.dart';

/// Keeps the same platform view mounted when changing the toolbar or retrying.
class ReaderFrame extends StatefulWidget {
  const ReaderFrame({
    super.key,
    required this.title,
    required this.child,
    required this.loading,
    required this.failed,
    required this.progress,
    required this.onReload,
    this.actions = const [],
    this.showReaderControls = true,
  });

  final String title;
  final Widget child;
  final bool loading;
  final bool failed;
  final double progress;
  final VoidCallback onReload;
  final List<Widget> actions;
  final bool showReaderControls;

  @override
  State<ReaderFrame> createState() => _ReaderFrameState();
}

class _ReaderFrameState extends State<ReaderFrame> {
  bool _focus = false;
  late bool _hasContent;

  @override
  void initState() {
    super.initState();
    _hasContent = !widget.loading && !widget.failed;
  }

  @override
  void didUpdateWidget(ReaderFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.failed) {
      _focus = false;
      _hasContent = false;
    } else if (!widget.loading) {
      _hasContent = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final paper = LibraryPanorama.paper(context);
    final ink = LibraryPanorama.ink(context);
    final focus = _focus && !widget.failed;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: !focus,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && focus) setState(() => _focus = false);
      },
      child: Scaffold(
        backgroundColor: paper,
        appBar: focus
            ? null
            : AppBar(
                centerTitle: true,
                elevation: 0,
                scrolledUnderElevation: 0,
                backgroundColor: paper,
                foregroundColor: ink,
                titleSpacing: 0,
                title: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                actions: [
                  ...widget.actions,
                  if (widget.showReaderControls && !widget.failed) ...[
                    IconButton(
                      tooltip: t.get('reader_reload'),
                      onPressed: widget.loading ? null : widget.onReload,
                      icon: const Icon(Icons.refresh_rounded, size: 21),
                    ),
                    IconButton(
                      tooltip: t.get('reader_focus'),
                      onPressed: () => setState(() => _focus = true),
                      icon: const Icon(Icons.fullscreen_rounded),
                    ),
                  ],
                ],
              ),
        body: SafeArea(
          top: focus,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeSemantics(excluding: widget.failed, child: widget.child),
              if (widget.loading && !widget.failed) ...[
                if (widget.progress <= 0 && !_hasContent)
                  IgnorePointer(
                    child: ColoredBox(
                      color: paper,
                      child: Center(
                        child: LoadingWidget(message: t.get('reader_loading')),
                      ),
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: LinearProgressIndicator(
                    semanticsLabel: t.get('reader_loading'),
                    value: widget.progress > 0 ? widget.progress : null,
                    minHeight: 2,
                    color: theme.colorScheme.primary,
                    backgroundColor: paper,
                    stopIndicatorRadius: 0,
                  ),
                ),
              ],
              if (widget.failed)
                ColoredBox(
                  color: paper,
                  child: EmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: t.get('reader_error'),
                    action: FilledButton.tonalIcon(
                      onPressed: widget.onReload,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(t.get('retry')),
                    ),
                  ),
                ),
              if (focus)
                Positioned(
                  right: 8,
                  top: 8,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: reduced ? 1.0 : 0.0, end: 1.0),
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 210),
                    curve: Curves.easeOutCubic,
                    builder: (_, value, child) => Transform.translate(
                      offset: Offset(0, -10 * (1 - value)),
                      child: Opacity(opacity: value, child: child),
                    ),
                    child: Material(
                      shape: const CircleBorder(),
                      color: paper.withValues(alpha: .94),
                      elevation: 1,
                      child: IconButton(
                        tooltip: t.get('reader_restore'),
                        onPressed: () => setState(() => _focus = false),
                        icon: Icon(Icons.fullscreen_exit_rounded, color: ink),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
