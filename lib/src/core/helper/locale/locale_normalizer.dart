import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

/// Maps device locales onto the two locales this app and `intl` can format.
///
/// iOS Najdi Arabic reports `ars_SA`. [DateFormat] throws
/// `Invalid locale "ars_SA"` when that tag is used as [Intl.systemLocale].
class LocaleNormalizer {
  LocaleNormalizer._();

  static const String fallbackLanguage = 'ar';

  /// Arabic macrolanguage codes iOS and Android can report instead of `ar`.
  static const Set<String> arabicDialects = {
    'ar',
    'ars',
    'acw',
    'afb',
    'arz',
    'apc',
    'ajp',
    'ary',
    'arq',
    'aeb',
    'apd',
    'ayl',
    'acm',
  };

  static String _intlLocale = fallbackLanguage;

  /// Locale tag that is safe to pass to [DateFormat] and [NumberFormat].
  static String get intlLocale => _intlLocale;

  /// Saved in-app choice wins. Otherwise the device tag is normalized.
  static String languageCode({String? saved, String? platformTag}) {
    final preferred = explicitSaved(saved);
    if (preferred != null) return preferred;
    return languageFromTag(platformTag);
  }

  /// `en` / `ar` when [saved] is one of those app choices, otherwise null.
  static String? explicitSaved(String? saved) {
    final language = _languageSubtag(saved);
    if (language == 'en' || language == 'ar') return language;
    return null;
  }

  /// `en` stays English. Every Arabic dialect becomes `ar`. Anything else is [fallbackLanguage].
  static String languageFromTag(String? tag) {
    final language = _languageSubtag(tag);
    if (language == 'en') return 'en';
    if (arabicDialects.contains(language)) return fallbackLanguage;
    return fallbackLanguage;
  }

  static String _languageSubtag(String? tag) {
    final raw = tag?.trim().toLowerCase().replaceAll('-', '_') ?? '';
    if (raw.isEmpty) return '';
    final separator = raw.indexOf('_');
    return separator == -1 ? raw : raw.substring(0, separator);
  }

  /// Loads date symbols, then pins [Intl.defaultLocale] to a verified tag.
  static Future<void> install({
    String? savedLanguage,
    String? platformTag,
  }) async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('ar');
    apply(languageCode(saved: savedLanguage, platformTag: platformTag ?? _systemTag()));
  }

  static void apply(String language) {
    final candidate = language == 'en' ? 'en' : fallbackLanguage;
    _intlLocale = Intl.verifiedLocale(
          candidate,
          _dateLocaleExists,
          onFailure: (_) => 'en',
        ) ??
        'en';
    Intl.defaultLocale = _intlLocale;
  }

  static bool _dateLocaleExists(String locale) => DateFormat.localeExists(locale);

  static String _systemTag() {
    try {
      return Intl.systemLocale;
    } catch (_) {
      return '';
    }
  }

  static DateFormat dateFormat(String pattern) => DateFormat(pattern, _intlLocale);

  static NumberFormat currencyFormat() => NumberFormat.simpleCurrency(
        locale: _intlLocale,
        name: 'SAR',
      );

  static Locale resolve(Locale? locale, Iterable<Locale> supported) {
    return _supportedOrFallback(
      languageFromTag(_tagOf(locale)),
      supported,
    );
  }

  /// First preferred locale the app can actually display, otherwise Arabic.
  static Locale resolveList(List<Locale>? locales, Iterable<Locale> supported) {
    if (locales != null) {
      for (final locale in locales) {
        final language = _languageSubtag(_tagOf(locale));
        if (language == 'en' || arabicDialects.contains(language)) {
          return _supportedOrFallback(
            language == 'en' ? 'en' : fallbackLanguage,
            supported,
          );
        }
      }
    }
    return _supportedOrFallback(fallbackLanguage, supported);
  }

  static Locale _supportedOrFallback(String language, Iterable<Locale> supported) {
    for (final candidate in supported) {
      if (candidate.languageCode == language) {
        return Locale(candidate.languageCode);
      }
    }
    return Locale(language);
  }

  static String? _tagOf(Locale? locale) {
    if (locale == null) return null;
    final country = locale.countryCode;
    if (country == null || country.isEmpty) return locale.languageCode;
    return '${locale.languageCode}_$country';
  }
}
