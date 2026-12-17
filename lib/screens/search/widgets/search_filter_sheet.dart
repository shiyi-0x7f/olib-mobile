import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../l10n/app_localizations.dart';
import '../../../search/search_source.dart';
import '../../../widgets/library_panorama.dart';

class SearchFilterSheet extends StatefulWidget {
  final List<SearchFilterGroup> groups;
  final SearchFilterValues draft;

  const SearchFilterSheet({
    super.key,
    required this.groups,
    required this.draft,
  });

  @override
  State<SearchFilterSheet> createState() => _SearchFilterSheetState();
}

class _SearchFilterSheetState extends State<SearchFilterSheet> {
  final _from = TextEditingController();
  final _to = TextEditingController();
  bool get _zh => Localizations.localeOf(context).languageCode == 'zh';
  String? _error;
  final _lookup = TextEditingController();
  final _scroll = ScrollController();
  String? _editing;

  @override
  void initState() {
    super.initState();
    for (final g in widget.groups.where((g) => g.yearRange)) {
      final range = widget.draft[g.id]?.split('-');
      _from.text = range?.first ?? '';
      _to.text = range?.last ?? '';
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _lookup.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  void _reset() => setState(() {
    FocusScope.of(context).unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _editing = null;
    for (final g in widget.groups) {
      widget.draft[g.id] = g.defaultValue;
    }
    _lookup.clear();
    _from.clear();
    _to.clear();
    _error = null;
  });

  void _pick(SearchFilterGroup g, String? value) => setState(() {
    final current = widget.draft[g.id];
    if (g.multi && value != null) {
      final items = current?.split(',').toSet() ?? <String>{};
      if (!items.remove(value)) items.add(value);
      widget.draft[g.id] = items.isEmpty ? null : items.join(',');
    } else {
      widget.draft[g.id] = value;
      if (!g.multi &&
          g.display != SearchFilterDisplay.direction &&
          g.display != SearchFilterDisplay.toggle) {
        _editing = null;
      }
    }
  });

  void _validate() {
    final from = int.tryParse(_from.text);
    final to = int.tryParse(_to.text);
    setState(() {
      _error = null;
      if (from == 0 || to == 0) {
        _error = _zh ? '年份应大于 0' : 'Use a year greater than zero';
      } else if (from != null && to != null && from > to) {
        _error = _zh ? '起始年份不能晚于结束年份' : 'Start year must precede end year';
      }
    });
  }

  void _apply() {
    for (final g in widget.groups) {
      if (g.yearRange) {
        widget.draft[g.id] = _from.text.isEmpty && _to.text.isEmpty
            ? null
            : '${_from.text}-${_to.text}';
      }
    }
    Navigator.pop(context, true);
  }

  Widget _yearField(TextEditingController controller, String hint) => Expanded(
    child: TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      textInputAction: controller == _from
          ? TextInputAction.next
          : TextInputAction.done,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(4),
      ],
      decoration: InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: _zh ? '清除$hint' : 'Clear $hint',
                icon: const Icon(Icons.cancel_outlined, size: 18),
                onPressed: () {
                  controller.clear();
                  _validate();
                },
              ),
      ),
      onChanged: (_) => _validate(),
    ),
  );

  Widget _years() {
    final now = DateTime.now().year;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          children: [
            for (final years in [1, 3, 5, 10])
              _option(
                years == 1
                    ? (_zh ? '今年' : 'This year')
                    : (_zh ? '近$years年' : '$years years'),
                _from.text == (now - years + 1).toString() &&
                    _to.text == now.toString(),
                () {
                  FocusScope.of(context).unfocus();
                  final active =
                      _from.text == (now - years + 1).toString() &&
                      _to.text == now.toString();
                  _from.text = active ? '' : (now - years + 1).toString();
                  _to.text = active ? '' : now.toString();
                  _validate();
                  setState(() => _editing = null);
                },
              ),
          ],
        ),
        Row(
          children: [
            _yearField(_from, _zh ? '起始年份' : 'From'),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text('–'),
            ),
            _yearField(_to, _zh ? '结束年份' : 'To'),
          ],
        ),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }

  Widget _option(String label, bool selected, VoidCallback onTap) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: selected ? cs.primary : cs.onSurfaceVariant,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          minimumSize: const Size(60, 46),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: onTap,
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            decoration: selected ? TextDecoration.underline : null,
            decorationColor: cs.primary,
          ),
        ),
      ),
    );
  }

  Widget _editor(SearchFilterGroup group) {
    if (group.yearRange) return _years();
    final value = widget.draft[group.id] ?? group.defaultValue;
    final selected = value?.split(',') ?? const <String>[];
    final searchable = group.multi && group.options.length > 12;
    if (!searchable) {
      final sort = group.display == SearchFilterDisplay.sort;
      return LayoutBuilder(
        builder: (context, constraints) {
          final minWidth = MediaQuery.textScalerOf(
            context,
          ).scale(_zh ? 86 : 112);
          final columns = (constraints.maxWidth / minWidth).floor().clamp(1, 3);
          return Wrap(
            children: [
              for (final o in group.options)
                SizedBox(
                  width: sort ? constraints.maxWidth / columns : null,
                  child: _option(
                    o.label,
                    group.multi ? selected.contains(o.value) : o.value == value,
                    () => _pick(group, o.value),
                  ),
                ),
            ],
          );
        },
      );
    }
    final query = _lookup.text.trim().toLowerCase();
    final options = group.options
        .where(
          (o) =>
              o.value != null &&
              (o.label.toLowerCase().contains(query) ||
                  o.value!.toLowerCase().contains(query)),
        )
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            controller: _lookup,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: _zh ? '搜索语言名称' : 'Search languages',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).deleteButtonTooltip,
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () => setState(_lookup.clear),
                    ),
            ),
          ),
        ),
        if (options.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              _zh ? '未找到匹配的语言' : 'No matching languages',
              textAlign: TextAlign.center,
            ),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 202),
            child: ListView.builder(
              key: ValueKey(query),
              primary: false,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: options.length,
              itemBuilder: (context, i) {
                final o = options[i];
                return CheckboxListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  value: selected.contains(o.value),
                  title: Text(o.label, style: const TextStyle(fontSize: 15)),
                  onChanged: (_) => _pick(group, o.value),
                );
              },
            ),
          ),
      ],
    );
  }

  String _summary(SearchFilterGroup g) {
    if (g.yearRange) {
      final start = _from.text;
      final end = _to.text;
      if (start.isEmpty && end.isEmpty) return _zh ? '不限' : 'Any';
      if (start == end) return start;
      if (start.isEmpty) return _zh ? '截至 $end 年' : 'Until $end';
      if (end.isEmpty) return _zh ? '$start 年起' : 'From $start';
      return '$start – $end';
    }
    final value = widget.draft[g.id] ?? g.defaultValue;
    if (g.multi && value == null) return _zh ? '不限' : 'Any';
    return g.labelOf(value);
  }

  void _open(SearchFilterGroup g) {
    if (_error != null) {
      _showError();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _lookup.clear();
      _editing = _editing == g.id ? null : g.id;
    });
  }

  void _clearGroup(SearchFilterGroup g) {
    if (g.yearRange) {
      _from.clear();
      _to.clear();
      _validate();
    } else {
      _pick(g, null);
    }
  }

  Widget _direction(SearchFilterGroup g) {
    final current = widget.draft[g.id] ?? g.defaultValue;
    final next = g.options.firstWhere((o) => o.value != current);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 1,
          height: 16,
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
        Tooltip(
          message: '${g.title} · ${next.label}',
          child: TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.only(left: 12, right: 2),
            ),
            icon: const Icon(Icons.swap_vert_rounded, size: 19),
            label: Text(g.labelOf(current)),
            onPressed: () => _pick(g, next.value),
          ),
        ),
      ],
    );
  }

  final _yearKey = GlobalKey();
  void _showError() {
    final target = _yearKey.currentContext;
    if (target != null) Scrollable.ensureVisible(target, alignment: .5);
  }

  Widget _row(SearchFilterGroup g, SearchFilterGroup? direction) {
    final cs = Theme.of(context).colorScheme;
    final open = g.id == _editing;
    final active = g.yearRange
        ? _from.text.isNotEmpty || _to.text.isNotEmpty
        : (widget.draft[g.id] ?? g.defaultValue) != g.defaultValue;
    final toggle = g.display == SearchFilterDisplay.toggle;
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 210);
    void flip() => _pick(g, active ? g.defaultValue : g.options.last.value);
    return Column(
      key: ValueKey(g.id),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: toggle ? flip : () => _open(g),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Row(
                    children: [
                      if (g.icon != null) ...[
                        Icon(
                          g.icon,
                          size: 20,
                          color: open
                              ? cs.primary
                              : LibraryPanorama.ink(
                                  context,
                                ).withValues(alpha: .6),
                        ),
                        const SizedBox(width: 13),
                      ],
                      Flexible(
                        flex: 4,
                        fit: FlexFit.tight,
                        child: Text(
                          g.title,
                          style: TextStyle(
                            color: LibraryPanorama.ink(context),
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (toggle)
                        Switch.adaptive(value: active, onChanged: (_) => flip())
                      else ...[
                        const SizedBox(width: 6),
                        Flexible(
                          flex: 5,
                          fit: FlexFit.tight,
                          child: Text(
                            _summary(g),
                            textAlign: TextAlign.end,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: active
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: active || open
                                  ? cs.primary
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        AnimatedRotation(
                          turns: open ? .5 : 0,
                          duration: motion,
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: open
                                ? cs.primary
                                : cs.onSurfaceVariant.withValues(alpha: .72),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (g.display == SearchFilterDisplay.sort && direction != null) ...[
              const SizedBox(width: 10),
              _direction(direction),
            ],
            if (open && (g.multi || g.yearRange) && active)
              IconButton(
                tooltip: _zh ? '清空${g.title}' : 'Clear ${g.title}',
                onPressed: () => _clearGroup(g),
                icon: Icon(
                  Icons.cancel_outlined,
                  color: cs.onSurfaceVariant,
                  size: 18,
                ),
              ),
          ],
        ),
        Builder(
          builder: (slot) => AnimatedSize(
            duration: motion,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            onEnd: open
                ? () => Scrollable.ensureVisible(
                    slot,
                    alignmentPolicy:
                        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
                    duration: motion,
                    curve: Curves.easeOut,
                  )
                : null,
            child: open
                ? Container(
                    key: g.yearRange ? _yearKey : null,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _editor(g),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }

  Widget _header() {
    final paper = LibraryPanorama.paper(context);
    return Stack(
      children: [
        Positioned.fill(
          child: Stack(
            fit: StackFit.expand,
            children: [
              const LibraryPanorama(focus: .78),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      paper,
                      paper.withValues(alpha: .86),
                      paper.withValues(alpha: .08),
                      paper.withValues(alpha: .80),
                    ],
                    stops: const [0, .29, .72, 1],
                  ),
                ),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.topCenter,
          child: Container(
            margin: const EdgeInsets.only(top: 10),
            width: 32,
            height: 4,
            decoration: BoxDecoration(
              color: LibraryPanorama.ink(context).withValues(alpha: .15),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 12, 18),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _zh ? '筛选' : 'Search filters',
                  style: LibraryPanorama.titleStyle(
                    context,
                  ).copyWith(fontSize: 25),
                ),
              ),
              IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                icon: const Icon(Icons.close_rounded, size: 22),
                color: LibraryPanorama.ink(context),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final direction = widget.groups
        .where((g) => g.display == SearchFilterDisplay.direction)
        .firstOrNull;
    final groups = widget.groups
        .where((g) => g.display != SearchFilterDisplay.direction)
        .toList();
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Material(
        color: LibraryPanorama.paper(context),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .88,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (keyboard == 0) _header(),
                Flexible(
                  child: SingleChildScrollView(
                    controller: _scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 4,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (index, group) in groups.indexed) ...[
                          if (index > 0)
                            Divider(
                              height: 1,
                              indent: 33,
                              color: cs.outlineVariant.withValues(alpha: .40),
                            ),
                          _row(group, direction),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 24, 18),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: _reset,
                        style: TextButton.styleFrom(
                          foregroundColor: cs.onSurfaceVariant,
                          minimumSize: const Size(76, 48),
                        ),
                        child: Text(t.get('search_filter_reset')),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: _error == null ? _apply : null,
                          child: Text(_zh ? '应用筛选' : 'Apply filters'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
