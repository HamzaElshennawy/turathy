import 'package:flutter_test/flutter_test.dart';
import 'package:turathy/src/core/helper/fcm/live_alert_gate.dart';
import 'package:turathy/src/core/helper/fcm/notification_prefs.dart';

void main() {
  setUp(LiveAlertGate.reset);

  test('auction start and countdown start use different keys', () {
    expect(
      liveAlertDedupeKey(
        type: 'AUCTION_STARTED',
        data: {'auctionId': '4'},
      ),
      'auction-start-4',
    );
    expect(
      liveAlertDedupeKey(
        type: 'COUNTDOWN_STARTED',
        data: {'auctionId': '4', 'productId': '12'},
      ),
      'countdown-4-12',
    );
    expect(
      liveAlertDedupeKey(
        type: 'AUCTION_ENDING_SOON',
        data: {'auctionId': '4'},
      ),
      isNull,
    );
  });

  test('the same moment does not alert twice inside the window', () {
    final now = DateTime(2026, 11, 29, 6);
    expect(LiveAlertGate.allow('countdown-4-12', now: now), isTrue);
    expect(
      LiveAlertGate.allow(
        'countdown-4-12',
        now: now.add(const Duration(seconds: 10)),
      ),
      isFalse,
    );
    expect(
      LiveAlertGate.allow(
        'auction-start-4',
        now: now.add(const Duration(seconds: 10)),
      ),
      isTrue,
    );
  });

  test('countdown start is not treated as the ending-soon type', () {
    expect(
      NotificationPrefs.resolveType({
        'type': 'AUCTION_ENDING_SOON',
        'alert': 'COUNTDOWN_STARTED',
      }),
      'COUNTDOWN_STARTED',
    );
    expect(
      NotificationPrefs.resolveType({'type': 'AUCTION_ENDING_SOON'}),
      'AUCTION_ENDING_SOON',
    );
  });
}
