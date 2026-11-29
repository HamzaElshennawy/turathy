/// Stops the socket event and the push from sounding twice for the same moment.
class LiveAlertGate {
  LiveAlertGate._();

  static final Map<String, DateTime> _seen = {};
  static const Duration window = Duration(seconds: 45);

  static bool allow(String key, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    final previous = _seen[key];
    if (previous != null && clock.difference(previous) < window) return false;
    _seen[key] = clock;
    return true;
  }

  static void reset() => _seen.clear();
}

/// Shared key for an auction-start or lot-countdown heads-up. Null for other types.
String? liveAlertDedupeKey({
  required String? type,
  required Map<String, dynamic> data,
}) {
  final normalized = (type ?? '').toUpperCase();
  final auctionId = '${data['auctionId'] ?? data['auction_id'] ?? ''}';
  if (normalized == 'AUCTION_STARTED') return 'auction-start-$auctionId';
  if (normalized == 'COUNTDOWN_STARTED') {
    final productId = '${data['productId'] ?? data['product_id'] ?? ''}';
    return 'countdown-$auctionId-$productId';
  }
  return null;
}
