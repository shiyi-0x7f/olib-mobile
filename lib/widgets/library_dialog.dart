import 'package:flutter/material.dart';

import 'library_panorama.dart';

/// Shared pacing for prompts, including the system's reduced motion setting.
Future<T?> showLibraryDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool dismissible = true,
}) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  return showDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    animationStyle: reduced
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            curve: Curves.easeOutCubic,
            duration: Duration(milliseconds: 210),
            reverseDuration: Duration(milliseconds: 150),
          ),
    builder: builder,
  );
}

/// A short prompt with one primary action. Dismissing returns null.
Future<bool?> askLibrary(
  BuildContext context, {
  required String title,
  String? subject,
  required String message,
  required String primary,
  String? secondary,
  bool destructive = false,
}) {
  final cs = Theme.of(context).colorScheme;
  return showLibraryDialog<bool>(
    context,
    builder: (ctx) => LibraryDialog(
      title: title,
      subject: subject,
      content: Text(message),
      actions: [
        if (secondary != null)
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(secondary),
          ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(94, 48),
            backgroundColor: destructive ? cs.error : null,
            foregroundColor: destructive ? cs.onError : null,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(primary, textAlign: TextAlign.center),
        ),
      ],
    ),
  );
}

class LibraryDialog extends StatelessWidget {
  const LibraryDialog({
    super.key,
    required this.title,
    this.subject,
    required this.content,
    this.actions = const [],
  });

  final String title;
  final String? subject;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final paper = LibraryPanorama.paper(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      constraints: const BoxConstraints(maxWidth: 398),
      backgroundColor: paper,
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 98,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const LibraryPanorama(focus: .8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          paper,
                          paper.withValues(alpha: .95),
                          paper.withValues(alpha: .16),
                        ],
                        stops: const [0, .46, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    namesRoute: true,
                    header: true,
                    child: Text(
                      title,
                      style: LibraryPanorama.titleStyle(
                        context,
                      ).copyWith(fontSize: 21, height: 1.35),
                    ),
                  ),
                  if (subject?.isNotEmpty == true) ...[
                    const SizedBox(height: 6),
                    Text(
                      subject!,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  DefaultTextStyle(
                    style: theme.textTheme.bodyMedium!.copyWith(
                      height: 1.65,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    child: content,
                  ),
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: actions,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
