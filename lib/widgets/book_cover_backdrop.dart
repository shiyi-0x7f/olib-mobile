import 'package:flutter/material.dart';
import '../models/display_book.dart';

/// 封面等比铺满，圆角和阴影由书卡负责。
class BookCoverBackdrop extends StatelessWidget {
  final ImageProvider? image;
  final Widget placeholder;
  final DisplayBook book;
  final String? sourceLabel;

  const BookCoverBackdrop({
    super.key,
    this.image,
    required this.placeholder,
    required this.book,
    this.sourceLabel,
  });

  static const _coverAspectRatio = 0.7;

  static double heightFor(double width) => width / _coverAspectRatio;

  @override
  Widget build(BuildContext context) {
    final author = book.author;
    return Semantics(
      label: [
        if (sourceLabel != null) sourceLabel!,
        book.title,
        if (author != null && author.isNotEmpty) author,
      ].join(', '),
      excludeSemantics: true,
      child: image == null
          ? placeholder
          : Image(image: image!, fit: BoxFit.cover),
    );
  }
}
