/// {@category Core}
///
/// Riverpod providers and state management for the WebSocket system.
/// 
/// This file bridges the [SocketService] with the rest of the application using 
/// Riverpod, providing:
/// - Reactive access to connection status and event streams.
/// - Authoritative state synchronization logic (gap detection).
/// - A high-level [SocketActions] class for emitting events.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:turathy/src/core/helper/analytics/analytics_service.dart';
import 'package:turathy/src/core/time/server_clock.dart';
import 'package:turathy/src/features/auctions/domain/auction_model.dart';

import 'socket_connection_state.dart';
import 'socket_ensure.dart';
import 'socket_models.dart';
import 'socket_service.dart';

int? _lastGapSyncAt;

int? _payloadAuctionId(Map<String, dynamic> json) {
  int? read(Object? raw) {
    if (raw is num && raw > 0) return raw.toInt();
    return null;
  }

  final direct = read(json['auctionId'] ?? json['auction_id']);
  if (direct != null) return direct;
  final nested = json['newBid'];
  if (nested is Map) {
    final id = read(nested['auctionId'] ?? nested['auction_id']);
    if (id != null) return id;
  }
  final auction = json['auction'];
  if (auction is Map) return read(auction['id']);
  return null;
}

/// Drops a stale delta. A gap asks the joined room for one snapshot.
bool retainLivePayload(Map<String, dynamic> json) {
  final result = roomGate.consider(json);
  if (result.sync && shouldResync(_lastGapSyncAt, DateTime.now().millisecondsSinceEpoch)) {
    _lastGapSyncAt = DateTime.now().millisecondsSinceEpoch;
    final auctionId = _payloadAuctionId(json) ?? SocketService.active?.joinedAuctionId ?? 0;
    if (auctionId > 0) SocketService.active?.emitRequestSync(auctionId);
  }
  return result.accept;
}

/// The primary provider for the singleton [SocketService] instance.
/// 
/// Automatically handles resource cleanup via [ref.onDispose] to ensure 
/// connections are closed when the provider is no longer needed.
final socketServiceProvider = Provider<SocketService>((ref) {
  final service = SocketService();

  ref.onDispose(() {
    service.dispose();
  });

  return service;
});

/// Watches the raw connection status of the global socket.
/// 
/// Useful for UI elements that need to show "Connecting...", "Connected", 
/// or "Offline" status indicators.
final socketConnectionProvider =
    StreamProvider.autoDispose<SocketConnectionStatus>((ref) {
      final service = ref.watch(socketServiceProvider);
      return Stream<SocketConnectionStatus>.multi((controller) {
        controller.add(service.connectionStatus);
        final sub = service.connectionStream.listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
        controller.onCancel = sub.cancel;
      });
    });

/// A utility provider that attempts to connect the socket if not already active.
/// 
/// Consumers can 'read' or 'watch' this to trigger the initial connection handshake.
/// Handled asynchronously to prevent blocking the main UI thread.
final socketEnsureConnectedProvider = FutureProvider.autoDispose<void>((
  ref,
) async {
  final service = ref.watch(socketServiceProvider);
  await ensureSocketConnected(
    isConnected: () => service.isConnected,
    connect: service.connect,
  );
});

// ========== Event Stream Providers ==========

/// Notifies when a new live auction session officially begins.
final auctionStartedProvider = StreamProvider.autoDispose<AuctionModel>((ref) {
  final service = ref.watch(socketServiceProvider);
  return service.getEventStream<AuctionModel>(
    'auctionStarted',
    (data) => AuctionModel.fromJson(data as Map<String, dynamic>),
  );
});

/// Preparation window (`prepSeconds` + `serverNow`) on `auctionPreStarted`.
final auctionPrepPayloadProvider =
    StreamProvider.autoDispose<AuctionPrepPayload>((ref) {
      final service = ref.watch(socketServiceProvider);
      return service.getEventStream<AuctionPrepPayload>(
        'auctionPreStarted',
        (data) {
          final parsed = AuctionPrepPayload.tryParse(data);
          if (parsed == null) {
            throw const FormatException('auctionPreStarted has no prep window');
          }
          return parsed;
        },
      );
    });

/// Lots the signed-in viewer owns and therefore cannot bid on.
final sellerBidBlockProvider = StreamProvider.autoDispose<SellerBidBlockEvent>((
  ref,
) {
  final service = ref.watch(socketServiceProvider);
  return service.getEventStream<SellerBidBlockEvent>(
    'sellerBidBlock',
    (data) => SellerBidBlockEvent.fromJson(Map<String, dynamic>.from(data as Map)),
  );
});

