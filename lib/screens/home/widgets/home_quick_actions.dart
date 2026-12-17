import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/weread_provider.dart';
import '../../../routes/app_routes.dart';
import '../../../widgets/quick_actions.dart';
import '../../book_navigator/book_navigator_screen.dart';
import '../../weread/weread_reading_report_screen.dart';

class HomeQuickActions extends ConsumerWidget {
  final VoidCallback onOpenPrescriber;
  final VoidCallback onOpenWeread;

  const HomeQuickActions({
    super.key,
    required this.onOpenPrescriber,
    required this.onOpenWeread,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final nav = Navigator.of(context);

    void openReport() {
      // 没连微信读书时进微信读书页，那里有连接引导
      final connected = ref.read(wereadConnectionProvider).valueOrNull == true;
      if (connected) {
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => const WereadReadingReportScreen(),
          ),
        );
      } else {
        onOpenWeread();
      }
    }

    final items = [
      QuickAction(
        Icons.auto_awesome,
        t.get('home_quick_ai'),
        onOpenPrescriber,
        highlight: true,
      ),
      QuickAction(
        Icons.language_rounded,
        t.get('home_quick_navigator'),
        () => nav.push(
          MaterialPageRoute<void>(builder: (_) => const BookNavigatorScreen()),
        ),
      ),
      QuickAction(
        Icons.laptop_chromebook_rounded,
        t.get('desktop_link_title'),
        () => nav.pushNamed(AppRoutes.desktopLink),
      ),
      QuickAction(
        Icons.insights_rounded,
        t.get('home_quick_report'),
        openReport,
      ),
    ];

    return QuickActions(items: items);
  }
}
