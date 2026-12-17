import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/domain_provider.dart';
import '../../../providers/speed_test_provider.dart';
import '../../../theme/app_colors.dart';
import '../../../utils/locale_utils.dart' as locale_utils;
import '../../../widgets/domain_selector.dart';
import '../../../widgets/preference_list.dart';

/// Only show the selected line number and speed, never the underlying domain.
class NetworkSection extends ConsumerWidget {
  const NetworkSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final zh = locale_utils.isZhLocale(context);
    final domain = ref.watch(domainProvider);
    final idx = ref.watch(domainListProvider).indexOf(domain);
    final speed = ref.watch(speedTestProvider);
    final latency = speed.results
        .where((r) => r.domain == domain)
        .firstOrNull
        ?.latencyMs;
    final line = idx < 0
        ? (zh ? '自定义线路' : 'Custom line')
        : (zh ? '线路 ${idx + 1}' : 'Line ${idx + 1}');
    final cs = Theme.of(context).colorScheme;
    final (status, color) = switch (domainLatencyStatus(latency)) {
      DomainLatencyStatus.untested => (
        speed.testing ? (zh ? '测速中' : 'Testing') : (zh ? '未测速' : 'Untested'),
        cs.onSurfaceVariant,
      ),
      DomainLatencyStatus.unavailable => (zh ? '不可用' : 'Unavailable', cs.error),
      DomainLatencyStatus.normal => ('${latency}ms', AppColors.success),
      DomainLatencyStatus.slow => ('${latency}ms', AppColors.warning),
    };

    return PreferenceTile(
      icon: Icons.public_rounded,
      title: t.get('network_line'),
      value: Wrap(
        spacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(line),
          Icon(Icons.circle, color: color, size: 7),
          Text(status),
        ],
      ),
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => const DomainSelectionDialog(),
      ),
    );
  }
}
