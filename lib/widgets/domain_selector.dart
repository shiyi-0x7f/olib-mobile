import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/domain_provider.dart';
import '../providers/speed_test_provider.dart';
import 'library_dialog.dart';
import 'library_panorama.dart';
import 'library_sheet_header.dart';

class DomainSelector extends ConsumerWidget {
  final bool compact;
  final Color? color;

  const DomainSelector({super.key, this.compact = false, this.color});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentDomain = ref.watch(domainProvider);
    final domains = ref.watch(domainListProvider);

    // Find line number for current domain
    final idx = domains.indexOf(currentDomain);
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final label = idx >= 0
        ? '${zh ? "线路" : "Line"} ${idx + 1}'
        : (zh ? '自定义' : 'Custom');

    if (compact) {
      return IconButton(
        icon: const Icon(Icons.dns_outlined),
        color: color ?? Theme.of(context).colorScheme.onSurface,
        tooltip: zh ? '切换线路（$label）' : 'Switch Network ($label)',
        onPressed: () => _showDialog(context),
      );
    }

    return InkWell(
      onTap: () => _showDialog(context),
      borderRadius: BorderRadius.circular(30),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: (color ?? Theme.of(context).colorScheme.primary).withValues(
            alpha: 0.1,
          ),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: (color ?? Theme.of(context).colorScheme.primary).withValues(
              alpha: 0.3,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.dns_outlined,
              size: 18,
              color: color ?? Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: color ?? Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.arrow_drop_down,
              color: color ?? Theme.of(context).colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }

  void _showDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => const DomainSelectionDialog(),
    );
  }
}

class DomainSelectionDialog extends ConsumerWidget {
  const DomainSelectionDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentDomain = ref.watch(domainProvider);
    final domains = ref.watch(domainListProvider);
    final speedState = ref.watch(speedTestProvider);
    final locale = Localizations.localeOf(context).languageCode;
    final isZh = locale == 'zh';

