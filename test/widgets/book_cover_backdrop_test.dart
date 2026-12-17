import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:olib_mobile/models/display_book.dart';
import 'package:olib_mobile/theme/app_theme.dart';
import 'package:olib_mobile/widgets/book_cover_backdrop.dart';

void main() {
  const book = DisplayBook(
    id: 'cover-test',
    title: '书籍名称',
    author: '作者',
    source: BookSource.weread,
  );

  const boundary = Key('cover');
  for (final (width, height) in const [(210, 300), (120, 300), (300, 240)]) {
    for (final dark in [false, true]) {
      testWidgets(
        'cover ${width}x$height fills the card in ${dark ? 'dark' : 'light'} theme',
        (tester) async {
          final bytes = await tester.runAsync(
            () => _sampleCover(width, height),
          );
          final image = MemoryImage(bytes!);
          await tester.pumpWidget(
            MaterialApp(
              theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
              home: Scaffold(
                body: RepaintBoundary(
                  key: boundary,
                  child: SizedBox(
                    width: 140,
                    height: BookCoverBackdrop.heightFor(140),
                    child: BookCoverBackdrop(
                      book: book,
                      image: image,
                      placeholder: const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.runAsync(
            () => precacheImage(image, tester.element(find.byType(Scaffold))),
          );
          await tester.pumpAndSettle();
          expect(find.byType(Image), findsOneWidget);
          expect(find.byType(ImageFiltered), findsNothing);
          expect(find.text(book.title), findsNothing);
          final render = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(boundary),
          );
          final corners = await tester.runAsync(() async {
            final frame = await render.toImage();
            final pixels = await frame.toByteData();
            final colors = [
              for (final x in [2, frame.width - 3])
                for (final y in [2, frame.height - 3])
                  pixels!.getUint32((y * frame.width + x) * 4),
            ];
            frame.dispose();
            return colors;
          });
          expect(corners, everyElement(0x558F9EFF));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

/// 仅生成内存中的测试图片，不导出截图。
Future<Uint8List> _sampleCover(int width, int height) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xFF558F9E), BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}
