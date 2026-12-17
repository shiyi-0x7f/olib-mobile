import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/display_book.dart';
import '../../../widgets/book_cover_hero.dart';
import '../../../widgets/typeset_cover.dart';

class BookDetailCover extends StatelessWidget {
  const BookDetailCover({
    super.key,
    required this.book,
    required this.coverUrl,
    this.heroTag,
  });

  final DisplayBook book;
  final String? coverUrl;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final url = coverUrl?.trim();
    // 与来源书卡和 Hero 共用缓存，收起封面时不按每帧尺寸重新解码。
    final image = url == null || url.isEmpty
        ? null
        : ResizeImage(CachedNetworkImageProvider(url), width: 512);
    final fallback = TypesetCover(title: book.title, author: book.author);
    final cover = image == null
        ? fallback
        : Image(
            image: image,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => fallback,
          );
    return Semantics(
      button: true,
      label:
          '${AppLocalizations.of(context).get('detail_cover')} · ${book.title}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _showCover(context, image, fallback),
        child: ExcludeSemantics(
          child: maybeBookCoverHero(
            tag: heroTag,
            coverUrl: url,
            title: book.title,
            author: book.author,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x29102849),
                    offset: Offset(0, 7),
                    blurRadius: 16,
                  ),
                  BoxShadow(
                    color: Color(0x19102849),
                    offset: Offset(0, 2),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: cover,
            ),
          ),
        ),
      ),
    );
  }

  void _showCover(BuildContext context, ImageProvider? image, Widget fallback) {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: const Color(0xED060D1E),
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      pageBuilder: (context, _, _) {
        void close() => Navigator.of(context).pop();
        final placeholder = AspectRatio(aspectRatio: .694, child: fallback);
        return SafeArea(
          child: Material(
            type: MaterialType.transparency,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: close,
                  excludeFromSemantics: true,
                  child: InteractiveViewer(
                    maxScale: 4,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 56,
                      ),
                      child: Center(
                        child: image == null
                            ? placeholder
                            : Image(
                                image: image,
                                fit: BoxFit.contain,
                                width: double.infinity,
                                height: double.infinity,
                                semanticLabel: book.title,
                                errorBuilder: (_, _, _) => placeholder,
                              ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 4,
                  right: 8,
                  child: CloseButton(color: Colors.white, onPressed: close),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
