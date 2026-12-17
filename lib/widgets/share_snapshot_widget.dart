import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/booklist_share_codec.dart';
import '../theme/app_theme.dart';
import 'library_panorama.dart';
import 'typeset_cover.dart';

enum ShareStyle { lake, moon, letter }

/// Fixed print dimensions keep the exported layout independent of screen width.
class ShareSnapshotWidget extends StatelessWidget {
  const ShareSnapshotWidget({
    super.key,
    required this.books,
    required this.style,
    required this.qrData,
    this.customTitle = '',
    this.customContent = '',
  });

  final List<Book> books;
  final ShareStyle style;
  final String customTitle;
  final String customContent;
  final String qrData;
  static const width = 396.0;
  static const height = 644.0;
  static const maxCovers = 6;

  static ImageProvider? cover(Book book) {
    final url = book.cover?.trim();
    if (url == null || url.isEmpty) return null;
    return ResizeImage.resizeIfNeeded(
      512,
      null,
      CachedNetworkImageProvider(url),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.noScaling, padding: EdgeInsets.zero),
      child: Theme(
        data: style == ShareStyle.moon
            ? AppTheme.darkTheme
            : AppTheme.lightTheme,
        child: Builder(builder: _page),
      ),
    );
  }

  Widget _page(BuildContext context) {
    final ink = LibraryPanorama.ink(context);
    final paper = LibraryPanorama.paper(context);
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final title = customTitle.trim().isEmpty
        ? (zh ? '我的书单' : 'My reading list')
        : customTitle.trim();
    final letter = style == ShareStyle.letter;
    final note = customContent.trim();
    final hasCode =
        qrData.isNotEmpty && qrData.length <= BooklistShareCodec.qrSafeChars;
    final code = hasCode
        ? QrCode.fromData(
            data: qrData,
            errorCorrectLevel: QrErrorCorrectLevel.M,
          )
        : null;
    // Four blank modules on each edge. Reserve at least three output pixels per module.
    final side = ((code?.moduleCount ?? 0) + 8).clamp(94, 185).toDouble();
    final count = zh
        ? '${books.length} 本书'
        : '${books.length} ${books.length == 1 ? "book" : "books"}';
    final visible = letter ? 8 : maxCovers;
    final hidden = books.length - visible;
    return Material(
      color: paper,
      textStyle: DefaultTextStyle.of(
        context,
      ).style.copyWith(color: ink, fontSize: 14, height: 1.3),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              right: 0,
              height: letter ? 144 : 184,
              child: LibraryPanorama(focus: letter ? -.6 : .6),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 22, 26, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        'OLIB',
                        style: TextStyle(
                          fontSize: 12,
                          letterSpacing: 3.2,
                          fontWeight: FontWeight.w900,
                          color: ink,
                        ),
                      ),
                      Container(
                        height: 1,
                        width: 28,
                        margin: const EdgeInsets.symmetric(horizontal: 10),
                        color: ink.withValues(alpha: .4),
                      ),
                      Text(
                        count,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: title.characters.length > 11 ? 23 : 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                      height: 1.2,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ],
              ),
            ),
            Positioned(
              left: 26,
              right: 26,
              top: letter ? 143 : 176,
              bottom: side + 42,
              child: letter
                  ? _catalog(ink)
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: 344,
                        height: 332,
                        child: _gallery(),
                      ),
                    ),
            ),
            Positioned(
              left: 26,
              right: 26,
              bottom: 18,
              height: side + 14,
              child: Column(
                children: [
                  Divider(height: 1, color: ink.withValues(alpha: .22)),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (note.isNotEmpty) ...[
                                Text(
                                  note,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    height: 1.45,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 5),
                              ] else if (hidden > 0) ...[
                                Text(
                                  zh ? '另有 $hidden 本' : '$hidden more books',
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                              ],
                              Text(
                                hasCode
                                    ? (zh
                                          ? '用 Olib 扫码导入书单'
                                          : 'Scan in Olib to import')
                                    : (zh
                                          ? 'Olib  ·  藏书录'
                                          : 'Olib  ·  Reading list'),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: ink.withValues(alpha: .76),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (code != null) ...[
                          const SizedBox(width: 12),
                          SizedBox.square(
                            dimension: side,
                            child: FittedBox(
                              // Paint whole modules before scaling to avoid fractional rounding in qr_flutter.
                              child: QrImageView.withQr(
                                qr: code,
                                size: (code.moduleCount + 8) * 4.0,
                                padding: const EdgeInsets.all(16),
                                backgroundColor: Colors.white,
                                semanticsLabel: zh
                                    ? '书单二维码'
                                    : 'Book list QR code',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _catalog(Color ink) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (final (i, book) in books.take(8).indexed)
        Flexible(
          child: Container(
            height: 44,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: ink.withValues(alpha: .1)),
              ),
            ),
            child: Row(
              children: [
                Text(
                  (i + 1).toString().padLeft(2, '0'),
                  style: TextStyle(
                    fontSize: 13,
                    color: ink.withValues(alpha: .54),
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 102),
                  child: Text(
                    book.author ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: ink.withValues(alpha: .7),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _gallery() {
    final n = books.length;
    final w = n == 1
        ? 190.0
        : n == 2
        ? 150.0
        : n == 3
        ? 104.0
        : 98.0;
    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: n == 4 ? 32 : 16,
        runSpacing: 18,
        children: [
          for (final book in books.take(maxCovers))
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(width: w, height: w * 1.45, child: _cover(book)),
            ),
        ],
      ),
    );
  }

  Widget _cover(Book book) {
    final image = cover(book);
    final fallback = TypesetCover(title: book.title, author: book.author);
    if (image == null) return fallback;
    return Image(
      image: image,
      fit: BoxFit.cover,
      frameBuilder: (_, child, frame, _) => frame == null ? fallback : child,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}
