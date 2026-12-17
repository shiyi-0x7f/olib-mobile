import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/feedback.dart';
import '../../providers/backend_auth_provider.dart';
import '../../providers/feedback_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/feedback_api.dart';
import '../../utils/locale_utils.dart' as locale_utils;
import '../../widgets/library_panorama.dart';
import 'widgets/feedback_form_widgets.dart';
import 'widgets/letter_stamp.dart';

class MyFeedbackScreen extends ConsumerWidget {
  const MyFeedbackScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zh = locale_utils.isZhLocale(context);
    final authorized = ref.watch(
      backendAuthProvider.select((auth) => auth.isAuthorized),
    );
    final fromForm =
        ModalRoute.of(context)?.settings.arguments == AppRoutes.feedback;

    void write() {
      if (fromForm) {
        Navigator.pop(context);
      } else {
        Navigator.pushReplacementNamed(context, AppRoutes.feedback);
      }
    }

    void login() => Navigator.pushNamed(context, AppRoutes.qrAuth);

    return Scaffold(
      backgroundColor: LibraryPanorama.paper(context),
      appBar: LibraryAppBar(
        title: zh ? '我的反馈' : 'My feedback',
        focus: -.34,
        actions: [
          IconButton(
            tooltip: zh ? '写反馈' : 'Write feedback',
            icon: const Icon(Icons.edit_outlined),
            onPressed: write,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: !authorized
                ? _Notice(
                    title: zh ? '登录后查看反馈进度' : 'Sign in to track your feedback',
                    action: zh ? '微信扫码登录' : 'Sign in with WeChat',
                    onPressed: login,
                  )
                : ref
                      .watch(myFeedbackProvider)
                      .when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (error, _) =>
                            _loadError(context, ref, zh, error, login),
                        data: (items) => _timeline(ref, zh, items, write),
                      ),
          ),
        ),
      ),
    );
  }

  Widget _loadError(
    BuildContext context,
    WidgetRef ref,
    bool zh,
    Object error,
    VoidCallback login,
  ) {
    final expired = error is FeedbackApiException && error.statusCode == 401;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FeedbackErrorBanner(
            isZh: zh,
            message: expired
                ? (zh ? '登录已失效，请重新扫码' : 'Session expired. Sign in again.')
                : (zh ? '暂时无法加载反馈记录' : 'Could not load feedback'),
            detail: '$error',
          ),
          const SizedBox(height: 16),
          FilledButton.tonal(
            onPressed: () async {
              if (expired) {
                await ref.read(backendAuthProvider.notifier).logout();
                if (context.mounted) login();
              } else {
                ref.invalidate(myFeedbackProvider);
              }
            },
            child: Text(
              expired ? (zh ? '重新扫码' : 'Sign in') : (zh ? '重试' : 'Retry'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _timeline(
    WidgetRef ref,
    bool zh,
    List<MyFeedbackItem> items,
    VoidCallback write,
  ) {
    final sorted = List.of(items)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return RefreshIndicator(
      onRefresh: () async {
        try {
          ref.invalidate(myFeedbackProvider);
          await ref.read(myFeedbackProvider.future);
        } catch (error) {
          // The provider's error branch renders the retry action.
          debugPrint('Feedback refresh failed: ${error.runtimeType}');
        }
      },
      child: sorted.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 62),
                  child: _Notice(
                    title: zh ? '还没有提交过反馈' : 'No feedback yet',
                    action: zh ? '写反馈' : 'Write feedback',
                    onPressed: write,
                  ),
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
              itemCount: sorted.length,
              itemBuilder: (context, index) {
                final item = sorted[index];
                final time = item.createdAt;
                final previous = index > 0 ? sorted[index - 1].createdAt : null;
                final newMonth =
                    previous == null ||
                    time.year != previous.year ||
                    time.month != previous.month;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (newMonth)
                      Padding(
                        padding: EdgeInsets.only(
                          top: index == 0 ? 0 : 18,
                          bottom: 8,
                        ),
                        child: Text(
                          zh
                              ? '${time.year} 年 ${time.month} 月'
                              : MaterialLocalizations.of(
                                  context,
                                ).formatMonthYear(time),
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                fontSize: 19,
                                color: LibraryPanorama.ink(context),
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    _FeedbackEntry(item: item, isZh: zh),
                  ],
                );
              },
            ),
    );
  }
}

class _FeedbackEntry extends StatelessWidget {
  const _FeedbackEntry({required this.item, required this.isZh});
  final MyFeedbackItem item;
  final bool isZh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final (label, color) = _status(theme);
    final type = findFeedbackOption(feedbackTypes, item.type);
    final area = findFeedbackOption(feedbackAreas, item.area);
    final d = item.createdAt;
    final date =
        '${_two(d.month)}.${_two(d.day)}  ${_two(d.hour)}:${_two(d.minute)}';
    final meta = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: .08),
              shape: BoxShape.circle,
            ),
            child: Icon(
              area?.icon ?? Icons.mail_outline_rounded,
              size: 18,
              color: cs.primary,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      area?.label(isZh) ?? item.area,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, size: 6, color: color),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            label,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SelectableText(
                  item.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: LibraryPanorama.ink(context),
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 12,
                  runSpacing: 3,
                  children: [
                    Text(type?.label(isZh) ?? item.type, style: meta),
                    Text('v${item.appVersion}', style: meta),
                    Text(date, style: meta),
                  ],
                ),
                const SizedBox(height: 18),
                Divider(
                  height: 1,
                  color: cs.outlineVariant.withValues(alpha: .65),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  (String, Color) _status(ThemeData theme) {
    final dark = theme.brightness == Brightness.dark;
    final success = dark ? const Color(0xff83d6b5) : const Color(0xff167453);
    final pending = dark ? const Color(0xffffcc8d) : const Color(0xff965616);
    final info = theme.colorScheme.primary;
    final muted = theme.colorScheme.onSurfaceVariant;
    final fixed = item.fixedInVersion;
    switch (item.issueStatus) {
      case 'fixed':
        if (fixed != null && fixed.isNotEmpty) {
          return (isZh ? '已修复于 v$fixed' : 'Fixed in v$fixed', success);
        }
        return (isZh ? '已修复' : 'Fixed', success);
      case 'planned':
        return (isZh ? '已排期' : 'Planned', info);
      case 'in_progress':
        return (isZh ? '修复中' : 'In progress', info);
    }
    return switch (item.status) {
      'new' => (isZh ? '待处理' : 'Received', pending),
      'triaged' => (isZh ? '已确认' : 'Confirmed', info),
      'resolved' => (isZh ? '已解决' : 'Resolved', success),
      'wont_fix' => (isZh ? '暂不处理' : "Won't fix", muted),
      _ => (isZh ? '已关闭' : 'Closed', muted),
    };
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.title,
    required this.action,
    required this.onPressed,
  });
  final String title, action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const LetterStamp(),
        const SizedBox(height: 18),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 18),
        FilledButton.tonal(onPressed: onPressed, child: Text(action)),
      ],
    ),
  );
}
