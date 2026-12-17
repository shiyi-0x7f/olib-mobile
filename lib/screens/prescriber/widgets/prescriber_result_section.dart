import 'package:flutter/material.dart';
import '../../../models/prescription.dart';
import 'finder_stack.dart';
import 'prescriber_input_section.dart';

class PrescriberLoading extends StatelessWidget {
  const PrescriberLoading({
    super.key,
    required this.zh,
    required this.onCancel,
  });
  final bool zh;
  final VoidCallback onCancel;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, size) => Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                duration: motion(context, 480),
                curve: rhythm,
                tween: Tween(begin: 0, end: 1),
                builder: (_, t, child) => Transform.translate(
                  offset: Offset(0, -(1 - t) * size.maxHeight * .24),
                  child: Transform.scale(scale: .54 + .46 * t, child: child),
                ),
                child: SizedBox(
                  width: size.maxWidth * .80,
                  height: size.maxWidth * .40,
                  child: const SeaBook(loading: true),
                ),
              ),
              const SizedBox(height: 26),
              Arrive(
                delay: 100,
                child: Text(
                  zh ? '正在为你选书' : 'Finding books',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Arrive(
                delay: 170,
                child: Text(
                  zh ? '整理书目和推荐理由…' : 'Preparing your list…',
                  style: TextStyle(color: c.onSurfaceVariant),
                ),
              ),
              const SizedBox(height: 20),
              TextButton(
                onPressed: onCancel,
                child: Text(zh ? '取消' : 'Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PrescriberResultSection extends StatelessWidget {
  const PrescriberResultSection({
    super.key,
    required this.zh,
    required this.question,
    required this.bag,
    required this.onRepeat,
    required this.onEdit,
    required this.onNew,
    required this.onRefine,
    required this.onOpen,
  });
  final bool zh;
  final String question;
  final ReadingBag bag;
  final VoidCallback onRepeat, onEdit, onNew, onRefine;
  final void Function(ReadingTip, String) onOpen;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            children: [
              Arrive(
                child: Material(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: onEdit,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              question,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Icon(
                            Icons.edit_outlined,
                            color: cs.primary,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      zh
                          ? '为你挑了 ${bag.tips.length} 本'
                          : '${bag.tips.length} picks',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onRepeat,
                    child: Text(zh ? '换一批' : 'Refresh'),
                  ),
                ],
              ),
              if (bag.diagnosis.isNotEmpty)
                Arrive(
                  delay: 75,
                  child: Text(
                    bag.diagnosis,
                    style: TextStyle(color: cs.onSurfaceVariant, height: 1.6),
                  ),
                ),
              for (final (i, tip) in bag.tips.indexed) ...[
                if (i > 0) const Divider(height: 1),
                Arrive(
                  key: ValueKey(i),
                  delay: 110 + 85 * i.clamp(0, 4),
                  child: _row(context, i, tip),
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Wrap(
            spacing: 20,
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                onPressed: onNew,
                child: Text(zh ? '重新寻书' : 'Start over'),
              ),
              FilledButton(
                onPressed: onRefine,
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  minimumSize: const Size(104, 44),
                ),
                child: Text(zh ? '继续追问' : 'Refine'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, int i, ReadingTip tip) {
    final cs = Theme.of(context).colorScheme;
    final tag = 'finder-cover-$i';
    final meta = [
      tip.author,
      tip.category,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => onOpen(tip, tag),
            child: Arrive(
              tilt: true,
              delay: 110 + 85 * i.clamp(0, 4),
              child: FinderCover(
                tip: tip,
                width: (MediaQuery.sizeOf(context).width * .23).clamp(74, 108),
                heroTag: tag,
              ),
            ),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tip.bookName,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    height: 1.36,
                  ),
                ),
                if (meta.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      meta,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                Text(
                  tip.reason,
                  style: const TextStyle(fontSize: 14, height: 1.65),
                ),
                TextButton(
                  onPressed: tip.isSearching ? null : () => onOpen(tip, tag),
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  child: Text(
                    tip.isSearching
                        ? (zh ? '正在匹配版本…' : 'Matching…')
                        : tip.matchedBook != null
                        ? (zh ? '查看详情' : 'Details')
                        : (zh ? '搜索这本书' : 'Search'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
