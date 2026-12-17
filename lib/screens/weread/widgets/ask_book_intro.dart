import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../widgets/library_panorama.dart';
import 'weread_book_cover.dart';

/// 首屏与未连接页共用同一组书目信息。
class AskBookIntro extends StatelessWidget {
  const AskBookIntro({super.key, required this.title, this.author, this.cover});

  final String title;
  final String? author;
  final String? cover;

  @override
  Widget build(BuildContext context) {
    final paper = LibraryPanorama.paper(context);
    final height = (MediaQuery.sizeOf(context).height * .19).clamp(
      106.0,
      164.0,
    );
    return Column(
      children: [
        SizedBox(
          height: height + 52,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const LibraryPanorama(focus: .30),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, .36, 1],
                    colors: [
                      paper,
                      paper.withValues(alpha: 0),
                      paper.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
              Center(
                child: ExcludeSemantics(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x32203960),
                          blurRadius: 19,
                          offset: Offset(0, 10),
                        ),
                        BoxShadow(
                          color: Color(0x24142448),
                          blurRadius: 4,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    child: WereadBookCover(
                      imageUrl: cover,
                      title: title,
                      author: author,
                      width: height * .69,
                      height: height,
                      radius: 6,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: LibraryPanorama.titleStyle(
              context,
            ).copyWith(fontSize: 23, height: 1.35),
          ),
        ),
        if (author?.trim().isNotEmpty == true)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 5, 24, 0),
            child: Text(
              author!,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class AskBookPrompts extends StatefulWidget {
  const AskBookPrompts({
    super.key,
    required this.suggestions,
    required this.onAsk,
  });
  final Future<List<String>> suggestions;
  final ValueChanged<String> onAsk;

  @override
  State<AskBookPrompts> createState() => _AskBookPromptsState();
}

class _AskBookPromptsState extends State<AskBookPrompts> {
  int _offset = 0;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final ink = LibraryPanorama.ink(context);
    return FutureBuilder<List<String>>(
      future: widget.suggestions,
      builder: (context, snapshot) {
        final values = <String>{
          for (final value in snapshot.data ?? const <String>[])
            if (value.trim().isNotEmpty && value.trim().length <= 1000)
              value.trim(),
        }.toList();
        if (values.isEmpty) {
          values.addAll([
            for (final key in ['ideas', 'start', 'detail'])
              t.get('weread_ask_prompt_$key'),
          ]);
        }
        final pending = snapshot.connectionState == ConnectionState.waiting;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      t.get('weread_ask_suggestions'),
                      style: TextStyle(
                        color: ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (values.length > 3)
                    TextButton.icon(
                      onPressed: () => setState(
                        () => _offset = (_offset + 3) % values.length,
                      ),
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: Text(t.get('weread_ask_more')),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: cs.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              child: Column(
                key: ValueKey((pending, _offset)),
                children: [
                  for (var i = 0; i < values.length && i < 3; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 38,
                        color: cs.outlineVariant.withValues(alpha: .45),
                      ),
                    if (pending)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: LinearProgressIndicator(
                          minHeight: 8,
                          color: cs.primary.withValues(alpha: .08),
                          backgroundColor: cs.primary.withValues(alpha: .035),
                        ),
                      )
                    else
                      _prompt(values[(_offset + i) % values.length], i + 1),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _prompt(String question, int number) {
    final ink = LibraryPanorama.ink(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => widget.onAsk(question),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              ExcludeSemantics(
                child: SizedBox(
                  width: 38,
                  child: Text(
                    '0$number',
                    style: TextStyle(
                      fontFamily: 'serif',
                      fontSize: 18,
                      fontStyle: FontStyle.italic,
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: .76),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  question,
                  style: TextStyle(color: ink, fontSize: 15.5, height: 1.55),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