/// Notifies when an auction enters its "Preparing" or "Pre-start" phase.
final auctionPreStartedProvider = StreamProvider.autoDispose<AuctionModel>((
  ref,
) {
  final service = ref.watch(socketServiceProvider);
  return service.getEventStream<AuctionModel>(
    'auctionPreStarted',
    (data) => AuctionModel.fromJson(data as Map<String, dynamic>),
  );
});

/// Real-time stream of the number of active participants in an auction room.
final userCountUpdateProvider = StreamProvider.autoDispose<UserCountUpdate>((
  ref,
) {
  final service = ref.watch(socketServiceProvider);
  return service.getEventStream<UserCountUpdate>(
    'userCountUpdate',
    (data) => UserCountUpdate.fromJson(data as Map<String, dynamic>),
  );
});

/// Stream of all incoming chat comments and system notifications.
final newCommentProvider = StreamProvider.autoDispose<CommentEvent>((ref) {
  final service = ref.watch(socketServiceProvider);
  return service.getEventStream<CommentEvent>(
    'newComment',
    (data) => CommentEvent.fromJson(data as Map<String, dynamic>),
  );
});

/// Reactive state for the single most recent bid in a live session.
final currentBidStateProvider = StateProvider.autoDispose<AuctionBid?>((ref) {
  final bidEvent = ref.watch(newBidEventProvider);
  return bidEvent.valueOrNull?.newBid;
});

/// Reactive state for the authoritative expiry date received from the server pulse.
final latestExpiryDateStateProvider = StateProvider.autoDispose<DateTime?>((
  ref,
) {
  final bidEvent = ref.watch(newBidEventProvider);
  return bidEvent.valueOrNull?.expiryDate;
});

/// Stream provider for successful 'newBid' events.
/// 
/// This is the primary driver for bid-related UI updates.
final newBidEventProvider = StreamProvider.autoDispose<BidPlacedEvent>((ref) {
  final service = ref.watch(socketServiceProvider);
  return service.getEventStream<BidPlacedEvent>('newBid', (data) {
    final json = Map<String, dynamic>.from(data as Map);
    if (!retainLivePayload(json)) return null;
    return BidPlacedEvent.fromJson(json);
  });
});

final timerExtendedEventProvider = StreamProvider.autoDispose<TimerExtendedEvent>((ref) {
  final service = ref.watch(socketServiceProvider);
  return service.getEventStream<TimerExtendedEvent>('timerExtended', (data) {
    final json = Map<String, dynamic>.from(data as Map);
    if (!retainLivePayload(json)) return null;
    return TimerExtendedEvent.fromJson(json);
  });
});

/// Utility to reset transient bid states when navigating between distinct auctions.
void resetNewBidStream(WidgetRef ref) {
  ref.read(currentBidStateProvider.notifier).state = null;
  ref.read(latestExpiryDateStateProvider.notifier).state = null;
}

/// Helper notifier for maintaining an ordered history of bids in the current session.
/// 
/// Encapsulates logic for merging authoritative lists and individual events.
class AccumulatedBidsNotifier extends StateNotifier<List<AuctionBid>> {
  AccumulatedBidsNotifier() : super([]);

  /// Overrides the entire history with an authoritative list from the server.
  /// Typically called after a room re-sync or pulse event.
  void updateAll(List<AuctionBid> bids) {
    state = bids;
  }

  /// Appends a single new bid to the history, performing a de-duplication check.
  void addBid(AuctionBid bid) {
    if (bid.id != null && state.any((b) => b.id == bid.id)) return;
    final sameVisibleRow = state.any(
      (existing) =>
          existing.productId == bid.productId &&
          existing.userId == bid.userId &&
          existing.bid == bid.bid,
    );
    if (sameVisibleRow) return;
    state = [bid, ...state];
  }
}

