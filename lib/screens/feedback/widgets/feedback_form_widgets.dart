import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/feedback.dart';
import '../../../widgets/app_toast.dart';
import '../../../widgets/library_panorama.dart';

/// An inline field keeps the full catalogue out of the writing area.
class FeedbackPicker extends StatelessWidget {
  const FeedbackPicker({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.isZh,
    required this.onChanged,
    this.invalid = false,
    this.optional = false,
  });

  final String label;
  final List<FeedbackOption> options;
  final String? value;
  final bool isZh;
  final bool invalid;
  final bool optional;
  final ValueChanged<String?> onChanged;

  Future<void> _choose(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: LibraryPanorama.paper(context),
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return SafeArea(
          top: false,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Text(
                  label,
                  style: Theme.of(
                    ctx,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              for (final option in options)
                ListTile(
                  selected: option.value == value,
                  leading: Icon(option.icon, size: 21),
                  title: Text(option.label(isZh)),
                  subtitle: option.hint(isZh) == null
                      ? null
                      : Text(option.hint(isZh)!),
                  trailing: option.value == value
                      ? Icon(Icons.check_rounded, color: cs.primary)
                      : null,
                  onTap: () => Navigator.pop(ctx, option.value),
                ),
              if (optional && value != null)
                TextButton(
                  onPressed: () => Navigator.pop(ctx, ''),
                  child: Text(isZh ? '清除选择' : 'Clear selection'),
                ),
            ],
          ),
        );
      },
    );
    if (chosen != null && context.mounted) {
      onChanged(chosen.isEmpty ? null : chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final option = value == null ? null : findFeedbackOption(options, value!);
    final cs = Theme.of(context).colorScheme;
    final color = invalid
        ? cs.error
        : option == null
        ? cs.onSurfaceVariant
        : cs.primary;
    final title = option?.label(isZh) ?? label;
    return Semantics(
      button: true,
      label: option == null ? null : label,
      child: InkWell(
        onTap: () => _choose(context),
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (optional) ...[
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 14),
                  ),
                ),
                const Spacer(),
              ],
              if (!optional) ...[
                Icon(
                  option?.icon ??
                      (options == feedbackTypes
                          ? Icons.sell_outlined
                          : Icons.layers_outlined),
                  size: 18,
                  color: color,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  optional && option == null
                      ? (isZh ? '选填' : 'Optional')
                      : title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(Icons.expand_more_rounded, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

class DiagnosticsConsentTile extends StatelessWidget {
  const DiagnosticsConsentTile({
    super.key,
    required this.value,
    required this.diagnostics,
    required this.isZh,
    required this.onChanged,
  });
  final bool value;
  final DeviceDiagnostics? diagnostics;
  final bool isZh;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final summary = diagnostics?.summary ?? '';
    return SwitchListTile.adaptive(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      title: Text(
        isZh ? '附带设备信息' : 'Include device information',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      subtitle: Text(
        summary.isNotEmpty
            ? summary
            : diagnostics == null
            ? (isZh ? '正在读取设备信息' : 'Checking device information')
            : (isZh ? '未获取到设备型号或系统版本' : 'Device model and OS unavailable'),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      value: value && summary.isNotEmpty,
      onChanged: summary.isEmpty ? null : onChanged,
    );
  }
}

class FeedbackErrorBanner extends StatelessWidget {
  final String message;
  final String? detail;
  final bool isZh;
  final VoidCallback? onDismiss;

  const FeedbackErrorBanner({
    super.key,
    required this.message,
    this.detail,
    required this.isZh,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final info = detail;
    return Material(
      color: cs.errorContainer.withValues(alpha: .46),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: TextStyle(color: cs.onErrorContainer),
                ),
              ),
            ),
            if (info != null)
              IconButton(
                tooltip: isZh ? '复制错误详情' : 'Copy error details',
                icon: const Icon(Icons.copy_outlined, size: 18),
                onPressed: () async {
                  try {
                    await Clipboard.setData(
                      ClipboardData(text: '$message\n$info'),
                    );
                    AppToast.success(isZh ? '已复制' : 'Copied');
                  } on PlatformException {
                    AppToast.error(isZh ? '复制失败' : 'Could not copy');
                  }
                },
              ),
            if (onDismiss != null)
              IconButton(
                tooltip: isZh ? '关闭' : 'Dismiss',
                icon: const Icon(Icons.close_rounded, size: 19),
                onPressed: onDismiss,
              ),
          ],
        ),
      ),
    );
  }
}
