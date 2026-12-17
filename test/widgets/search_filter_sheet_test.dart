import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:olib_mobile/l10n/app_localizations.dart';
import 'package:olib_mobile/screens/search/widgets/search_filter_sheet.dart';
import 'package:olib_mobile/search/sources/zlibrary_search_source.dart';

void main() {
  testWidgets(
    'narrow screens with large type can reset without losing access to apply',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final groups = const ZLibrarySearchSource().filters(
        AppLocalizations(const Locale('en')),
        'en',
      );
      final draft = {
        for (final group in groups) group.id: group.defaultValue,
        'language': 'japanese',
        'direction': 'reverse',
        'format': 'epub,azw3',
      };
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [AppLocalizations.delegate],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Scaffold(
            body: SearchFilterSheet(groups: groups, draft: draft),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('EPUB · AZW3'), findsOneWidget);
      expect(find.text('PDF'), findsNothing);
      expect(find.text('Japanese'), findsOneWidget);
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(draft['direction'], 'forward');
      expect(draft['format'], isNull);
      expect(draft['language'], isNull);
      await tester.tap(find.text('Apply filters'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'common filters can be combined, cleared individually and applied',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final groups = const ZLibrarySearchSource().filters(
        AppLocalizations(const Locale('en')),
        'en',
      );
      final draft = {for (final group in groups) group.id: group.defaultValue};
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [AppLocalizations.delegate],
          home: Scaffold(
            body: SearchFilterSheet(groups: groups, draft: draft),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> select(String label) async {
        final choice = find.text(label);
        if (choice.hitTestable().evaluate().isEmpty) {
          await Scrollable.ensureVisible(tester.element(choice), alignment: .5);
        }
        await tester.pumpAndSettle();
        await tester.tap(choice);
        await tester.pumpAndSettle();
      }

      expect(find.text('Title'), findsNothing);
      await select('Forward');
      expect(find.text('Reverse'), findsOneWidget);
      await select('Sort');
      await select('Title');
      await select('Format');
      await select('PDF');
      await select('EPUB');
      final clear = find.byTooltip('Clear Format');
      await Scrollable.ensureVisible(tester.element(clear), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(draft['format'], isNull);
      expect(draft['order'], 'title');
      await select('EPUB');
      await select('Language');
      expect(find.text('PDF'), findsNothing);
      await select('Chinese');
      await select('Apply filters');
      expect(draft['order'], 'title');
      expect(draft['direction'], 'reverse');
      expect(draft['format'], 'epub');
      expect(draft['language'], 'chinese');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('year validation, multi-select and sorting on a phone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final groups = const ZLibrarySearchSource().filters(
      AppLocalizations(const Locale('en')),
      'en',
    );
    final draft = {for (final group in groups) group.id: group.defaultValue};
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        home: Scaffold(
          body: SearchFilterSheet(groups: groups, draft: draft),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('Forward');
    await tap('Sort');
    await tap('Publish Year');
    expect(find.text('Search mode'), findsNothing);
    expect(find.text('Content type'), findsNothing);
    await tap('Exact match');
    await tap('Publication year');
    await tester.enterText(find.byType(TextField).first, '2024');
    await tester.enterText(find.byType(TextField).last, '2000');
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextField).last, '2025');
    await tester.pumpAndSettle();
    for (final label in ['Format', 'PDF', 'EPUB']) {
      await tap(label);
    }
    expect(find.text('Results per page'), findsOneWidget);
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();
    expect(draft['direction'], 'reverse');
    expect(draft['order'], 'year');
    expect(draft['years'], '2024-2025');
    expect(draft['exact'], '1');
    expect(draft['format'], 'pdf,epub');
    expect(draft.containsKey('contentType'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('find a language, retain it when collapsed and reset', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(340, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final groups = const ZLibrarySearchSource().filters(
      AppLocalizations(const Locale('en')),
      'en',
    );
    final draft = {for (final group in groups) group.id: group.defaultValue};
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        localizationsDelegates: const [AppLocalizations.delegate],
        home: Scaffold(
          body: SearchFilterSheet(groups: groups, draft: draft),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      final target = find.text(label).last;
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('Language');
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'nonsense');
    await tester.pumpAndSettle();
    expect(find.text('No matching languages'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'japan');
    await tester.pumpAndSettle();
    await tap('Japanese');
    expect(draft['language'], 'japanese');
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tap('Language');
    expect(find.text('Japanese'), findsOneWidget);
    await tap('Publication year');
    await tap('This year');
    await tap('Publication year');
    expect(
      tester
          .widgetList<TextField>(find.byType(TextField))
          .map((field) => field.controller!.text),
      List.filled(2, DateTime.now().year.toString()),
    );
    await tap('Reset');
    expect(draft['language'], isNull);
    expect(find.text('Japanese'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