/// Provides an accumulated, sorted list of all bids received during the session.
/// 
/// Listens to [newBidEventProvider] and automatically incorporates updates 
/// from the server's authoritative `auctionBids` list.
final accumulatedBidsProvider =
    StateNotifierProvider.autoDispose<
      AccumulatedBidsNotifier,
      List<AuctionBid>
    >((ref) {
      final notifier = AccumulatedBidsNotifier();
      // Reactive binding: Update local list whenever a new bid event occurs
      ref.listen<AsyncValue<BidPlacedEvent>>(newBidEventProvider, (
        previous,
        next,
      ) {
        final event = next.valueOrNull;
        if (event != null) {
          if (event.auctionBids.isNotEmpty) {
            notifier.updateAll(event.auctionBids);
          } else if (event.newBid != null) {
            notifier.addBid(event.newBid!);
          }
        }
      });
      return notifier;
    });

/// Notifies when an auction has been canceled by an administrator.
final auctionCanceledProvider = StreamProvider.autoDispose<AuctionModel>((ref) {
  final service = ref.watch(socketServiceProvider);
  return service.getEventStream<AuctionModel>(
    'auctionCanceled',
    (data) {
      final json = Map<String, dynamic>.from(data as Map);
      if (!retainLivePayload(json)) return null;
      return AuctionModel.fromJson(json);
    },
  );
});

/// Notifies when an auction officially concludes and a winner is determined.
final auctionEndedProvider = StreamProvider.autoDispose<AuctionEndedEvent>((
  ref,
) {
  final service = ref.watch(socketServiceProvider);
  return service.getEventStream<AuctionEndedEvent>(
    'auctionEnded',
    (data) {
      final json = Map<String, dynamic>.from(data as Map);
      if (!retainLivePayload(json)) return null;
      return AuctionEndedEvent.fromJson(json);
    },
  );
});

/// Notifies when a specific item unit within a multi-item auction has ended.
final auctionItemEndedProvider =
    StreamProvider.autoDispose<AuctionItemEndedEvent>((ref) {
      final service = ref.watch(socketServiceProvider);
      return service.getEventStream<AuctionItemEndedEvent>(
        'auctionItemEnded',
        (data) {
          final json = Map<String, dynamic>.from(data as Map);
          if (!retainLivePayload(json)) return null;
          return AuctionItemEndedEvent.fromJson(json);
        },
      );
    });

/// High-level state provider for the most recent product transition event.
final auctionProductChangeProvider =
    StateProvider.autoDispose<AuctionProductChangeEvent?>((ref) {
      final productChange = ref.watch(_auctionProductChangeProvider);
      return productChange.valueOrNull;
    });

/// Internal stream for 'auction_change_product' events.
final _auctionProductChangeProvider =
    StreamProvider.autoDispose<AuctionProductChangeEvent>((ref) {
      final service = ref.watch(socketServiceProvider);
      return service.getEventStream<AuctionProductChangeEvent>(
        'auction_change_product',
        (data) {
          final json = Map<String, dynamic>.from(data as Map);
          if (!retainLivePayload(json)) return null;
          return AuctionProductChangeEvent.fromJson(json);
        },
      );
    });

/// Resets the persistent product change state.
void resetProductChangeStream(WidgetRef ref) {
  ref.read(auctionProductChangeProvider.notifier).state = null;
}

/// Global stream for handling business-logic errors emitted by the server.
final socketErrorProvider = StreamProvider.autoDispose<SocketErrorEvent>((ref) {
  final service = ref.watch(socketServiceProvider);
  return service.getEventStream<SocketErrorEvent>(
    'error',
    (data) => SocketErrorEvent.fromJson(data as Map<String, dynamic>),
  );
});

/// Notifies when a user's bid attempt is rejected (e.g., bid was too low).
final bidRejectedProvider = StreamProvider.autoDispose<BidRejectedEvent>((
  ref,
) {
  final service = ref.watch(socketServiceProvider);
  return service.getEventStream<BidRejectedEvent>(
    'bidRejected',
    (data) => BidRejectedEvent.fromJson(data as Map<String, dynamic>),
  );
});

/// ACK stream for the current user's accepted bids (per-sender confirmation).
final bidAcceptedProvider = StreamProvider.autoDispose<BidAcceptedEvent>((
  ref,
) {
  final service = ref.watch(socketServiceProvider);
  return service.getEventStream<BidAcceptedEvent>(
    'bidAccepted',
    (data) => BidAcceptedEvent.fromJson(data as Map<String, dynamic>),
  );
});

