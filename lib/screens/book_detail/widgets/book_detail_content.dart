import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/display_book.dart';
import '../../../widgets/library_panorama.dart';

class BookDetailHeading extends StatelessWidget {
  final DisplayBook book;
  final String? subtitle;

  final List<({String value, String label})> details;

  const BookDetailHeading({
    super.key,
    required this.book,
    this.subtitle,
    this.details = const [],
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: double.infinity,
      child: Column(
        children: [
          if (subtitle?.trim().isNotEmpty ?? false) ...[
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 5),
          ],
          Semantics(
            header: true,
            child: Text(
              book.title,
              textAlign: TextAlign.center,
              style: LibraryPanorama.titleStyle(
                context,
              ).copyWith(fontSize: 25, height: 1.35),
            ),
          ),
          if (book.author?.trim().isNotEmpty ?? false) ...[
            const SizedBox(height: 6),
            Text(
              book.author!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
          if (details.isNotEmpty) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                for (final (index, detail) in details.indexed) ...[
                  if (index > 0)
                    SizedBox(
                      height: 30,
                      child: VerticalDivider(
                        width: 1,
                        color: cs.outlineVariant.withValues(alpha: .8),
                      ),
                    ),
                  Expanded(
                    child: MergeSemantics(
                      child: Column(
                        children: [
                          Text(
                            detail.value,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 17,
                              height: 1.35,
                              fontWeight: FontWeight.w700,
                              color: LibraryPanorama.ink(context),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            detail.label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class BookSectionTitle extends StatelessWidget {
  const BookSectionTitle(
    this.title, {
    super.key,
    this.action,
    this.expanded = false,
    this.onPressed,
  });
  final String title;
  final String? action;
  final bool expanded;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: LibraryPanorama.ink(context),
            ),
          ),
        ),
      ),
      if (onPressed != null)
        Flexible(
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onPressed,
              iconAlignment: IconAlignment.end,
              icon: Icon(
                expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                size: 18,
              ),
              label: Text(action!, textAlign: TextAlign.end),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(48, 48),
              ),
            ),
          ),
        ),
    ],
  );
}

class BookDetailDescription extends StatefulWidget {
  final String text;

  const BookDetailDescription({super.key, required this.text});

  @override
  State<BookDetailDescription> createState() => _BookDetailDescriptionState();
}

class _BookDetailDescriptionState extends State<BookDetailDescription> {
  static const _previewLines = 4;
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant BookDetailDescription oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _expanded = false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final style = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 15,
      height: 1.86,
      color: LibraryPanorama.ink(context).withValues(alpha: .86),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.localeOf(context),
          maxLines: _previewLines,
        )..layout(maxWidth: constraints.maxWidth);
        final canExpand = painter.didExceedMaxLines;
        painter.dispose();

        final description = Text(
          widget.text,
          style: style,
          maxLines: _expanded ? null : _previewLines,
          overflow: TextOverflow.clip,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Divider(
              height: 1,
              color: theme.colorScheme.outlineVariant.withValues(alpha: .8),
            ),
            SizedBox(height: canExpand ? 12 : 22),
            BookSectionTitle(
              l10n.get('description'),
              expanded: _expanded,
              action: l10n.get(_expanded ? 'show_less' : 'show_more'),
              onPressed: canExpand
                  ? () => setState(() => _expanded = !_expanded)
                  : null,
            ),
            SizedBox(height: canExpand ? 4 : 14),
            AnimatedSize(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              alignment: Alignment.topCenter,
              curve: Curves.easeOut,
              child: canExpand && !_expanded
                  ? ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black, Colors.black45],
                        stops: [.66, 1],
                      ).createShader,
                      child: description,
                    )
                  : description,
            ),
          ],
        );
      },
    );
  }
}

class BookPublicationInfo extends StatelessWidget {
  final Map<String, String> fields;

  const BookPublicationInfo({super.key, required this.fields});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final entries = fields.entries.where(
      (entry) => entry.value.trim().isNotEmpty,
    );
    if (entries.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.5)),
        const SizedBox(height: 20),
        BookSectionTitle(AppLocalizations.of(context).get('publication_info')),
        const SizedBox(height: 10),
        ...entries.map(
          (entry) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 80,
                  child: Text(
                    entry.key,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.55,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    entry.value,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.55,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
