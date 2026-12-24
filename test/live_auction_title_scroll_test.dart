import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:turathy/src/core/helper/auction_price_helpers.dart';
import 'package:turathy/src/core/helper/cache/cached_variables.dart';
import 'package:turathy/src/core/helper/socket/socket_exports.dart';
import 'package:turathy/src/features/auctions/data/auction_access_service.dart';
import 'package:turathy/src/features/auctions/data/auctions_repository.dart';
import 'package:turathy/src/features/auctions/domain/auction_model.dart';
import 'package:turathy/src/features/auctions/domain/max_bid_model.dart';
import 'package:turathy/src/features/auctions/presentation/auction_screen/live_auction_screen.dart';
import 'package:turathy/src/features/auctions/presentation/auction_screen/widgets/auction_bidding_controls_widget.dart';
import 'package:turathy/src/features/auctions/presentation/auction_screen/widgets/auction_main_image_widget.dart';
import 'package:turathy/src/features/auctions/presentation/auction_screen/widgets/auction_prep_banner.dart';
import 'package:turathy/src/features/favorites/data/favorites_repository.dart';
import 'package:turathy/src/features/live_activity/live_activity_controller.dart';
import 'package:turathy/src/features/live_activity/live_activity_gateway.dart';
import 'package:turathy/src/features/orders/data/order_repository.dart';
import 'package:turathy/src/features/orders/domain/order_model.dart';
import 'package:turathy/src/features/products/domain/product_model.dart';

/// Lot 10 of auction 143 («مزاد رقم 12»), as the public API returns it.
const _lotTitle =
    'موزمبيق — مجموعة 100 و500 و1000 إسكودو — توشيح بنك موزمبيق 1976';

/// A signed-in bidder with granted access, who is not the seller.
const _bidderId = 326;
const _sellerId = 1;

/// Family name that `GoogleFonts.cairo()` registers in the app.
const _appFont = 'Cairo_regular';

/// Set to a folder to save a PNG of the rendered screen for each phone.
final _shotDir = Platform.environment['LIVE_SCREEN_SHOT_DIR'];

final _shotKey = GlobalKey();

/// (name, physical size, pixel ratio, top inset px, bottom inset px,
/// smallest picture the lot may show: width, height in logical px).
///
/// 360x640 must show at least 120 high and iPhone SE at least 157x131.
/// Every other phone keeps, to within a pixel, the picture it showed
/// before the lot strip was made shorter.
const _phones = [
  ('emulator-5554_411x914', Size(1080, 2400), 2.625, 63.0, 63.0, 410.0, 342.0),
  ('android_393x873', Size(1080, 2400), 2.75, 66.0, 66.0, 369.0, 308.0),
  ('android_360x780', Size(1080, 2340), 3.0, 72.0, 72.0, 258.0, 215.0),
  ('android_360x640', Size(720, 1280), 2.0, 48.0, 96.0, 0.0, 120.0),
  ('iphone_390x844', Size(1170, 2532), 3.0, 141.0, 102.0, 295.0, 246.0),
  ('iphone-se_375x667', Size(750, 1334), 2.0, 40.0, 0.0, 157.0, 131.0),
  ('iphone-max_430x932', Size(1290, 2796), 3.0, 177.0, 102.0, 425.0, 354.0),
];

/// Logical rect of [finder], for the LAYOUT line.
String _box(Rect r) =>
    '${r.left.toStringAsFixed(0)},${r.top.toStringAsFixed(0)}-'
    '${r.right.toStringAsFixed(0)},${r.bottom.toStringAsFixed(0)}';

