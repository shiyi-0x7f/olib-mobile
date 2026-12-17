import 'package:flutter/material.dart';
import '../../widgets/library_panorama.dart';
import '../favorites/favorites_screen.dart';
import '../search/search_screen.dart';
import '../weread/weread_home_screen.dart';
import 'discover_tab.dart';
import 'profile_tab.dart';
import 'widgets/olib_navigation.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeTab _current = HomeTab.discover;
  final _visited = {HomeTab.discover};

  void _select(HomeTab tab) {
    if (_current == tab) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _visited.add(tab);
      _current = tab;
    });
  }

  void _discover() => _select(HomeTab.discover);

  Widget _page(HomeTab tab) => switch (tab) {
    HomeTab.discover => DiscoverTab(onSelect: _select),
    HomeTab.search => SearchScreen(inTab: true, active: _current == tab),
    HomeTab.weread => const WereadHomeScreen(),
    HomeTab.shelf => FavoritesScreen(
      onLeaveTab: _discover,
      active: _current == tab,
    ),
    HomeTab.profile => const ProfileTab(),
  };

  @override
  Widget build(BuildContext context) {
    // 书架自身优先处理退出搜索和多选。
    return PopScope(
      canPop: _current == HomeTab.discover || _current == HomeTab.shelf,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _current != HomeTab.shelf) _discover();
      },
      child: Scaffold(
        backgroundColor: LibraryPanorama.paper(context),
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: [
            for (final tab in HomeTab.values)
              if (_visited.contains(tab))
                _TabPage(
                  key: ValueKey(tab),
                  tab: tab,
                  active: _current == tab,
                  child: _page(tab),
                ),
          ],
        ),
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
            ? null
            : OlibNavigation(current: _current, onSelect: _select),
      ),
    );
  }
}

/// 每个标签只挂载一次，连续点按时从当前进度转向，不复制页面。
class _TabPage extends StatelessWidget {
  const _TabPage({
    super.key,
    required this.tab,
    required this.active,
    required this.child,
  });

  final HomeTab tab;
  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: tab == HomeTab.discover ? 1 : 0, end: active ? 1 : 0),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 280),
      builder: (context, value, child) {
        final progress = reduced ? (active ? 1.0 : 0.0) : value;
        return Offstage(
          offstage: !active && progress == 0,
          child: Opacity(
            opacity: Curves.easeInOut.transform(progress),
            child: Transform.scale(
              alignment: tab.alignment.resolve(Directionality.of(context)),
              scale: .965 + .035 * Curves.easeOutQuad.transform(progress),
              child: child,
            ),
          ),
        );
      },
      child: IgnorePointer(
        ignoring: !active,
        child: ExcludeSemantics(
          excluding: !active,
          child: ExcludeFocus(
            excluding: !active,
            child: HeroMode(
              enabled: active,
              child: TickerMode(enabled: active, child: child),
            ),
          ),
        ),
      ),
    );
  }
}