    final cs = Theme.of(context).colorScheme;
    final results = [...speedState.results];
    final index = results.indexWhere((r) => r.domain == currentDomain);
    if (index > 0) results.insert(0, results.removeAt(index));
    final testing = speedState.testing;
    final tested = speedState.testedCount;
    final total = results.length;
    final status = testing
        ? (isZh ? '测速中  $tested / $total' : 'Testing  $tested / $total')
        : tested == 0
        ? (isZh ? '共 $total 条线路' : '$total lines')
        : speedState.onlineCount == 0
        ? (isZh ? '暂无可用线路' : 'No lines available')
        : (isZh
              ? '${speedState.onlineCount} 条可用'
              : '${speedState.onlineCount} available');
    return Dialog(
      clipBehavior: Clip.antiAlias,
      backgroundColor: LibraryPanorama.paper(context),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      constraints: const BoxConstraints(maxWidth: 440),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .82,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LibrarySheetHeader(title: isZh ? '选择线路' : 'Select network'),
            Flexible(
              child: CustomScrollView(
                shrinkWrap: true,
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            status,
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (testing && total > 0)
                            LinearProgressIndicator(
                              value: tested / total,
                              minHeight: 2,
                            )
                          else
                            Divider(height: 2, color: cs.outlineVariant),
                        ],
                      ),
                    ),
                  ),
                  if (index < 0)
                    SliverToBoxAdapter(
                      child: _line(
                        context,
                        ref,
                        DomainTestResult(currentDomain),
                        isZh ? '自定义线路' : 'Custom line',
                        true,
                        false,
                        isZh,
                        custom: true,
                      ),
                    ),
                  SliverList.builder(
                    itemCount: total,
                    itemBuilder: (_, i) {
                      final result = results[i];
                      final n = domains.indexOf(result.domain) + 1;
                      return _line(
                        context,
                        ref,
                        result,
                        isZh ? '线路 $n' : 'Line $n',
                        result.domain == currentDomain,
                        testing,
                        isZh,
                      );
                    },
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: cs.outlineVariant),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => _custom(
                        context,
                        ref,
                        isZh,
                        index < 0 ? currentDomain : '',
                      ),
                      child: Text(
                        isZh ? '自定义线路' : 'Custom line',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: testing || total == 0
                          ? null
                          : () =>
                                ref.read(speedTestProvider.notifier).runTest(),
                      child: Text(
                        isZh ? '重新测速' : 'Re-test',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(
    BuildContext context,
    WidgetRef ref,
    DomainTestResult result,
    String title,
    bool selected,
    bool testing,
    bool zh, {
    bool custom = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    final status = domainLatencyStatus(result.latencyMs);
    final (value, icon, color) = switch (status) {
      DomainLatencyStatus.untested => (
        custom
            ? ''
            : testing
            ? (zh ? '测速中' : 'Testing')
            : (zh ? '未测速' : 'Untested'),
        Icons.more_horiz,
        cs.onSurfaceVariant,
      ),
      DomainLatencyStatus.unavailable => (
        zh ? '不可用' : 'Offline',
        Icons.signal_wifi_off_outlined,
        cs.onSurfaceVariant,
      ),
      DomainLatencyStatus.normal => (
        '${result.latencyMs} ms',
        Icons.signal_cellular_alt_rounded,
        cs.primary,
      ),
      DomainLatencyStatus.slow => (
        '${result.latencyMs} ms',
        Icons.signal_cellular_alt_1_bar_rounded,
        cs.onSurfaceVariant,
      ),
    };
    return Semantics(
      selected: selected,
      child: InkWell(
        onTap: () {
          if (!selected) {
            ref.read(domainProvider.notifier).setDomain(result.domain);
          }
          Navigator.pop(context);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 20,
                color: selected ? cs.primary : cs.outline,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      selected ? '$title  ·  ${zh ? "当前" : "Current"}' : title,
                      style: TextStyle(
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected ? cs.primary : cs.onSurface,
                        fontSize: 15,
                      ),
                    ),
                    if (!custom)
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: value),
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: Icon(icon, size: 16, color: color),
                              ),
                            ),
                          ],
                        ),
                        style: TextStyle(color: color, fontSize: 13),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _custom(
    BuildContext context,
    WidgetRef ref,
    bool zh,
    String initial,
  ) async {
    final form = GlobalKey<FormState>();
    var value = initial;
    final domain = await showLibraryDialog<String>(
      context,
      builder: (ctx) {
        void save() {
          if (form.currentState!.validate()) Navigator.pop(ctx, value);
        }

        return LibraryDialog(
          title: zh ? '自定义线路' : 'Custom line',
          content: Form(
            key: form,
            child: TextFormField(
              initialValue: initial,
              autofocus: true,
              autocorrect: false,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: zh ? '域名地址' : 'Domain',
                hintText: 'example.com',
              ),
              onChanged: (v) => value = v.trim(),
              onFieldSubmitted: (_) => save(),
              validator: (_) {
                final uri = Uri.tryParse(
                  value.contains('://') ? value : 'https://$value',
                );
                return uri == null ||
                        !['https', 'http'].contains(uri.scheme) ||
                        uri.host.isEmpty ||
                        uri.userInfo.isNotEmpty ||
                        uri.hasQuery ||
                        uri.hasFragment ||
                        (uri.path.isNotEmpty && uri.path != '/') ||
                        value.contains(RegExp(r'\s'))
                    ? (zh ? '请输入有效域名' : 'Enter a valid domain')
                    : null;
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(zh ? '取消' : 'Cancel'),
            ),
            FilledButton(onPressed: save, child: Text(zh ? '保存' : 'Save')),
          ],
        );
      },
    );
    if (!context.mounted || domain == null) return;
    ref.read(domainProvider.notifier).setCustomDomain(domain);
    Navigator.pop(context);
  }
}
