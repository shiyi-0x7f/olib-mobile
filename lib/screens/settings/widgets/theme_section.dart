import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/settings_provider.dart';
import '../../../widgets/preference_list.dart';

class ThemeSection extends ConsumerWidget {
  const ThemeSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final current = ref.watch(themeModeProvider);
    return PreferenceGroup(
      title: t.get('appearance'),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final mode in const [
              AppThemeMode.light,
              AppThemeMode.dark,
              AppThemeMode.system,
            ]) ...[
              if (mode != AppThemeMode.light) const SizedBox(width: 10),
              Expanded(
                child: _ThemePreview(
                  mode: mode,
                  selected: mode == current,
                  label: t.get(mode.name),
                  onTap: () =>
                      ref.read(themeModeProvider.notifier).setThemeMode(mode),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _ThemePreview extends StatelessWidget {
  const _ThemePreview({
    required this.mode,
    required this.selected,
    required this.label,
    required this.onTap,
  });
  final AppThemeMode mode;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    Widget scene(bool night) => Image.asset(
      night ? 'assets/landscape/night.webp' : 'assets/landscape/day.webp',
      fit: BoxFit.cover,
      alignment: Alignment(switch (mode) {
        AppThemeMode.light => -.5,
        AppThemeMode.dark => .72,
        AppThemeMode.system => .12,
      }, .1),
      excludeFromSemantics: true,
    );
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          children: [
            AnimatedContainer(
              duration: duration,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  width: 2,
                  color: selected ? cs.primary : Colors.transparent,
                ),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 165),
                child: AspectRatio(
                  aspectRatio: .78,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        scene(mode == AppThemeMode.dark),
                        if (mode == AppThemeMode.system)
                          ClipPath(
                            clipper: const _NightHalf(),
                            child: scene(true),
                          ),
                        Positioned(
                          right: 7,
                          bottom: 7,
                          child: AnimatedScale(
                            duration: duration,
                            curve: Curves.easeOut,
                            scale: selected ? 1 : 0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: cs.primary,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.check_rounded,
                                  size: 15,
                                  color: cs.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                color: selected ? cs.primary : cs.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NightHalf extends CustomClipper<Path> {
  const _NightHalf();
  @override
  Path getClip(Size size) => Path()
    ..moveTo(size.width * .62, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(size.width * .38, size.height)
    ..close();
  @override
  bool shouldReclip(_NightHalf oldClipper) => false;
}
