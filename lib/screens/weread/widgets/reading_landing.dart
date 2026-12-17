import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../widgets/library_panorama.dart';

/// The disconnected tab keeps its own title and never starts login automatically.
class ReadingLanding extends StatelessWidget {
  const ReadingLanding({super.key, required this.onConnect});
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final height = (MediaQuery.sizeOf(context).height * .44).clamp(
      245.0,
      415.0,
    );
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        SizedBox(
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const LibraryPanorama(focus: .03),
              Positioned(
                top: MediaQuery.paddingOf(context).top,
                left: 0,
                right: 0,
                height: LibraryPanorama.toolbarHeight,
                child: Row(
                  children: [
                    if (Navigator.canPop(context))
                      const BackButton()
                    else
                      const SizedBox(width: 20),
                    Expanded(
                      child: Text(
                        t.get('weread'),
                        style: LibraryPanorama.titleStyle(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            children: [
              Semantics(
                header: true,
                child: Text(
                  t.get('weread_not_configured_title'),
                  textAlign: TextAlign.center,
                  style: LibraryPanorama.titleStyle(
                    context,
                  ).copyWith(fontSize: 23),
                ),
              ),
              const SizedBox(height: 26),
              FilledButton.icon(
                onPressed: onConnect,
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 19),
                label: Text(t.get('weread_go_settings')),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(184, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
