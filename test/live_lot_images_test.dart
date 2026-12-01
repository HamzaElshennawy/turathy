import 'package:flutter_test/flutter_test.dart';
import 'package:turathy/src/core/helper/live_bid_sync.dart';
import 'package:turathy/src/core/helper/live_lot_images.dart';
import 'package:turathy/src/features/auctions/domain/auction_model.dart';

void main() {
  test('auctionImagesUpdated replaces lot images and leaves the bid paint alone', () {
    final expiry = DateTime.utc(2026, 12, 1, 12);
    final active = AuctionProducts(
      id: 7,
      bidPrice: '100',
      isSold: false,
      imageUrl: 'https://api.alturathaljmeel.com.sa/old.jpg',
      images: const ['https://api.alturathaljmeel.com.sa/old.jpg'],
    );
    final queued = AuctionProducts(
      id: 8,
      bidPrice: '50',
      isSold: false,
      imageUrl: 'https://api.alturathaljmeel.com.sa/queued.jpg',
    );
    final auction = AuctionModel(
      id: 3,
      isLiveAuction: true,
      currentProductId: 7,
      bidPrice: 100,
      expiryDate: expiry,
      imageUrl: 'https://api.alturathaljmeel.com.sa/cover.jpg',
      auctionProducts: [active, queued],
    );
    const paint = LiveLotPaint(productId: 7, price: 760, leaderUserId: 4, bidId: 9);

    final result = applyAuctionImagesUpdated(
      auction: auction,
      selected: active,
      activeAuctionId: 3,
      payload: {
        'auctionId': 3,
        'productId': 7,
        'imageUrl': 'data-2026-12/client-Turathy/new.jpg',
        'images': ['data-2026-12/client-Turathy/new.jpg'],
        'bidPrice': '9999',
        'expiryDate': '2000-01-01',
        'isSold': true,
      },
    );

    expect(result.applied, isTrue);
    expect(result.currentLot, isTrue);
    expect(active.imageUrl, contains('new.jpg'));
    expect(active.images, [contains('new.jpg')]);
    expect(auction.imageUrl, contains('new.jpg'));
    expect(active.bidPrice, '100');
    expect(active.isSold, isFalse);
    expect(auction.bidPrice, 100);
    expect(auction.expiryDate, expiry);
    expect(paint.price, 760);
    expect(paint.leaderUserId, 4);

    final painted = applyLiveLotPaint(
      current: paint,
      incoming: const LiveLotPaintInput(
        fromAccepted: true,
        productId: 7,
        bidId: 10,
        price: 780,
        leaderUserId: 4,
      ),
    );
    expect(painted.effect, LiveLotPaintEffect.painted);
    expect(painted.paint.price, 780);
    expect(active.isSold, isFalse);
  });

  test('a queued lot image does not change the live cover, price, or sale flag', () {
    final queued = AuctionProducts(
      id: 8,
      bidPrice: '50',
      isSold: true,
      imageUrl: 'https://api.alturathaljmeel.com.sa/queued.jpg',
    );
    final auction = AuctionModel(
      id: 3,
      isLiveAuction: true,
      currentProductId: 7,
      bidPrice: 100,
      imageUrl: 'https://api.alturathaljmeel.com.sa/cover.jpg',
      auctionProducts: [queued],
    );

    final result = applyAuctionImagesUpdated(
      auction: auction,
      selected: null,
      activeAuctionId: 3,
      payload: {
        'auctionId': 3,
        'productId': 8,
        'imageUrl': 'data-2026-12/client-Turathy/next.jpg',
        'images': ['data-2026-12/client-Turathy/next.jpg'],
      },
    );

    expect(result.currentLot, isFalse);
    expect(queued.imageUrl, contains('next.jpg'));
    expect(queued.isSold, isTrue);
    expect(auction.imageUrl, 'https://api.alturathaljmeel.com.sa/cover.jpg');
    expect(auction.bidPrice, 100);
  });

  test('ignores an image event for a different auction', () {
    final product = AuctionProducts(id: 7, imageUrl: 'keep.jpg', isSold: false);
    final auction = AuctionModel(
      id: 3,
      isLiveAuction: true,
      currentProductId: 7,
      auctionProducts: [product],
    );
    final result = applyAuctionImagesUpdated(
      auction: auction,
      selected: product,
      activeAuctionId: 3,
      payload: {
        'auctionId': 9,
        'productId': 7,
        'imageUrl': 'other.jpg',
        'images': ['other.jpg'],
      },
    );
    expect(result.applied, isFalse);
    expect(product.imageUrl, 'keep.jpg');
    expect(product.isSold, isFalse);
  });
}
