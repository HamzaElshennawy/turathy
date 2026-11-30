import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:turathy/src/core/helper/locale/locale_normalizer.dart';

void main() {
  const tags = <String>[
    'ars_SA',
    'ars',
    'acw_SA',
    'afb_KW',
    'arz_EG',
    'ar_SA',
    'ar_001',
    'ar',
    'en_US',
    'fr_FR',
    '',
    'invalid_LOCALE',
  ];

  setUpAll(() async {
    await LocaleNormalizer.install(platformTag: 'ars_SA');
  });

  test('dialects and unknown tags become a supported language', () {
    expect(LocaleNormalizer.languageFromTag('ars_SA'), 'ar');
    expect(LocaleNormalizer.languageFromTag('ars'), 'ar');
    expect(LocaleNormalizer.languageFromTag('acw_SA'), 'ar');
    expect(LocaleNormalizer.languageFromTag('afb_KW'), 'ar');
    expect(LocaleNormalizer.languageFromTag('arz_EG'), 'ar');
    expect(LocaleNormalizer.languageFromTag('ar_SA'), 'ar');
    expect(LocaleNormalizer.languageFromTag('ar_001'), 'ar');
    expect(LocaleNormalizer.languageFromTag('ar'), 'ar');
    expect(LocaleNormalizer.languageFromTag('en_US'), 'en');
    expect(LocaleNormalizer.languageFromTag('fr_FR'), 'ar');
    expect(LocaleNormalizer.languageFromTag(''), 'ar');
    expect(LocaleNormalizer.languageFromTag('invalid_LOCALE'), 'ar');
    expect(
      LocaleNormalizer.languageCode(saved: 'en', platformTag: 'ars_SA'),
      'en',
    );
  });

  test('dates, times, countdowns, and currency never throw', () {
    final moment = DateTime.utc(2026, 11, 30, 21, 5, 9);
    final countdown = DateTime.utc(2026, 1, 1, 0, 12, 5);
    for (final tag in tags) {
      LocaleNormalizer.apply(LocaleNormalizer.languageFromTag(tag));
      expect(
        () => LocaleNormalizer.dateFormat('d MMMM, h:mm a').format(moment),
        returnsNormally,
        reason: tag,
      );
      expect(
        () => LocaleNormalizer.dateFormat('h:mm a').format(moment),
        returnsNormally,
        reason: tag,
      );
      expect(
        () => LocaleNormalizer.dateFormat('mm:ss').format(countdown),
        returnsNormally,
        reason: tag,
      );
      expect(
        () => LocaleNormalizer.currencyFormat().format(1250),
        returnsNormally,
        reason: tag,
      );
      expect(
        () => DateFormat('MMM d, h:mm a').format(moment),
        returnsNormally,
        reason: 'default locale after $tag',
      );
    }
  });

  test('raw Najdi tag is rejected by intl and the normalizer is not', () {
    expect(
      () => DateFormat('MMM d', 'ars_SA'),
      throwsArgumentError,
    );
    LocaleNormalizer.apply(LocaleNormalizer.languageFromTag('ars_SA'));
    expect(
      () => LocaleNormalizer.dateFormat('MMM d').format(DateTime(2026, 11, 30)),
      returnsNormally,
    );
  });
}
