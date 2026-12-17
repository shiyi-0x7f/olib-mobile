import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/hive_service.dart';
import '../../services/weread/weread_launcher.dart';
import '../../utils/locale_utils.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/library_panorama.dart';
import 'book_site.dart';
import 'site_browser.dart';
import 'site_tile.dart';

class BookNavigatorScreen extends StatefulWidget {
  const BookNavigatorScreen({super.key});

  @override
  State<BookNavigatorScreen> createState() => _BookNavigatorScreenState();
}

class _BookNavigatorScreenState extends State<BookNavigatorScreen>
    with SingleTickerProviderStateMixin {
  static const _storageKey = 'book_navigator_favorites';
  static const _tabs = [
    '全部',
    '收藏',
    '图书馆',
    '古籍',
    '学术',
    '权威',
    '外文',
    '阅读',
    '辞书',
    '人文',
  ];
  static const _english = [
    'All',
    'Saved',
    'Libraries',
    'Classics',
    'Research',
    'Authorities',
    'Foreign',
    'Reading',
    'Dictionaries',
    'Culture',
  ];
  static const _titles = {
    '图书馆': '图书馆与馆藏',
    '古籍': '古籍典藏',
    '学术': '学术文献',
    '权威': '权威',
    '外文': '外文图书',
    '阅读': '阅读与写作',
    '辞书': '辞书与汉字',
    '人文': '人文与艺术',
  };
  late final TabController _tabsController;
  final _query = TextEditingController();
  final _scroll = ScrollController();
  late Future<List<BookSite>> _catalog;
  AssetBundle? _bundle;
  Set<String> _saved = {};
  bool _official = false;
  bool _writing = false;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _tabsController = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (bundle != _bundle) {
      _bundle = bundle;
      _catalog = _load(bundle);
    }
  }

  Future<List<BookSite>> _load(AssetBundle bundle) async {
    final sites = await BookSite.load(bundle);
    final saved = HiveService.settingsBox.get(_storageKey) as List?;
    _saved = saved?.whereType<String>().toSet() ?? {};
    return sites;
  }

  @override
  void dispose() {
    _tabsController.dispose();
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _refresh() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {});
  }

  Future<void> _toggle(String url) async {
    if (_writing) return;
    _writing = true;
    final next = {..._saved};
    if (!next.remove(url)) next.add(url);
    try {
      await HiveService.settingsBox.put(_storageKey, next.toList());
      if (mounted) setState(() => _saved = next);
    } on Exception {
      if (mounted) {
        AppToast.error(
          getLocalizedText(
            context,
            '收藏保存失败，请重试',
            'Could not save favorites. Please retry.',
          ),
        );
      }
    } finally {
      _writing = false;
    }
  }

  Future<void> _open(BookSite site) async {
    if (_opening) return;
    _opening = true;
    FocusScope.of(context).unfocus();
    try {
      if (site.opensOfficialApp) {
        await openWeReadApp(context);
        return;
      }
      await Navigator.of(
        context,
      ).push<void>(MaterialPageRoute(builder: (_) => SiteBrowser(site: site)));
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = isZhLocale(context);
    final paper = LibraryPanorama.paper(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final compact =
        media.viewInsets.bottom > 0 ||
        media.size.height < 540 ||
        media.textScaler.scale(27) > 34;
    return Scaffold(
      backgroundColor: paper,
      appBar: AppBar(
        toolbarHeight: compact ? 56 : 88,
        backgroundColor: paper,
        foregroundColor: LibraryPanorama.ink(context),
        scrolledUnderElevation: 0,
        centerTitle: false,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            AppLocalizations.of(context).get('home_quick_navigator'),
            style: LibraryPanorama.titleStyle(context),
          ),
        ),
        flexibleSpace: compact
            ? null
            : SafeArea(
                bottom: false,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: 134,
                    maxHeight: 134,
                    child: Image.asset(
                      '${BookSite.assets}/${dark ? 'night' : 'day'}.png',
                      width: double.infinity,
                      fit: BoxFit.fill,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
              ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: FutureBuilder<List<BookSite>>(
              future: _catalog,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const CircularProgressIndicator();
                }
                if (snapshot.hasError) {
                  return TextButton.icon(
                    onPressed: () {
                      final bundle = DefaultAssetBundle.of(context);
                      setState(() => _catalog = _load(bundle));
                    },
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(
                      zh ? '网站名单加载失败，点击重试' : 'Could not load sites. Retry',
                    ),
                  );
                }
                return _directory(snapshot.requireData, zh);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _directory(List<BookSite> sites, bool zh) {
    final index = _tabsController.index;
    final scoped = sites
        .where(
          (s) =>
              (!_official || s.official) &&
              switch (index) {
                0 => true,
                1 => _saved.contains(s.url),
                _ => s.group == _tabs[index],
              },
        )
        .toList();
    final query = _query.text.trim().toLowerCase();
    final visible = scoped.where((s) => s.matches(query)).toList();
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Material(
            color: cs.surface,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _query,
                    onChanged: (_) => _refresh(),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: zh
                          ? '搜索 ${scoped.length} 项资源'
                          : 'Search ${scoped.length} sites',
                      hintMaxLines: 1,
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _query.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: MaterialLocalizations.of(
                                context,
                              ).clearButtonTooltip,
                              onPressed: () {
                                _query.clear();
                                _refresh();
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                Semantics(
                  toggled: _official,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(64, 52),
                      shape: const RoundedRectangleBorder(),
                      backgroundColor: _official ? cs.primaryContainer : null,
                      foregroundColor: _official
                          ? cs.onPrimaryContainer
                          : cs.onSurfaceVariant,
                    ),
                    onPressed: () {
                      _official = !_official;
                      _refresh();
                    },
                    child: Text(zh ? '仅官方' : 'Official'),
                  ),
                ),
              ],
            ),
          ),
        ),
        TabBar(
          controller: _tabsController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelPadding: const EdgeInsets.symmetric(horizontal: 13),
          onTap: (_) => _refresh(),
          tabs: [for (final label in zh ? _tabs : _english) Tab(text: label)],
        ),
        Expanded(
          child: visible.isEmpty
              ? _empty(zh, index)
              : ListView.builder(
                  controller: _scroll,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 0, 10, 24),
                  itemCount: visible.length,
                  itemBuilder: (context, i) {
                    final site = visible[i];
                    final first = i == 0 || visible[i - 1].group != site.group;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (first)
                          Padding(
                            padding: const EdgeInsets.only(top: 20, bottom: 6),
                            child: Text(
                              zh
                                  ? _titles[site.group]!
                                  : _english[_tabs.indexOf(site.group)],
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    color: LibraryPanorama.ink(context),
                                  ),
                            ),
                          )
                        else
                          const Divider(height: 1),
                        SiteTile(
                          site: site,
                          saved: _saved.contains(site.url),
                          onOpen: () => _open(site),
                          onSave: () => _toggle(site.url),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _empty(bool zh, int index) {
    final message = index == 1 && _saved.isEmpty
        ? (zh ? '还没有收藏，点网站旁的星标即可收藏' : 'Tap the star next to a site to save it.')
        : _official && _query.text.isEmpty
        ? (zh
              ? '当前分类暂无中国官方资源'
              : 'No official Chinese resources in this category.')
        : (zh ? '当前分类没有匹配的网站' : 'No matching sites in this category.');
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(message, textAlign: TextAlign.center),
            TextButton(
              onPressed: () {
                _tabsController.animateTo(0);
                _official = false;
                _query.clear();
                _refresh();
              },
              child: Text(zh ? '查看全部网站' : 'View all sites'),
            ),
          ],
        ),
      ),
    );
  }
}
