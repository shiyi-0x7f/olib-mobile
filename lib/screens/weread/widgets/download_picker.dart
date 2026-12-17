import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/download_provider.dart';
import '../../../services/weread/weread_mobile_client.dart';
import '../../downloads/local_book_import.dart' show bookSize;

class DownloadPicker extends ConsumerStatefulWidget {
  const DownloadPicker({super.key});

  @override
  ConsumerState<DownloadPicker> createState() => _DownloadPickerState();
}

class _DownloadPickerState extends ConsumerState<DownloadPicker> {
  late Future<void> _check;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _check = ref.read(downloadProvider.notifier).verifyLocalFiles();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final media = MediaQuery.of(context);
    final downloads = ref.watch(downloadProvider);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: media.size.height * .68,
          child: FutureBuilder<void>(
            future: _check,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: () => setState(() {
                      _check = ref
                          .read(downloadProvider.notifier)
                          .verifyLocalFiles();
                    }),
                    child: Text(t.get('weread_import_retry')),
                  ),
                );
              }
              final books = downloads
                  .where(
                    (task) =>
                        task.status == DownloadStatus.completed &&
                        !task.missingFile &&
                        WereadMobileClient.canImport(
                          task.filePath,
                          task.fileSize,
                        ),
                  )
                  .toList();
              return _list(t, books);
            },
          ),
        ),
      ),
    );
  }

  Widget _list(AppLocalizations t, List<DownloadTask> books) {
    final visible =
        books
            .where(
              (task) =>
                  '${task.book.title} ${task.book.author ?? ''} ${_format(task)}'
                      .toLowerCase()
                      .contains(_query),
            )
            .toList()
          ..sort(
            (a, b) => (b.downloadedAt?.millisecondsSinceEpoch ?? 0).compareTo(
              a.downloadedAt?.millisecondsSinceEpoch ?? 0,
            ),
          );
    return Column(
      children: [
        Text(
          t.get('weread_import_downloads'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        if (books.isNotEmpty || _query.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: TextField(
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: t.get('local_search'),
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
          ),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      t.get(
                        books.isEmpty ? 'weread_import_empty' : 'no_results',
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final task = visible[index];
                    return ListTile(
                      leading: const Icon(Icons.menu_book_outlined),
                      title: Text(
                        task.book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          _format(task),
                          bookSize(task.fileSize!),
                          if (task.book.author?.isNotEmpty == true)
                            task.book.author!,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.pop(context, task),
                    );
                  },
                ),
        ),
      ],
    );
  }

  String _format(DownloadTask task) =>
      task.filePath!.split('.').last.toUpperCase();
}
