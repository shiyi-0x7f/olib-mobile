import 'package:flutter/material.dart';

import 'library_panorama.dart';

/// A shallow slice of the panorama leaves room for the choices below.
class LibrarySheetHeader extends StatelessWidget {
  const LibrarySheetHeader({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final paper = LibraryPanorama.paper(context);
    return Stack(
      children: [
        Positioned.fill(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              colors: [
                paper.withValues(alpha: 0),
                paper.withValues(alpha: .16),
                paper,
              ],
              stops: const [0, .38, 1],
            ).createShader(rect),
            child: const LibraryPanorama(focus: .88),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 8, 16),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: LibraryPanorama.titleStyle(
                      context,
                    ).copyWith(fontSize: 22),
                  ),
                ),
              ),
              const CloseButton(),
            ],
          ),
        ),
      ],
    );
  }
}
