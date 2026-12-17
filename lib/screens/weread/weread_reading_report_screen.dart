import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/weread_provider.dart';
import '../../services/weread/weread_models.dart';
import '../../utils/share_utils.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/library_panorama.dart';
import 'reading_series.dart';
import 'widgets/reading_poster.dart';

/// Creates a local image from the user's reading statistics. No article or book
/// content is fetched for this report.
class WereadReadingReportScreen extends ConsumerStatefulWidget {
  const WereadReadingReportScreen({super.key});

  @override
  ConsumerState<WereadReadingReportScreen> createState() =>
      _WereadReadingReportScreenState();
}

class _WereadReadingReportScreenState
    extends ConsumerState<WereadReadingReportScreen> {
  final _posterKey = GlobalKey();
  final _nameController = TextEditingController();
  String _mode = 'weekly';
  bool? _nightChoice;
  bool get _dark =>
      _nightChoice ?? Theme.of(context).brightness == Brightness.dark;
  bool _showBook = false;
  bool _sharing = false;
  ReadDataResponse? _data;
  ReadingSeries? _series;
  int _request = 0;
  bool _loading = true;
  bool _failed = false;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
    _nameController.addListener(_refreshName);
  }

  @override
  void dispose() {
    _nameController.removeListener(_refreshName);
    _nameController.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _refreshName() => setState(() {});

  Future<void> _load() async {
    final request = ++_request;
    final mode = _mode;
    try {
      final api = ref.read(wereadApiProvider);
      if (api == null) throw StateError('Connect WeRead first');
      final data = await api.readDataDetail(mode: mode);
      if (!mounted || request != _request) return;
      final series = ReadingSeries.fromReport(data, mode);
      setState(() {
        _data = data;
        _series = series;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      debugPrint('Reading report unavailable: ${error.runtimeType}');
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _selectMode(String mode) {
    if (_sharing || (mode == _mode && !_failed)) return;
    setState(() {
      if (mode != _mode) _showBook = false;
      _mode = mode;
      _loading = true;
      _failed = false;
    });
    _load();
  }

  Future<void> _share() async {
    if (_sharing || _loading || _failed || _data == null) return;
    FocusScope.of(context).unfocus();
    setState(() => _sharing = true);
    try {
      // Ensure the selected landscape is decoded and scrubber overlays are gone.
      Object? loadError;
      await precacheImage(
        ReadingPoster.landscape(_dark),
        context,
        onError: (error, _) => loadError = error,
      );
      if (loadError != null) throw StateError('Landscape unavailable');
      if (!mounted) return;
      if (_scroll.hasClients) _scroll.jumpTo(0);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      await ShareUtils.captureAndShare(
        _posterKey,
        filePrefix: 'olib_weread_report',
      );
    } catch (error) {
      debugPrint('Failed to share WeRead report: ${error.runtimeType}');
      if (mounted) {
        AppToast.error(
          AppLocalizations.of(context).get('weread_report_share_failed'),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  String? get _topBook {
    final first = _data?.readLongest?.firstOrNull;
    final info = first?['book'] ?? first?['albumInfo'];
    if (info is! Map || info['secret'] == 1 || first?['secret'] == 1) {
      return null;
    }
    final title = info['title']?.toString().trim();
    return title == null || title.isEmpty ? null : title;
  }

  Widget _periods(AppLocalizations t) {
    final colors = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Row(
      children: [
        for (final (mode, label) in const [
          ('weekly', 'weread_report_week'),
          ('monthly', 'weread_report_month'),
          ('annually', 'weread_report_year'),
        ])
          Expanded(
            child: Semantics(
              selected: mode == _mode,
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _sharing ? null : () => _selectMode(mode),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          t.get(label),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: mode == _mode
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: mode == _mode
                                ? LibraryPanorama.ink(context)
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    AnimatedContainer(
                      duration: reduced
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      height: 3,
                      width: mode == _mode ? 22 : 0,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 7),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _appearance(AppLocalizations t) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (final night in [false, true])
          Expanded(
            child: Semantics(
              selected: night == _dark,
              child: TextButton.icon(
                icon: Icon(
                  night ? Icons.dark_mode_outlined : Icons.wb_sunny_outlined,
                  size: 18,
                ),
                label: Text(
                  t.get(night ? 'weread_report_night' : 'weread_report_paper'),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: _dark == night
                      ? cs.primary
                      : cs.onSurfaceVariant,
                  backgroundColor: _dark == night
                      ? cs.primary.withValues(alpha: .09)
                      : null,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                ),
                onPressed: () => setState(() => _nightChoice = night),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final data = _data;
    final book = _topBook;
    final ready = data != null && !_failed && !_loading;
    return Scaffold(
      backgroundColor: LibraryPanorama.paper(context),
      appBar: LibraryAppBar(
        title: t.get('weread_report_title'),
        compact: true,
        focus: .28,
        actions: [
          IconButton(
            tooltip: t.get('weread_report_share'),
            onPressed: ready && !_sharing ? _share : null,
            icon: _sharing
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.ios_share_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              MediaQuery.paddingOf(context).bottom + 20,
            ),
            children: [
              _periods(t),
              const SizedBox(height: 10),
              if (_failed)
                SizedBox(
                  height: 330,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.cloud_off_outlined, size: 35),
                      const SizedBox(height: 14),
                      Text(t.get('weread_report_load_failed')),
                      TextButton(
                        onPressed: () => _selectMode(_mode),
                        child: Text(t.get('weread_retry')),
                      ),
                    ],
                  ),
                )
              else if (data == null)
                const AspectRatio(
                  aspectRatio: .75,
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                Stack(
                  alignment: Alignment.center,
                  children: [
                    IgnorePointer(
                      ignoring: !ready || _sharing,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(19),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x18224276),
                              blurRadius: 18,
                              offset: Offset(0, 7),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(19),
                          child: AspectRatio(
                            aspectRatio: .75,
                            child: FittedBox(
                              child: RepaintBoundary(
                                key: _posterKey,
                                child: MediaQuery.withNoTextScaling(
                                  child: ReadingPoster(
                                    data: data,
                                    series: _series!,
                                    night: _dark,
                                    name: _nameController.text.trim(),
                                    book: _showBook ? book : null,
                                    exporting: _sharing,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_loading)
                      Positioned.fill(
                        child: ColoredBox(
                          color: LibraryPanorama.paper(
                            context,
                          ).withValues(alpha: .65),
                          child: const Center(
                            child: CircularProgressIndicator(),
                          ),
                        ),
                      ),
                  ],
                ),
                if (_series!.peak > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.swipe_outlined,
                          size: 15,
                          color: cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            t.get('report_scrub'),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                AbsorbPointer(
                  absorbing: _sharing || _loading,
                  child: Column(
                    children: [
                      _appearance(t),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _nameController,
                        maxLength: 24,
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          hintText: t.get('weread_report_name'),
                          counterText: '',
                          prefixIcon: const Icon(Icons.edit_outlined, size: 19),
                          suffixIcon: _nameController.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: t.get('clear'),
                                  onPressed: _nameController.clear,
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                ),
                        ),
                      ),
                      if (book != null)
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            t.get('weread_report_show_book'),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          value: _showBook,
                          onChanged: (value) =>
                              setState(() => _showBook = value),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
