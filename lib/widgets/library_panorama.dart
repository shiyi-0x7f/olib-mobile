import 'package:flutter/material.dart';

/// Keep the title and actions over clear sky, with more space for the
/// illustration behind the carousel and account header.
class LibraryPanorama extends StatelessWidget {
  const LibraryPanorama({super.key, this.focus = 0, this.compact = false})
    : _header = true,
      _fadeFrom = .68,
      _fadeEnd = 1;

  const LibraryPanorama.discover({super.key})
    : focus = .12,
      compact = false,
      _header = false,
      _fadeFrom = .52,
      _fadeEnd = 1;

  const LibraryPanorama.profile({super.key})
    : focus = .68,
      compact = false,
      _header = false,
      _fadeFrom = .50,
      _fadeEnd = .80;

  final double focus;
  final bool compact;
  final bool _header;
  final double _fadeFrom;
  final double _fadeEnd;

  static const toolbarHeight = 64.0;
  static const horizontalInset = 20.0;

  static Color paper(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF0D1629)
      : const Color(0xFFF5F8FE);

  static Color ink(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFFF2F6FF)
      : const Color(0xFF122A50);

  static TextStyle titleStyle(BuildContext context) => Theme.of(context)
      .textTheme
      .headlineSmall!
      .copyWith(fontSize: 27, fontWeight: FontWeight.w800, color: ink(context));

  @override
  Widget build(BuildContext context) {
    final night = Theme.of(context).brightness == Brightness.dark;
    final sky = night ? const Color(0xFF07152F) : const Color(0xFFEBF4FF);
    final base = paper(context);
    final inset = MediaQuery.paddingOf(context).top;
    return IgnorePointer(
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: sky),
            Padding(
              padding: EdgeInsets.only(top: _header ? inset * .65 : 0),
              child: Image.asset(
                night
                    ? 'assets/landscape/night.webp'
                    : 'assets/landscape/day.webp',
                fit: BoxFit.cover,
                alignment: Alignment(focus, .15),
                opacity: compact ? const AlwaysStoppedAnimation(.23) : null,
                excludeFromSemantics: true,
                gaplessPlayback: true,
              ),
            ),
            // Leave quiet sky behind the status bar and a clear margin for text.
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [
                    0,
                    _header ? .40 : .30,
                    _header ? .61 : .48,
                    _fadeFrom,
                    _fadeEnd,
                  ],
                  colors: [
                    sky,
                    sky.withValues(alpha: .85),
                    sky.withValues(alpha: 0),
                    base.withValues(alpha: 0),
                    base,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LibraryAppBar extends StatelessWidget implements PreferredSizeWidget {
  const LibraryAppBar({
    super.key,
    required this.title,
    this.actions,
    this.compact = false,
    this.focus = 0,
  });

  final String title;
  final List<Widget>? actions;
  final bool compact;
  final double focus;

  @override
  Size get preferredSize =>
      Size.fromHeight(compact ? LibraryPanorama.toolbarHeight : 132);

  @override
  Widget build(BuildContext context) => AppBar(
    scrolledUnderElevation: 0,
    backgroundColor: LibraryPanorama.paper(context),
    foregroundColor: LibraryPanorama.ink(context),
    titleSpacing: LibraryPanorama.horizontalInset,
    centerTitle: false,
    title: Text(title, style: LibraryPanorama.titleStyle(context)),
    actions: actions,
    toolbarHeight: LibraryPanorama.toolbarHeight,
    flexibleSpace: LibraryPanorama(focus: focus, compact: compact),
    bottom: compact
        ? null
        : const PreferredSize(
            preferredSize: Size.fromHeight(68),
            child: SizedBox(height: 68),
          ),
  );
}
