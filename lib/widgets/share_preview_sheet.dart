import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/app_localizations.dart';
import 'package:olib_api_plugin/olib_api_plugin.dart';
import '../screens/lan/lan_connect.dart';
import '../services/booklist_share_codec.dart';
import '../utils/booklist_file_utils.dart';
import '../utils/share_utils.dart';
import 'library_panorama.dart';
import 'library_dialog.dart';
import 'app_toast.dart';
import 'share_snapshot_widget.dart';

class SharePreviewSheet extends StatefulWidget {
  final List<Book> books;

  const SharePreviewSheet({super.key, required this.books});

  @override
  State<SharePreviewSheet> createState() => _SharePreviewSheetState();
}

class _SharePreviewSheetState extends State<SharePreviewSheet> {
  final GlobalKey _snapshotKey = GlobalKey();
  ShareStyle? _choice;
  String _title = '';
  String _note = '';
  bool _busy = false;

  late final String _qrData = BooklistShareCodec.encodeIdsUri(
    widget.books.map((b) => b.id.toString()),
  );

  BooklistShareData _buildShareData() {
    return BooklistShareData(
      entries: widget.books.map(BooklistEntry.fromBook).toList(),
      name: _title.trim().isEmpty ? null : _title.trim(),
      exportedAt: DateTime.now(),
    );
  }

  Future<void> _copyToken() async {
    final uri = BooklistShareCodec.encodeFullUri(_buildShareData());
    await Clipboard.setData(ClipboardData(text: uri));
    if (!mounted) return;
    AppToast.success(AppLocalizations.of(context).get('token_copied'));
  }

  /// 推送书单到桌面端（LAN，POST /api/booklist，codec v1 结构原样）。
  Future<void> _sendToComputer() async {
    final client = await connectToDesktop(context);
    if (client == null || !mounted) return;

    final l = AppLocalizations.of(context);
    try {
      final json =
          jsonDecode(BooklistShareCodec.encodeJsonFile(_buildShareData()))
              as Map<String, dynamic>;
      final r = await client.pushBooklist(json);
      AppToast.show(
        l
            .get('lan_booklist_sent')
            .replaceAll('%i', '${r.imported}')
            .replaceAll('%s', '${r.skipped}'),
        kind: r.imported > 0 ? ToastKind.success : ToastKind.info,
      );
    } catch (e) {
      AppToast.error(lanErrorMessage(l, e));
    }
  }

