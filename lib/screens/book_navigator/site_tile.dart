import 'package:flutter/material.dart';

import '../../utils/locale_utils.dart';
import 'book_site.dart';

class SiteTile extends StatelessWidget {
  const SiteTile({
    super.key,
    required this.site,
    required this.saved,
    required this.onOpen,
    required this.onSave,
  });
  final BookSite site;
  final bool saved;
  final VoidCallback onOpen;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final zh = isZhLocale(context);
    final action = zh ? (saved ? '取消收藏' : '收藏') : (saved ? 'Unsave ' : 'Save ');
    final fallback = ColoredBox(
      color: cs.primaryContainer,
      child: Center(
        child: Text(
          site.name.characters.first,
          style: TextStyle(color: cs.onPrimaryContainer, fontSize: 20),
        ),
      ),
    );
    return Row(
      children: [
        Expanded(
          child: Semantics(
            link: true,
            hint: site.opensOfficialApp
                ? (zh ? '打开微信读书应用' : 'Open the WeRead app')
                : (zh ? '在应用内打开' : 'Open in Olib'),
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: SizedBox.square(
                          dimension: 44,
                          child: site.logo == null
                              ? fallback
                              : Image.asset(
                                  '${BookSite.assets}/logos/${site.logo}.png',
                                  errorBuilder: (_, error, stack) => fallback,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(
                            TextSpan(
                              text: site.name,
                              children: [
                                if (site.opensOfficialApp)
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Padding(
                                      padding: const EdgeInsets.only(left: 4),
                                      child: Icon(
                                        Icons.north_east_rounded,
                                        size: 14,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            style: TextStyle(
                              color: cs.onSurface,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            site.description,
                            style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          if (site.accessNote != null)
                            Text(
                              zh
                                  ? site.accessNote!
                                  : 'Access may vary by region',
                              style: TextStyle(fontSize: 13, color: cs.primary),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: '$action${site.name}',
          onPressed: onSave,
          icon: Icon(
            saved ? Icons.star_rounded : Icons.star_border_rounded,
            color: saved ? cs.primary : cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
