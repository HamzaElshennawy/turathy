import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:turathy/src/core/helper/app_error_screen.dart';
import 'package:turathy/src/core/helper/locale/locale_normalizer.dart';

void main() {
  testWidgets('MaterialApp resolves Najdi Arabic to ar', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('ars', 'SA')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        localeResolutionCallback: LocaleNormalizer.resolve,
        localeListResolutionCallback: LocaleNormalizer.resolveList,
        home: Builder(
          builder: (context) =>
              Text(Localizations.localeOf(context).languageCode),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ar'), findsOneWidget);
    expect(find.textContaining('ars'), findsNothing);
  });

  testWidgets('release error screen hides the native stack', (tester) async {
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        home: buildAppErrorScreen(
          FlutterErrorDetails(
            exception: ArgumentError('Invalid locale "ars_SA"'),
            stack: StackTrace.fromString(
              'pid: 9430 build_id: 36ee68322f5c38cfa363f7432d58416b\n'
              '_kDartIsolateSnapshotInstructions+0x18b343',
            ),
          ),
          diagnostics: false,
          onRetry: () => retried = true,
        ),
      ),
    );

    expect(find.text('حدث خطأ غير متوقع'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    expect(find.textContaining('pid:'), findsNothing);
    expect(find.textContaining('build_id'), findsNothing);
    expect(find.textContaining('_kDartIsolateSnapshotInstructions'), findsNothing);

    await tester.tap(find.text('إعادة المحاولة'));
    expect(retried, isTrue);
  });
}
