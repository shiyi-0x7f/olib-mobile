import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:olib_mobile/screens/splash/splash_artwork.dart';

void main() {
  Future<void> showSplash(
    WidgetTester tester, {
    bool night = false,
    bool reduced = false,
    bool retrying = false,
    String language = 'zh',
    String? version,
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        supportedLocales: const [Locale('zh'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          brightness: night ? Brightness.dark : Brightness.light,
        ),
        themeAnimationDuration: Duration.zero,
        home: MediaQuery(
          data: MediaQueryData(
            size: tester.view.physicalSize / tester.view.devicePixelRatio,
            padding: const EdgeInsets.only(top: 32, bottom: 20),
            disableAnimations: reduced,
            textScaler: TextScaler.linear(textScale),
          ),
          child: SplashArtwork(retrying: retrying, version: version),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('shows the matching artwork and updates status and version', (
    tester,
  ) async {
    await showSplash(tester);
    expect(find.bySemanticsLabel('Olib'), findsOneWidget);
    expect(
      find.image(const AssetImage('assets/splash/day.webp')),
      findsOneWidget,
    );
    final message = find.byKey(const ValueKey('splash-message'));
    final firstLine = tester.widget<Text>(message).data!;
    expect(firstLine, matches(RegExp(r'[一-龥]')));
    expect(find.text('v...'), findsNothing);

    await showSplash(tester, night: true, version: '1.7.1');
    expect(
      find.image(const AssetImage('assets/splash/night.webp')),
      findsOneWidget,
    );
    expect(find.text(firstLine), findsOneWidget);
    expect(find.text('v1.7.1'), findsOneWidget);

    await showSplash(tester, night: true, retrying: true);
    expect(find.text('连接失败，正在重试'), findsOneWidget);
    expect(find.text(firstLine), findsNothing);
    await showSplash(tester, night: true);
    expect(find.text(firstLine), findsOneWidget);

    await showSplash(tester, language: 'en');
    expect(tester.widget<Text>(message).data, matches(RegExp(r'[A-Za-z]')));
    await showSplash(tester);
    expect(find.text(firstLine), findsOneWidget);
  });

  testWidgets(
    'stops and resumes the ambient animation with system preferences',
    (tester) async {
      await showSplash(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await showSplash(tester, reduced: true);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await showSplash(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('keeps status inside the safe area across aspect ratios', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const message = 'Connection failed, retrying';
    for (final size in const [
      Size(320, 568),
      Size(360, 880),
      Size(820, 390),
      Size(768, 1024),
    ]) {
      tester.view.physicalSize = size;
      await showSplash(
        tester,
        language: 'en',
        retrying: true,
        version: '1.7.1',
        textScale: 1.6,
      );
      final status = tester.getRect(find.text(message));
      expect(status.left, greaterThanOrEqualTo(0));
      expect(status.right, lessThanOrEqualTo(size.width));
      expect(
        tester.getRect(find.text('v1.7.1')).bottom,
        lessThanOrEqualTo(size.height - 20),
      );
      expect(tester.takeException(), isNull);
    }
  });
}