/// Authoritative snapshot of the entire auction state.
/// 
/// Also seeds the rolling sequence counter [auctionSeqProvider] to facilitate 
/// authoritative gap detection.
final auctionSyncProvider = StreamProvider.autoDispose<AuctionModel>((ref) {
  final service = ref.watch(socketServiceProvider);
  return service.getEventStream<AuctionModel>(
    'auctionSync',
    (data) {
      final json = Map<String, dynamic>.from(data as Map);
      if (!retainLivePayload(json)) return null;
      final seqFromServer = json['seq'] as int?;
      final clock = ClockStamp.tryParse(json['clock']);
      if (clock != null || seqFromServer != null) {
        Future.microtask(() {
          try {
            if (clock != null) {
              final epoch = ref.read(liveEpochProvider);
              final last = ref.read(auctionSeqProvider);
              if (epoch != clock.epoch || last == -1 || clock.seq >= last) {
                ref.read(liveEpochProvider.notifier).state = clock.epoch;
                ref.read(auctionSeqProvider.notifier).state = clock.seq;
              }
              serverClock.notePassive(clock.serverNow, DateTime.now().millisecondsSinceEpoch);
            } else if (seqFromServer != null) {
              ref.read(auctionSeqProvider.notifier).state = seqFromServer;
            }
          } catch (_) {}
        });
      }
      return AuctionModel.fromJson(json);
    },
  );
});

// ── Sequence Matching and Gap Detection ──────────────────────────────────────────

/// Tracks the last processed [seq] ID from the server broadcast.
/// 
/// Initialized to -1. Values 0+ are considered valid sequence IDs used to 
/// detect missed packets in real-time streams.
final auctionSeqProvider = StateProvider<int>((ref) => -1);

/// Session start stamped on `clock.epoch`. A new value resets [auctionSeqProvider].
final liveEpochProvider = StateProvider<int?>((ref) => null);

/// A background logic provider that monitors all sequenced streams for state gaps.
/// 
/// If an event arrives with a `seq` ID much higher than the last known one 
/// (e.g. last=10, incoming=12), it implicitly triggers a 'requestSync' emit 
/// to catch up on missed data.
final auctionGapDetectedProvider = Provider<void>((ref) {
  /// Compares the [incoming] sequence ID with the [last] known one.
  void checkSeq(int? incoming, int auctionId, {int? epoch, int? serverNow}) {
    if (incoming == null) return;
    if (serverNow != null) {
      serverClock.notePassive(serverNow, DateTime.now().millisecondsSinceEpoch);
    }
    final knownEpoch = ref.read(liveEpochProvider);
    if (epoch != null && epoch != knownEpoch) {
      ref.read(liveEpochProvider.notifier).state = epoch;
      ref.read(auctionSeqProvider.notifier).state = incoming;
      return;
    }
    final last = ref.read(auctionSeqProvider);

    if (last == -1) {
      ref.read(auctionSeqProvider.notifier).state = incoming;
      return;
    }

    if (incoming <= last) return;

    if (incoming > last + 1) {
      // Gap detected: missed one or more packets
      assert(() {
        // ignore: avoid_print
        print('[SeqGap] auction=$auctionId gap=${incoming - last - 1} '  
              '(last=$last, received=$incoming) — triggering force sync');
        return true;
      }());
      try {
        if (auctionId > 0) ref.read(socketActionsProvider).requestSync(auctionId);
      } catch (_) {}
    }

    ref.read(auctionSeqProvider.notifier).state = incoming;
  }

  // Cross-reference all streams that provide sequence numbers
  ref.listen<AsyncValue<BidPlacedEvent>>(newBidEventProvider, (_, next) {
    final event = next.valueOrNull;
    if (event == null) return;
    checkSeq(event.clock?.seq ?? event.seq, event.newBid?.auctionId ?? 0, epoch: event.clock?.epoch, serverNow: event.clock?.serverNow);
  });

  ref.listen<AsyncValue<AuctionItemEndedEvent>>(auctionItemEndedProvider, (_, next) {
    final event = next.valueOrNull;
    if (event == null) return;
    checkSeq(event.clock?.seq ?? event.seq, event.auction.id ?? 0, epoch: event.clock?.epoch, serverNow: event.clock?.serverNow);
  });

  ref.listen<AsyncValue<AuctionEndedEvent>>(auctionEndedProvider, (_, next) {
    final event = next.valueOrNull;
    if (event == null) return;
    checkSeq(event.clock?.seq ?? event.seq, event.auctionId, epoch: event.clock?.epoch, serverNow: event.clock?.serverNow);
  });

  ref.listen<AsyncValue<TimerExtendedEvent>>(timerExtendedEventProvider, (_, next) {
    final event = next.valueOrNull;
    if (event == null) return;
    checkSeq(event.clock?.seq ?? event.seq, 0, epoch: event.clock?.epoch, serverNow: event.clock?.serverNow);
  });
});

