import 'package:flutter/material.dart';

typedef DetailAction = ({IconData icon, String label, VoidCallback? onPressed});

class BookDetailActions extends StatelessWidget {
  const BookDetailActions({super.key, required this.primary, this.secondary});
  final DetailAction primary;
  final DetailAction? secondary;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final scaled = MediaQuery.textScalerOf(context).scale(15);
    Widget button(DetailAction action, {bool tonal = false}) =>
        FilledButton.icon(
          onPressed: action.onPressed,
          style: FilledButton.styleFrom(
            foregroundColor: tonal ? cs.primary : cs.onPrimary,
            backgroundColor: tonal
                ? cs.primary.withValues(
                    alpha: Theme.of(context).brightness == Brightness.dark
                        ? .14
                        : .08,
                  )
                : cs.primary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            minimumSize: const Size(0, 50),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          icon: Icon(action.icon, size: 18),
          label: Text(action.label, textAlign: TextAlign.center),
        );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final other = secondary;
          if (other == null) {
            return SizedBox(width: double.infinity, child: button(primary));
          }
          if (constraints.maxWidth < scaled * 17) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                button(other, tonal: true),
                const SizedBox(height: 8),
                button(primary),
              ],
            );
          }
          return Row(
            children: [
              Expanded(flex: 4, child: button(other, tonal: true)),
              const SizedBox(width: 12),
              Expanded(flex: 5, child: button(primary)),
            ],
          );
        },
      ),
    );
  }
}
