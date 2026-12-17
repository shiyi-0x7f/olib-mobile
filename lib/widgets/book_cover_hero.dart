import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'typeset_cover.dart';

/// 书卡封面 → 详情页封面的共享元素过渡（Hero）。
///
/// tag 带上来源 [scope]：同一本书可能同时出现在一个页面的多个列表里，
/// Flutter 要求同一页面内 Hero tag 唯一。
Object bookCoverHeroTag(String scope, Object bookId) =>
    'book-cover:$scope:$bookId';

/// 飞行时保持一张平面封面，使用与首页相同的图片缓存尺寸和排版封面。
HeroFlightShuttleBuilder bookCoverFlightShuttle(
  String? coverUrl,
  String title,
  String? author,
) {
  return (context, animation, direction, fromContext, toContext) {
    final fallback = TypesetCover(title: title, author: author);
    final url = coverUrl?.trim();
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(7),
      clipBehavior: Clip.antiAlias,
      child: url == null || url.isEmpty
          ? fallback
          : Image(
              image: ResizeImage.resizeIfNeeded(
                512,
                null,
                CachedNetworkImageProvider(url),
              ),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  };
}

/// 有 [tag] 时包一层 Hero，否则原样返回
Widget maybeBookCoverHero({
  required Object? tag,
  required String? coverUrl,
  required String title,
  required String? author,
  required Widget child,
}) {
  if (tag == null) return child;
  return Builder(
    builder: (context) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      return Hero(
        tag: tag,
        transitionOnUserGestures: true,
        flightShuttleBuilder: bookCoverFlightShuttle(coverUrl, title, author),
        child: child,
      );
    },
  );
}
