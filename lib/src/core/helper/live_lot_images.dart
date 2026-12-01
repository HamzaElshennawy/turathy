import 'package:turathy/src/core/helper/dio/end_points.dart';
import 'package:turathy/src/features/auctions/domain/auction_model.dart';

class LotImageApplyResult {
  const LotImageApplyResult({required this.applied, required this.currentLot});

  final bool applied;
  final bool currentLot;
}

int? _readInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

String _mediaUrl(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return value;
  if (value.startsWith('http://') || value.startsWith('https://')) return value;
  final path = value.startsWith('/') ? value.substring(1) : value;
  return EndPoints.baseUrl + path;
}

/// Updates lot image URLs only. Bid price, sale flags, and the timer stay untouched.
LotImageApplyResult applyAuctionImagesUpdated({
  required AuctionModel auction,
  required AuctionProducts? selected,
  required int activeAuctionId,
  required Map<String, dynamic> payload,
}) {
  final eventAuction = _readInt(payload['auctionId']);
  final productId = _readInt(payload['productId']);
  final rawImage = payload['imageUrl'];
  final image = rawImage is String ? _mediaUrl(rawImage) : '';
  final rawImages = payload['images'];
  final images = rawImages is List
      ? rawImages.whereType<String>().map(_mediaUrl).where((url) => url.isNotEmpty).toList()
      : <String>[];
  if (eventAuction != activeAuctionId || productId == null || image.isEmpty || images.isEmpty) {
    return const LotImageApplyResult(applied: false, currentLot: false);
  }

  var found = false;
  final products = auction.auctionProducts;
  if (products != null) {
    for (final product in products) {
      if (product.id == productId) {
        product.imageUrl = image;
        product.images = images;
        found = true;
      }
    }
  }
  if (selected != null && selected.id == productId) {
    selected.imageUrl = image;
    selected.images = List<String>.from(images);
    found = true;
  }
  final currentLot = _readInt(auction.currentProductId) == productId;
  if (currentLot) {
    auction.imageUrl = image;
  }
  return LotImageApplyResult(applied: found, currentLot: currentLot);
}
