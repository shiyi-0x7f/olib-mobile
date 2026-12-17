import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../services/booklist_import_service.dart';
import '../../../services/booklist_share_codec.dart';
import '../../../widgets/library_dialog.dart';
import '../../../widgets/library_panorama.dart';
import '../../../widgets/library_sheet_header.dart';
import '../../../widgets/preference_list.dart';

enum ImportSource { scan, paste, file }

bool validBooklist(BooklistShareData data) =>
    data.entries.any((entry) => (int.tryParse(entry.id) ?? 0) > 0);

Future<ImportSource?> showBooklistSources(BuildContext context) {
  final l = AppLocalizations.of(context);
  return showModalBottomSheet<ImportSource>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: LibraryPanorama.paper(context),
    clipBehavior: Clip.antiAlias,
    builder: (ctx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LibrarySheetHeader(title: l.get('import_booklist')),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: PreferenceGroup(
                children: [
                  for (final entry in [
                    (
                      ImportSource.scan,
                      Icons.qr_code_scanner_rounded,
                      'import_from_scan',
                    ),
                    (
                      ImportSource.paste,
                      Icons.content_paste_rounded,
                      'import_from_paste',
                    ),
                    (
                      ImportSource.file,
                      Icons.description_outlined,
                      'import_from_file',
                    ),
                  ])
                    PreferenceTile(
                      icon: entry.$2,
                      title: l.get(entry.$3),
                      onTap: () => Navigator.pop(ctx, entry.$1),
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

Future<BooklistShareData?> pasteBooklist(BuildContext context) async {
  final l = AppLocalizations.of(context);
  String initial = '';
  try {
    initial = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
  } catch (e) {
    debugPrint('Clipboard unavailable: ${e.runtimeType}');
  }
  if (!context.mounted) return null;
  final form = GlobalKey<FormState>();
  BooklistShareData? parsed;
  return showLibraryDialog<BooklistShareData>(
    context,
    builder: (ctx) => LibraryDialog(
      title: l.get('paste_token'),
      content: Form(
        key: form,
        child: TextFormField(
          initialValue: initial,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: l.get('paste_token_hint'),
            errorMaxLines: 2,
          ),
          validator: (v) {
            parsed = BooklistShareCodec.tryDecode(v?.trim() ?? '');
            return parsed != null && validBooklist(parsed!)
                ? null
                : l.get('invalid_booklist');
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(ctx, parsed);
          },
          child: Text(l.get('import')),
        ),
      ],
    ),
  );
}

class BooklistImportDialog extends ConsumerStatefulWidget {
  const BooklistImportDialog({super.key, required this.data});
  final BooklistShareData data;
  @override
  ConsumerState<BooklistImportDialog> createState() =>
      _BooklistImportDialogState();
}

class _BooklistImportDialogState extends ConsumerState<BooklistImportDialog> {
  int _completed = 0;
  int _added = 0;
  int _skipped = 0;
  bool _running = true;
  bool _stop = false;
  bool _error = false;
  late BooklistShareData _pending = widget.data;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  Future<void> _start() async {
    setState(() {
      _running = true;
      _stop = false;
      _error = false;
      _completed = 0;
    });
    try {
      final result = await ref
          .read(booklistImportServiceProvider)
          .importFromData(
            _pending,
            onProgress: (count) {
              if (!mounted || _stop) return false;
              setState(() => _completed = count);
              return true;
            },
          );
      if (!mounted) return;
      setState(() {
        _added += result.imported;
        _skipped += result.skipped;
        final processed = result.imported + result.skipped + result.failed;
        _pending = BooklistShareData(
          entries: [...result.retryable, ..._pending.entries.skip(processed)],
        );
        _stop = processed < result.total;
        _running = false;
      });
    } catch (e) {
      debugPrint('Book list import failed: ${e.runtimeType}');
      if (mounted) {
        setState(() {
          _error = true;
          _running = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final zh = l.locale.languageCode == 'zh';
    final remaining = widget.data.length - _added - _skipped;
    final pending = _pending.length;
    final title = _error
        ? (zh ? '导入失败' : 'Import failed')
        : _running
        ? l.get('import_booklist')
        : _stop
        ? (zh ? '已停止导入' : 'Import stopped')
        : remaining > 0
        ? (zh ? '部分书籍未导入' : 'Some books not imported')
        : (zh ? '导入完成' : 'Import complete');
    return PopScope(
      canPop: !_running,
      child: LibraryDialog(
        title: title,
        subject: widget.data.name,
        content: Semantics(
          liveRegion: true,
          child: _running
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _stop
                          ? (zh ? '正在停止' : 'Stopping…')
                          : '$_completed / $pending',
                    ),
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                      value: pending == 0 ? 0 : _completed / pending,
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (label, n) in [
                      (zh ? '已导入' : 'Imported', _added),
                      (zh ? '书架已有' : 'Already on shelf', _skipped),
                      if (remaining > 0)
                        (
                          _stop || _error
                              ? (zh ? '未导入' : 'Not imported')
                              : (zh ? '导入失败' : 'Failed'),
                          remaining,
                        ),
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(child: Text(label)),
                            Text(
                              '$n',
                              style: TextStyle(
                                color: LibraryPanorama.ink(context),
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        actions: [
          if (_running)
            TextButton(
              onPressed: _stop ? null : () => setState(() => _stop = true),
              child: Text(zh ? '停止' : 'Stop'),
            )
          else ...[
            if (pending > 0)
              TextButton(
                onPressed: _start,
                child: Text(_stop ? (zh ? '继续' : 'Continue') : l.get('retry')),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.get('done')),
            ),
          ],
        ],
      ),
    );
  }
}