// ─────────────────────────────────────────────────────────────────────────────

/// High-level wrapper for emitting standardized socket events.
final socketActionsProvider = Provider.autoDispose<SocketActions>((ref) {
  final service = ref.watch(socketServiceProvider);
  return SocketActions._(service);
});

// ── State Broadcast Provider ───────────────────────────────────────────────────

/// Heartbeat stream providing the authoritative server source-of-truth.
/// 
/// Typically emitted every 2 seconds by the server to sync timers, top bids, 
/// and product statuses across all devices.
final auctionStateUpdateProvider =
    StreamProvider.autoDispose<AuctionStateUpdateEvent>((ref) {
      final service = ref.watch(socketServiceProvider);
      return service.getEventStream<AuctionStateUpdateEvent>(
        'auctionStateUpdate',
        (data) {
          final json = Map<String, dynamic>.from(data as Map);
          if (!retainLivePayload(json)) return null;
          return AuctionStateUpdateEvent.fromJson(json);
        },
      );
    });

// ─────────────────────────────────────────────────────────────────────────────

/// A command-pattern helper class for all outgoing WebSocket communication.
/// 
/// Consolidates all 'emit' logic in a central place to ensure consistent 
/// connectivity checks and payload formatting.
class SocketActions {
  final SocketService _service;

  const SocketActions._(this._service);

  /// Requests the server to transition an auction to the 'Live' state.
  Future<void> startLiveAuction(int auctionId, int userId) async {
    await _ensureConnected();
    _service.emitStartLiveAuction(auctionId, userId);
  }

  /// Registers interest in an auction room by joining its namespace.
  Future<void> joinAuction(int auctionId, int userId) async {
    await _ensureConnected();
    _service.emitJoinAuction(auctionId, userId);
  }

  /// Unregisters interest and stops receiving room-specific broadcasts.
  Future<void> leaveAuction(int auctionId, int userId) async {
    await _ensureConnected();
    _service.emitLeaveAuction(auctionId, userId);
  }

  /// Broadcasts a participant chat comment to the entire room.
  Future<void> sendComment(int auctionId, int userId, String comment) async {
    await _ensureConnected();
    _service.emitComment(auctionId, userId, comment);
  }

  /// Submits a competitive bid attempt for a specific product.
  Future<String> placeBid(
    int auctionId,
    int userId,
    double amount,
    int productId,
  ) async {
    await _service.ensureCurrentAuth();
    await _ensureConnected();
    await AnalyticsService.logBidPlaced(
      auctionId: auctionId,
      productId: productId,
      amount: amount,
    );
    final clientBidId =
        'bid-${DateTime.now().microsecondsSinceEpoch}-$productId';
    _service.emitPlaceBid(
      auctionId,
      userId,
      amount,
      productId,
      clientBidId: clientBidId,
    );
    return clientBidId;
  }

  /// Performs an administrative cancellation of the current auction session.
  Future<void> cancelAuction(int auctionId, int userId) async {
    await _ensureConnected();
    _service.emitCancelAuction(auctionId, userId);
  }

  /// Officially awards a product item to a winner.
  Future<void> awardAuction(int auctionId, int userId, String product) async {
    await _ensureConnected();
    _service.emitAwardingAuction(auctionId, userId, product);
  }

  /// Updates the metadata for the product currently being auctioned.
  Future<void> changeCurrentProduct({
    required int auctionId,
    required String product,
    required double minBidPrice,
    required double bidPrice,
    required double actualPrice,
  }) async {
    await _ensureConnected();
    _service.emitChangeCurrentProduct(
      auctionId: auctionId,
      product: product,
      minBidPrice: minBidPrice,
      bidPrice: bidPrice,
      actualPrice: actualPrice,
    );
  }

  /// Manually triggers an 'auctionSync' snapshot from the backend.
  /// 
  /// Usually called automatically by [auctionGapDetectedProvider].
  Future<void> requestSync(int auctionId) async {
    await _ensureConnected();
    _service.emitRequestSync(auctionId);
  }

  /// Internal: Verifies connectivity and handshakes before attempting an emit action.
  Future<void> _ensureConnected() async {
    await ensureSocketConnected(
      isConnected: () => _service.isConnected,
      connect: _service.connect,
    );
  }
}