  Future<void> _edit() async {
    final l = AppLocalizations.of(context);
    final zh = l.locale.languageCode == 'zh';
    var title = _title;
    var note = _note;
    final save = await showLibraryDialog<bool>(
      context,
      builder: (ctx) => LibraryDialog(
        title: zh ? '编辑书单' : 'Edit book list',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: title,
              autofocus: true,
              maxLength: 26,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: l.get('title_optional'),
                hintText: l.get('enter_title'),
              ),
              onChanged: (v) => title = v,
            ),
            const SizedBox(height: 8),
            TextFormField(
              initialValue: note,
              minLines: 2,
              maxLines: 4,
              maxLength: 48,
              decoration: InputDecoration(
                labelText: l.get('recommendation_optional'),
                hintText: l.get('enter_content'),
              ),
              onChanged: (v) => note = v,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.get('done')),
          ),
        ],
      ),
    );
    if (save == true && mounted) {
      setState(() {
        _title = title.trim();
        _note = note.trim();
      });
    }
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      debugPrint('Book list share failed: ${error.runtimeType}');
      if (mounted) {
        AppToast.error(AppLocalizations.of(context).get('share_app_failed'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareImage(ShareStyle style) async {
    final images = <ImageProvider>[
      if (style != ShareStyle.letter)
        for (final book in widget.books.take(ShareSnapshotWidget.maxCovers))
          if (ShareSnapshotWidget.cover(book) case final image?) image,
    ];
    await Future.wait(
      images.map(
        (image) => precacheImage(
          image,
          context,
          onError: (e, _) {
            debugPrint('Using typeset cover: ${e.runtimeType}');
          },
        ),
      ),
    ).timeout(const Duration(seconds: 4), onTimeout: () => []);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) await ShareUtils.captureAndShare(_snapshotKey);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final zh = l.locale.languageCode == 'zh';
    final cs = Theme.of(context).colorScheme;
    final selected =
        _choice ??
        (Theme.of(context).brightness == Brightness.dark
            ? ShareStyle.moon
            : ShareStyle.lake);
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 210);
    final tooMany = _qrData.length > BooklistShareCodec.qrSafeChars;
    return Material(
      color: LibraryPanorama.paper(context),
      clipBehavior: Clip.antiAlias,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, box) {
            final height = box.maxHeight * .94;
            final imageHeight = (height - 232).clamp(
              320.0,
              ShareSnapshotWidget.height,
            );
            return SizedBox(
              height: height,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 12, 0),
                    child: Row(
                      children: [
                        const CloseButton(),
                        Expanded(
                          child: Text(
                            l.get('share_booklist'),
                            textAlign: TextAlign.center,
                            style: LibraryPanorama.titleStyle(
                              context,
                            ).copyWith(fontSize: 19),
                          ),
                        ),
                        TextButton(
                          onPressed: _busy ? null : _edit,
                          child: Text(l.get('edit')),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Column(
                        children: [
                          SizedBox(
                            height: imageHeight,
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  boxShadow: [
                                    BoxShadow(
                                      color: cs.shadow.withValues(alpha: .15),
                                      blurRadius: 24,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: RepaintBoundary(
                                    key: _snapshotKey,
                                    child: ShareSnapshotWidget(
                                      books: widget.books,
                                      style: selected,
                                      qrData: _qrData,
                                      customTitle: _title,
                                      customContent: _note,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            children: [
                              for (final (style, name) in [
                                (ShareStyle.lake, zh ? '湖光' : 'Lake'),
                                (ShareStyle.moon, zh ? '月夜' : 'Moon'),
                                (ShareStyle.letter, zh ? '书笺' : 'Index'),
                              ])
                                Semantics(
                                  selected: selected == style,
                                  button: true,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: _busy
                                        ? null
                                        : () => setState(() => _choice = style),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 10,
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            name,
                                            style: TextStyle(
                                              height: 1.4,
                                              fontSize: 15,
                                              fontWeight: selected == style
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: selected == style
                                                  ? cs.primary
                                                  : cs.onSurfaceVariant,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          AnimatedContainer(
                                            duration: motion,
                                            height: 3,
                                            width: selected == style ? 18 : 0,
                                            decoration: BoxDecoration(
                                              color: cs.primary,
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (tooMany)
                            Text(
                              zh
                                  ? '书单过长，海报不含二维码。可复制口令或导出 JSON。'
                                  : 'Too many books for a QR code. Copy the link or export JSON.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: cs.onSurfaceVariant),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 18, 16),
                    child: Row(
                      children: [
                        PopupMenuButton<String>(
                          tooltip: l.get('more'),
                          enabled: !_busy,
                          icon: const Icon(Icons.more_horiz_rounded),
                          onSelected: (key) => _perform(
                            key == 'json'
                                ? () => BooklistFileUtils.exportAndShare(
                                    _buildShareData(),
                                  )
                                : _sendToComputer,
                          ),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'json',
                              child: Text(l.get('export_json')),
                            ),
                            PopupMenuItem(
                              value: 'lan',
                              child: Text(l.get('lan_send_to_computer')),
                            ),
                          ],
                        ),
                        Flexible(
                          child: TextButton(
                            onPressed: _busy
                                ? null
                                : () => _perform(_copyToken),
                            child: Text(
                              l.get('copy_token'),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 50),
                            ),
                            onPressed: _busy
                                ? null
                                : () => _perform(() => _shareImage(selected)),
                            child: _busy
                                ? const SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    l.get('share_image'),
                                    textAlign: TextAlign.center,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
