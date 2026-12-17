import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../models/unified_shelf_item.dart';
import '../../../widgets/typeset_cover.dart';

const _cloth = [
  Color(0xff23477c),
  Color(0xffc9dfef),
  Color(0xff3768a0),
  Color(0xffb2d6d8),
  Color(0xfff2cc9e),
  Color(0xffc9d6f3),
  Color(0xff182e55),
  Color(0xfff1f3ef),
  Color(0xff416c78),
  Color(0xff435992),
  Color(0xffd6e5f2),
  Color(0xff566b89),
];

int cabinetSeed(UnifiedShelfItem item) =>
    int.tryParse(item.rawBookId)?.abs() ?? item.categoryKey.hashCode;
Color cabinetCloth(UnifiedShelfItem item) =>
    _cloth[(cabinetSeed(item) + _cloth.length - 1) % _cloth.length];

class CabinetCover extends StatelessWidget {
  const CabinetCover({required this.item, super.key});
  final UnifiedShelfItem item;

  @override
  Widget build(BuildContext context) {
    final book = item.displayBook;
    final cover = book.cover?.trim();
    final fallback = TypesetCover(title: book.title, author: book.author);
    return ClipRRect(
      borderRadius: const BorderRadius.horizontal(right: Radius.circular(1.5)),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.black26,
              Colors.white24,
              Colors.black12,
              Colors.transparent,
              Colors.transparent,
              Colors.black12,
            ],
            stops: [0, .025, .05, .09, .98, 1],
          ),
        ),
        child: ColoredBox(
          color: cabinetCloth(item),
          child: cover == null || cover.isEmpty
              ? fallback
              : Image(
                  // 转动时书本会缩放。解码宽度须保持不变，避免每帧使用新的缓存键。
                  image: ResizeImage(
                    CachedNetworkImageProvider(cover),
                    width: 384,
                  ),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}