/// [inner] lies wholly inside [outer] (half a pixel of rounding allowed).
Matcher _inside(Rect outer) => predicate<Rect>(
  (inner) =>
      inner.left >= outer.left - 0.5 &&
      inner.top >= outer.top - 0.5 &&
      inner.right <= outer.right + 0.5 &&
      inner.bottom <= outer.bottom + 0.5,
  'inside ${_box(outer)}',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // Same file google_fonts caches on the phone, so line breaks match.
    await _loadFont(_appFont, 'test/fixtures/fonts/Cairo_regular.ttf');
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    if (flutterRoot != null) {
      await _loadFont(
        'MaterialIcons',
        '$flutterRoot/bin/cache/artifacts/material_fonts/'
            'MaterialIcons-Regular.otf',
      );
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CachedVariables.userId = _bidderId;
    _muteAudioPlugin();
  });

  tearDown(() {
    CachedVariables.userId = null;
  });

  test('lot 10 keeps lot_number and an empty bid list counts as 000', () {
    final product = AuctionProducts(id: 4154, lotNumber: 10);
    expect(displayLotNumber(product, fallbackIndex: 1), 10);
    expect(visibleConfrontationCount(const <AuctionBid>[]), 0);
  });

  testWidgets(
    'real LiveAuctionScreen shows the whole title and image above the panel',
    (tester) async {
      await EasyLocalization.ensureInitialized();
      addTearDown(tester.view.reset);
      final restoreErrors = _ignorePluginNoise();

      var pumped = false;
      for (final phone in _phones) {
        final (name, size, ratio, topInset, bottomInset, minW, minH) = phone;
        _usePhone(tester, size, ratio, topInset, bottomInset);
        if (pumped) {
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump(const Duration(milliseconds: 100));
        } else {
          await _pumpLiveScreen(tester);
          pumped = true;
        }

        final screenHeight = size.height / ratio;
        final scrollFinder = find
            .descendant(
              of: find.byType(LiveAuctionScreen),
              matching: find.byType(SingleChildScrollView),
            )
            .first;
        final scrollable = tester.state<ScrollableState>(
          find
              .descendant(of: scrollFinder, matching: find.byType(Scrollable))
              .first,
        );
        final scroll = tester.getRect(scrollFinder);
        final titleFinder = find.text(_lotTitle);
        final title = tester.getRect(titleFinder);
        final panel = tester.getRect(find.byType(AuctionBiddingControlsWidget));
        final imageFinder = find.byType(AuctionMainImageWidget);
        final image = tester.getRect(imageFinder);
        final picture = tester.getRect(
          find.descendant(of: imageFinder, matching: find.byType(AspectRatio)),
        );
        final bidCount = tester.getRect(find.text('عدد المزايدات: 000'));
        // The «مباشر» badge drawn on the image: its whole decorated box.
        final badgeText = find.descendant(
          of: imageFinder,
          matching: find.text('مباشر'),
        );
        expect(badgeText, findsOneWidget, reason: name);
        final badge = tester.getRect(
          find.ancestor(of: badgeText, matching: find.byType(Container)).first,
        );
        // The previous / next picture buttons on both sides of the image.
        final arrows = find.descendant(
          of: imageFinder,
          matching: find.byType(CircleAvatar),
        );
        expect(arrows, findsNWidgets(2), reason: name);
        final arrowRects = [
          for (var i = 0; i < 2; i++) tester.getRect(arrows.at(i)),
        ];
        final strip = tester.getRect(_lotStrip());

        debugPrint(
          'LAYOUT $name scroll ${scroll.top.toStringAsFixed(0)}-'
          '${scroll.bottom.toStringAsFixed(0)} strip ${_box(strip)} title '
          '${title.top.toStringAsFixed(0)}-${title.bottom.toStringAsFixed(0)} '
          'image ${image.top.toStringAsFixed(0)}-'
          '${image.bottom.toStringAsFixed(0)} picture '
          '${picture.width.toStringAsFixed(0)}x'
          '${picture.height.toStringAsFixed(0)} badge ${_box(badge)} '
          'arrows ${arrowRects.map(_box).join(' ')} '
          'panel ${panel.top.toStringAsFixed(0)}-'
          '${panel.bottom.toStringAsFixed(0)}',
        );

        // As the lot opens: nothing has been scrolled.
        expect(scrollable.position.pixels, 0, reason: name);
        // The text is never cut by maxLines or an ellipsis.
        final titleText = tester.widget<Text>(titleFinder);
        expect(titleText.maxLines, isNull, reason: name);
        expect(titleText.overflow, isNull, reason: name);
        // Every line of the title is inside the visible scroll area, which
        // ends where the fixed bidding panel begins.
        expect(title.top, greaterThanOrEqualTo(scroll.top), reason: name);
        expect(title.bottom, lessThanOrEqualTo(panel.top), reason: name);
        expect(scroll.bottom, moreOrLessEquals(panel.top), reason: name);
        // The whole main image is there too, below the title: its box and
        // the picture inside it, neither of them empty.
        expect(image.top, greaterThanOrEqualTo(title.bottom), reason: name);
        expect(image.bottom, lessThanOrEqualTo(panel.top), reason: name);
        expect(picture, _inside(image), reason: name);
        // Big enough to see the piece: never below this phone's floor.
        expect(picture.height, greaterThanOrEqualTo(minH), reason: name);
        expect(picture.width, greaterThanOrEqualTo(minW), reason: name);
        expect(picture.width, greaterThan(0), reason: name);
        // Never taller than its own 1.2 ratio at full width.
        expect(
          picture.height,
          lessThanOrEqualTo(image.width / 1.2 + 0.5),
          reason: name,
        );
        // The badge and both arrows are whole: inside the image's own box,
        // which clips them, and above the bidding panel.
        expect(badge, _inside(image), reason: '$name badge');
        expect(badge.bottom, lessThanOrEqualTo(panel.top), reason: name);
        for (final arrow in arrowRects) {
          expect(arrow, _inside(image), reason: '$name arrow');
          expect(arrow.bottom, lessThanOrEqualTo(panel.top), reason: name);
        }
        // The bidding panel stays whole and on screen.
        expect(
          panel.bottom,
          lessThanOrEqualTo(screenHeight - bottomInset / ratio + 0.5),
          reason: name,
        );
        expect(bidCount.top, greaterThanOrEqualTo(panel.top), reason: name);
        expect(bidCount.bottom, lessThanOrEqualTo(panel.bottom), reason: name);
        // «بند رقم» is lot_number, not the row id 4154.
        expect(find.text('بند رقم: 10'), findsOneWidget, reason: name);
        expect(find.textContaining('4154'), findsNothing, reason: name);
        // The shorter lot strip keeps comfortable touch targets.
        for (final tile in _lotTiles(tester)) {
          final rect = tester.getRect(tile);
          expect(rect.width, greaterThanOrEqualTo(48), reason: '$name tile');
          expect(rect.height, greaterThanOrEqualTo(48), reason: '$name tile');
        }

        if (_shotDir != null) {
          await _saveShot(tester, '$_shotDir/live-screen-$name.png', ratio);
        }
      }

      // The lots in the strip can still be picked: on 360x640, below the
      // image (reached by scrolling), and on the emulator, above the title.
      for (final phone in [_phones[3], _phones[0]]) {
        final (name, size, ratio, topInset, bottomInset, _, _) = phone;
        _usePhone(tester, size, ratio, topInset, bottomInset);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.ensureVisible(_lotStrip());
        await tester.pump(const Duration(milliseconds: 300));
        final before = _lotPill();
        expect(before, isNotNull, reason: name);
        if (_shotDir != null) {
          await _saveShot(
            tester,
            '$_shotDir/live-screen-$name-lot-strip-reached.png',
            ratio,
          );
        }
        final tiles = _lotTiles(tester);
        expect(tiles, isNotEmpty, reason: name);
        for (final tile in tiles) {
          await tester.tap(tile);
          await tester.pump(const Duration(milliseconds: 100));
          if (_lotPill() != before) break;
        }
        expect(_lotPill(), isNot(before), reason: '$name: a lot was picked');
      }

      // Prep phase on the short phones, still inside this widget test.
      final shotDir = _prepShotDirectory()..createSync(recursive: true);
      final prep = StreamController<AuctionPrepPayload>.broadcast();
      addTearDown(prep.close);
      final now = DateTime.now();
      var prepPumped = false;
      for (final phone in [_phones[3], _phones[5]]) {
        final (name, size, ratio, topInset, bottomInset, minW, minH) = phone;
        _usePhone(tester, size, ratio, topInset, bottomInset);
        if (prepPumped) {
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump(const Duration(milliseconds: 100));
        } else {
          // Drop the live ProviderScope first. Riverpod cannot add an override
          // when the same scope is updated in place.
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          await _pumpLiveScreen(
            tester,
            auctionOverride: _prepAuction(now),
            extraOverrides: [
              auctionPrepPayloadProvider.overrideWith((ref) => prep.stream),
            ],
          );
          prep.add(
            AuctionPrepPayload(
              auctionId: 143,
              serverNow: now,
              prepSeconds: 180,
              startsAt: now.add(const Duration(minutes: 3)),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          prepPumped = true;
        }

        final screenHeight = size.height / ratio;
        final scrollFinder = find
            .descendant(
              of: find.byType(LiveAuctionScreen),
              matching: find.byType(SingleChildScrollView),
            )
            .first;
        final scrollable = tester.state<ScrollableState>(
          find
              .descendant(of: scrollFinder, matching: find.byType(Scrollable))
              .first,
        );
        if (scrollable.position.pixels != 0) {
          scrollable.position.jumpTo(0);
          await tester.pump();
        }
        final scroll = tester.getRect(scrollFinder);
        final titleFinder = find.text(_lotTitle);
        final title = tester.getRect(titleFinder);
        final panel = tester.getRect(find.byType(AuctionBiddingControlsWidget));
        final imageFinder = find.byType(AuctionMainImageWidget);
        final image = tester.getRect(imageFinder);
        final picture = tester.getRect(
          find.descendant(of: imageFinder, matching: find.byType(AspectRatio)),
        );
        final bannerFinder = find.byType(AuctionPrepBanner);
        expect(bannerFinder, findsOneWidget, reason: name);
        final banner = tester.getRect(bannerFinder);
        final prepLabel = find.text('جاري التحضير');
        expect(prepLabel, findsOneWidget, reason: name);
        final arrows = find.descendant(
          of: imageFinder,
          matching: find.byType(CircleAvatar),
        );
        expect(arrows, findsNWidgets(2), reason: name);
        final arrowRects = [
          for (var i = 0; i < 2; i++) tester.getRect(arrows.at(i)),
        ];
        final badgeText = find.descendant(
          of: imageFinder,
          matching: find.byWidgetPredicate(
            (widget) => widget is Text && (widget.data ?? '').isNotEmpty,
          ),
        );

        debugPrint(
          'PREP $name scroll ${scroll.top.toStringAsFixed(0)}-'
          '${scroll.bottom.toStringAsFixed(0)} banner ${_box(banner)} '
          'title ${title.top.toStringAsFixed(0)}-'
          '${title.bottom.toStringAsFixed(0)} image '
          '${image.top.toStringAsFixed(0)}-${image.bottom.toStringAsFixed(0)} '
          'picture ${picture.width.toStringAsFixed(0)}x'
          '${picture.height.toStringAsFixed(0)} '
          'badgeCount ${badgeText.evaluate().length} '
          'arrows ${arrowRects.map(_box).join(' ')} '
          'panel ${panel.top.toStringAsFixed(0)}-'
          '${panel.bottom.toStringAsFixed(0)}',
        );

        expect(scrollable.position.pixels, 0, reason: name);
        expect(tester.takeException(), isNull, reason: name);
        final titleText = tester.widget<Text>(titleFinder);
        expect(titleText.maxLines, isNull, reason: name);
        expect(titleText.overflow, isNull, reason: name);
        expect(title.top, greaterThanOrEqualTo(scroll.top), reason: name);
        expect(title.bottom, lessThanOrEqualTo(panel.top), reason: name);
        expect(scroll.bottom, moreOrLessEquals(panel.top), reason: name);
        expect(image.top, greaterThanOrEqualTo(title.bottom), reason: name);
        expect(image.bottom, lessThanOrEqualTo(panel.top), reason: name);
        expect(picture, _inside(image), reason: name);
        expect(picture.height, greaterThanOrEqualTo(minH), reason: name);
        expect(picture.width, greaterThanOrEqualTo(minW), reason: name);
        expect(
          picture.height,
          lessThanOrEqualTo(image.width / 1.2 + 0.5),
          reason: name,
        );
        for (final arrow in arrowRects) {
          expect(arrow, _inside(image), reason: '$name arrow');
          expect(arrow.bottom, lessThanOrEqualTo(panel.top), reason: name);
        }
        for (var i = 0; i < badgeText.evaluate().length; i++) {
          final badge = tester.getRect(badgeText.at(i));
          expect(badge, _inside(image), reason: '$name badge');
          expect(badge.bottom, lessThanOrEqualTo(panel.top), reason: name);
        }
        expect(banner.height, greaterThan(0), reason: name);
        expect(tester.getRect(prepLabel), _inside(banner), reason: name);
        // On a short phone the banner may move below the image, the same way
        // the lot strip already does, so the title and the picture stay whole.
        if (banner.bottom <= panel.top + 0.5) {
          expect(
            banner.top,
            greaterThanOrEqualTo(scroll.top - 0.5),
            reason: name,
          );
        } else {
          expect(
            banner.top,
            greaterThanOrEqualTo(image.bottom - 0.5),
            reason: name,
          );
        }
        expect(
          panel.bottom,
          lessThanOrEqualTo(screenHeight - bottomInset / ratio + 0.5),
          reason: name,
        );
        expect(panel.top, greaterThanOrEqualTo(0), reason: name);
        expect(find.text('بند رقم: 10'), findsOneWidget, reason: name);
        expect(find.textContaining('4154'), findsNothing, reason: name);

        await _saveShot(tester, '${shotDir.path}/prep-$name.png', ratio);

        await tester.ensureVisible(bannerFinder);
        await tester.pump();
        final shownBanner = tester.getRect(bannerFinder);
        final shownLabel = tester.getRect(prepLabel);
        expect(
          shownBanner.top,
          greaterThanOrEqualTo(scroll.top - 0.5),
          reason: name,
        );
        expect(
          shownBanner.bottom,
          lessThanOrEqualTo(panel.top + 0.5),
          reason: name,
        );
        expect(shownLabel, _inside(shownBanner), reason: name);
        expect(tester.takeException(), isNull, reason: name);
        await _saveShot(tester, '${shotDir.path}/prep-$name-banner.png', ratio);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      // Let the image cache's delayed clean-up timer fire.
      await tester.pump(const Duration(minutes: 1));
      restoreErrors();
    },
  );
}

void _usePhone(
  WidgetTester tester,
  Size size,
  double ratio,
  double topInset,
  double bottomInset,
) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = ratio;
  tester.view.padding = FakeViewPadding(top: topInset, bottom: bottomInset);
  tester.view.viewPadding = FakeViewPadding(top: topInset, bottom: bottomInset);
}

/// The horizontal strip of the auction's lots (12 here), not the strip of
/// one lot's pictures.
Finder _lotStrip() => find.byWidgetPredicate(
  (w) =>
      w is ListView &&
      w.scrollDirection == Axis.horizontal &&
      w.childrenDelegate is SliverChildBuilderDelegate &&
      (w.childrenDelegate as SliverChildBuilderDelegate).childCount == 12,
);

/// Lot tiles wholly inside the visible part of the strip.
List<Finder> _lotTiles(WidgetTester tester) {
  final strip = tester.getRect(_lotStrip());
  final tiles = find.descendant(
    of: _lotStrip(),
    matching: find.byWidgetPredicate(
      (w) => w is GestureDetector && w.onTap != null,
    ),
  );
  return [
    for (var i = 0; i < tiles.evaluate().length; i++)
      if (tester.getRect(tiles.at(i)).left >= strip.left - 0.5 &&
          tester.getRect(tiles.at(i)).right <= strip.right + 0.5)
        tiles.at(i),
  ];
}

/// The «بند رقم: N» pill of the lot on show.
String? _lotPill() {
  final pills = find.byWidgetPredicate(
    (w) => w is Text && (w.data ?? '').startsWith('بند رقم: '),
  );
  final found = pills.evaluate();
  return found.length == 1 ? (found.single.widget as Text).data : null;
}

Directory _prepShotDirectory() {
  final override = Platform.environment['PREP_SCREEN_SHOT_DIR'];
  if (override != null && override.isNotEmpty) return Directory(override);
  return Directory(
    '../../docs/verification/2026-12-24-pre-release-check/prep-banner',
  );
}

AuctionModel _prepAuction(DateTime now) {
  final lots = List<AuctionProducts>.generate(12, (index) {
    final lot = index + 1;
    return AuctionProducts(
      id: 4144 + lot,
      lotNumber: lot,
      productAr: lot == 10 ? _lotTitle : 'بند $lot',
      descriptionAr: lot == 10
          ? 'مجموعة من ثلاث أوراق نقدية من موزمبيق بفئات 100 و500 و1000 '
                'إسكودو، تحمل توشيح BANCO DE MOÇAMBIQUE بالأسود.'
          : null,
      bidPrice: '10',
      images: const [' ', ' '],
      isSold: false,
    );
  });
  return AuctionModel(
    id: 143,
    titleAr: 'مزاد رقم 12',
    userId: _sellerId,
    isLiveAuction: true,
    isLive: false,
    isExpired: false,
    isCanceled: false,
    startDate: now.subtract(const Duration(days: 1)),
    liveStartDate: now.add(const Duration(minutes: 3)),
    expiryDate: now.add(const Duration(minutes: 3)),
    currentProductId: 4154,
    currentProduct: _lotTitle,
    itemDuration: 60,
    auctionProducts: lots,
    auctionBids: const [],
  );
}

Future<void> _pumpLiveScreen(
  WidgetTester tester, {
  AuctionModel? auctionOverride,
  List<Override> extraOverrides = const [],
}) async {
  final now = DateTime.now();
  final lots = List<AuctionProducts>.generate(12, (index) {
    final lot = index + 1;
    return AuctionProducts(
      id: 4144 + lot,
      lotNumber: lot,
      productAr: lot == 10 ? _lotTitle : 'بند $lot',
      descriptionAr: lot == 10
          ? 'مجموعة من ثلاث أوراق نقدية من موزمبيق بفئات 100 و500 و1000 '
                'إسكودو، تحمل توشيح BANCO DE MOÇAMBIQUE بالأسود.'
          : null,
      bidPrice: '10',
      // A blank URL keeps the real image box but draws the offline
      // placeholder, so no network is needed.
      images: const [' ', ' '],
      isSold: false,
    );
  });
  final auction =
      auctionOverride ??
      AuctionModel(
        id: 143,
        titleAr: 'مزاد رقم 12',
        userId: _sellerId,
        isLiveAuction: true,
        isLive: true,
        isExpired: false,
        isCanceled: false,
        startDate: now.subtract(const Duration(days: 5)),
        liveStartDate: now.subtract(const Duration(minutes: 10)),
        expiryDate: now.add(const Duration(seconds: 45)),
        currentProductId: 4154,
        currentProduct: _lotTitle,
        itemDuration: 60,
        auctionProducts: lots,
        auctionBids: const [],
      );

  await tester.pumpWidget(
    RepaintBoundary(
      key: _shotKey,
      child: EasyLocalization(
        supportedLocales: const [Locale('ar')],
        path: 'assets/lang',
        fallbackLocale: const Locale('ar'),
        startLocale: const Locale('ar'),
        child: ProviderScope(
          overrides: [
            auctionDetailsProvider(143).overrideWith((ref) async => auction),
            socketConnectionProvider.overrideWith(
              (ref) => Stream.value(
                const SocketConnectionStatus(
                  state: SocketConnectionState.connected,
                ),
              ),
            ),
            auctionAccessServiceProvider.overrideWithValue(_GrantedAccess()),
            socketActionsProvider.overrideWith((ref) => _QuietSocketActions()),
            liveActivityControllerProvider.overrideWithValue(
              LiveActivityController(
                ios: _NoIosActivity(),
                android: _NoAndroidOngoing(),
              ),
            ),
            favoritesRepositoryProvider.overrideWithValue(_EmptyFavorites()),
            userMaxBidsProvider.overrideWith((ref) async => <MaxBidModel>[]),
            getUserOrdersProvider.overrideWith(
              (ref, int userId) async => <OrderModel>[],
            ),
            ...extraOverrides,
          ],
          child: Builder(
            builder: (context) {
              return MaterialApp(
                debugShowCheckedModeBanner: false,
                locale: context.locale,
                supportedLocales: context.supportedLocales,
                localizationsDelegates: context.localizationDelegates,
                theme: FlexThemeData.light(
                  useMaterial3: true,
                  scaffoldBackground: const Color(0xFFFFFDF8),
                  fontFamily: _appFont,
                ),
                home: const LiveAuctionScreen(auctionId: 143),
              );
            },
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _loadFont(String family, String path) async {
  final bytes = File(path).readAsBytesSync();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

Future<void> _saveShot(WidgetTester tester, String path, double ratio) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_shotKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: ratio);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

/// Screenshot mode only. The real time that [_saveShot] needs wakes the
/// audio and image-cache plugins, which have no implementation in tests.
/// Their errors are noise here; the layout checks above do not need them.
VoidCallback _ignorePluginNoise() {
  final cacheDir = Directory.systemTemp.createTempSync('live_screen_shot');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => cacheDir.path,
      );
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exception is MissingPluginException &&
        details.toString().contains('audioplayers')) {
      return;
    }
    previous?.call(details);
  };
  return () => FlutterError.onError = previous;
}

void _muteAudioPlugin() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final name in const [
    'xyz.luan/audioplayers',
    'xyz.luan/audioplayers.global',
    'xyz.luan/audioplayers.global/events',
  ]) {
    messenger.setMockMethodCallHandler(
      MethodChannel(name),
      (call) async => null,
    );
  }
}

class _GrantedAccess implements AuctionAccessService {
  @override
  Future<String> checkAccess({
    required int auctionId,
    int? auctionOwnerId,
  }) async => 'GRANTED';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyFavorites implements FavoritesRepository {
  @override
  Future<List<AuctionProducts>> getWatchedLots() async => const [];

  @override
  Future<List<ProductModel>> getLikedProducts() async => const [];

  @override
  Future<List<AuctionModel>> getLikedAuctions() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Joins and syncs succeed at once and never open a socket.
class _QuietSocketActions implements SocketActions {
  @override
  Future<void> joinAuction(int auctionId, int userId) async {}

  @override
  Future<void> requestSync(int auctionId) async {}

  @override
  Future<void> leaveAuction(int auctionId, int userId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoIosActivity implements IosLiveActivityGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _NoAndroidOngoing implements AndroidOngoingGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}
