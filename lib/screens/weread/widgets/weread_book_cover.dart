import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../widgets/typeset_cover.dart';

class WereadBookCover extends StatelessWidget {
  final String? imageUrl;
  final String title;
  final String? author;
  final double width;
  final double height;
  final double radius;

  const WereadBookCover({
    super.key,
    required this.imageUrl,
    required this.title,
    this.author,
    required this.width,
    required this.height,
    this.radius = 8,
  });

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim();
    final placeholder = TypesetCover(title: title, author: author);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: url == null || url.isEmpty
            ? placeholder
            : CachedNetworkImage(
                imageUrl: url,
                memCacheWidth:
                    (width * MediaQuery.devicePixelRatioOf(context) * 1.5)
                        .round()
                        .clamp(300, 900)
                        .toInt(),
                fit: BoxFit.cover,
                imageBuilder: (context, provider) => Image(
                  image: provider,
                  fit: BoxFit.cover,
                  semanticLabel: title,
                ),
                placeholder: (context, url) => placeholder,
                errorWidget: (context, url, error) => placeholder,
              ),
      ),
    );
  }
}
