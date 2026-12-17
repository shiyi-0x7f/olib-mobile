import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../l10n/app_localizations.dart';
import '../../../widgets/library_dialog.dart';
import 'booklist_import.dart';
import '../../../services/booklist_share_codec.dart';
import '../../../utils/booklist_file_utils.dart';
import '../../../providers/books_provider.dart';
import '../../../widgets/share_preview_sheet.dart';
import '../../lan/lan_connect.dart';
import '../../lan/lan_import_screen.dart';
import '../scanner_screen.dart';

/// 书单导入/导出/批量操作 Mixin
mixin ShelfImportHandler<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  Future<void> chooseBooklistSource(AppLocalizations l) async {
    final source = await showBooklistSources(context);
    if (mounted && source != null) await handleImport(l, source);
  }

  Future<void> handleImport(AppLocalizations l, ImportSource source) async {
    final zh = l.locale.languageCode == 'zh';
    var readError = false;
    BooklistShareData? data;
    try {
      if (source == ImportSource.scan) {
        final raw = await Navigator.push<String>(
          context,
          MaterialPageRoute(builder: (_) => const ScannerScreen()),
        );
        if (raw == null) return;
        data = BooklistShareCodec.tryDecode(raw);
      } else {
        data = source == ImportSource.paste
            ? await pasteBooklist(context)
            : await BooklistFileUtils.pickAndParse();
        if (data == null) return;
      }
    } on FormatException {
      data = null;
    } catch (error) {
      debugPrint('Book list input failed: ${error.runtimeType}');
      readError = true;
    }
    if (!mounted) return;
    if (data != null && validBooklist(data)) {
      await runImport(data);
      return;
    }
    final retry = await askLibrary(
      context,
      title: readError
          ? (zh ? '无法读取书单' : 'Cannot read book list')
          : l.get('invalid_booklist'),
      message: source == ImportSource.scan
          ? (zh ? '请扫描 Olib 书单二维码。' : 'Scan an Olib book list QR code.')
          : (zh
                ? '请选择 Olib 导出的 JSON 书单。'
                : 'Select a book list JSON file exported by Olib.'),
      primary: zh ? '重新选择' : 'Choose again',
      secondary: l.cancel,
    );
    if (mounted && retry == true) await chooseBooklistSource(l);
  }

  /// 从电脑取书：记住的电脑在线直接进；否则步骤引导 → 扫码/手动输入 → LAN 导入页。
  Future<void> importFromComputer(AppLocalizations l) async {
    final client = await connectToDesktop(
      context,
      title: l.get('lan_import_title'),
    );
    if (client == null || !mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LanImportScreen(peer: client.peer)),
    );
  }

  Future<void> runImport(BooklistShareData data) async {
    await showLibraryDialog<void>(
      context,
      dismissible: false,
      builder: (_) => BooklistImportDialog(data: data),
    );
  }

  void showSharePreview(Set<String> selectedIds) {
    final savedBooks = ref.read(savedBooksProvider).valueOrNull ?? [];
    final selectedBooks = savedBooks
        .where((b) => selectedIds.contains(b.id.toString()))
        .toList();

    if (selectedBooks.isEmpty) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SharePreviewSheet(books: selectedBooks),
    );
  }
}
