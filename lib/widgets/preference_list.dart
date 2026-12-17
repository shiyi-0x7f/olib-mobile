import 'package:flutter/material.dart';

import 'library_panorama.dart';

/// Account and preferences share the same paper, margins and toolbar.
class PreferenceList extends StatelessWidget {
  const PreferenceList({
    super.key,
    required this.title,
    required this.children,
    this.account,
    this.action,
  });

  final String title;
  final Widget? account;
  final Widget? action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final profile = account != null;
    final inset = MediaQuery.paddingOf(context).top;
    final toolbar = AppBar(
      toolbarHeight: LibraryPanorama.toolbarHeight,
      foregroundColor: LibraryPanorama.ink(context),
      titleSpacing: profile ? LibraryPanorama.horizontalInset : 4,
      backgroundColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
      automaticallyImplyLeading: !profile,
      actions: [
        if (action != null)
          Padding(padding: const EdgeInsets.only(right: 8), child: action!),
      ],
      title: Text(title, style: LibraryPanorama.titleStyle(context)),
    );
    return Scaffold(
      appBar: profile ? null : toolbar,
      backgroundColor: LibraryPanorama.paper(context),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.paddingOf(context).bottom + 32,
        ),
        children: [
          if (profile)
            Stack(
              children: [
                const Positioned.fill(child: LibraryPanorama.profile()),
                Column(
                  children: [
                    SizedBox(
                      height: LibraryPanorama.toolbarHeight + inset,
                      child: toolbar,
                    ),
                    SizedBox(
                      height: (MediaQuery.sizeOf(context).width * .19).clamp(
                        48.0,
                        108.0,
                      ),
                    ),
                    _Content(
                      child: Material(
                        type: MaterialType.transparency,
                        child: account,
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],
                ),
              ],
            ),
          _Content(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    bottom: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: child,
        ),
      ),
    ),
  );
}

class PreferenceGroup extends StatelessWidget {
  const PreferenceGroup({super.key, required this.children, this.title});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          Semantics(
            header: true,
            child: Text(
              title!,
              style: LibraryPanorama.titleStyle(context).copyWith(fontSize: 19),
            ),
          ),
          const SizedBox(height: 12),
        ],
        for (final (i, child) in children.indexed) ...[
          if (i > 0)
            Divider(
              height: 1,
              indent: 38,
              color: Theme.of(
                context,
              ).colorScheme.outlineVariant.withValues(alpha: .6),
            ),
          child,
        ],
      ],
    );
  }
}

class PreferenceTile extends StatelessWidget {
  const PreferenceTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.value,
    this.trailing = Icons.chevron_right_rounded,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Widget? value;
  final IconData trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 19),
        child: Row(
          children: [
            Icon(icon, size: 22, color: LibraryPanorama.ink(context)),
            const SizedBox(width: 16),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: LibraryPanorama.ink(context),
                    ),
                  ),
                  if (value != null)
                    DefaultTextStyle(
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                      child: value!,
                    ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              trailing,
              color: cs.onSurfaceVariant.withValues(alpha: .64),
              size: 19,
            ),
          ],
        ),
      ),
    );
  }
}
