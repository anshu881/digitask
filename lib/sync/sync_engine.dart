import 'package:uuid/uuid.dart';

import '../data/mock_api.dart';
import '../models/order.dart';
import '../models/sync_operation.dart';

/// Result of draining the offline update queue.
class SyncResult {
  const SyncResult({
    required this.synced,
    required this.conflicts,
    required this.failed,
    required this.orders,
    required this.remainingQueue,
  });

  final int synced;
  final List<SyncConflict> conflicts;
  final int failed;
  final List<Order> orders;
  final List<SyncOperation> remainingQueue;

  bool get hasWork => synced > 0 || conflicts.isNotEmpty || failed > 0;
}

/// Offline-first sync engine: local writes enqueue ops; online drain pushes them.
///
/// Conflict policy: optimistic concurrency via [SyncOperation.baseVersion].
/// When the server version differs, the op is marked [SyncOpState.conflict]
/// and surfaced for explicit keep-local / keep-remote resolution.
class SyncEngine {
  SyncEngine({
    required MockOrderApi api,
    Uuid? uuid,
  })  : _api = api,
        _uuid = uuid ?? const Uuid();

  final MockOrderApi _api;
  final Uuid _uuid;

  /// Apply a status change locally and enqueue a sync op.
  ({List<Order> orders, List<SyncOperation> queue}) enqueueStatusUpdate({
    required List<Order> orders,
    required List<SyncOperation> queue,
    required String orderId,
    required OrderStatus newStatus,
    required String notes,
  }) {
    final index = orders.indexWhere((o) => o.id == orderId);
    if (index < 0) {
      throw StateError('Order $orderId not found locally');
    }

    final current = orders[index];
    final updated = current.copyWith(
      status: newStatus,
      notes: notes,
      updatedAt: DateTime.now(),
      pendingSync: true,
      hasConflict: false,
    );

    // Coalesce: replace any queued/failed op for the same order.
    final filtered = queue
        .where((op) =>
            !(op.orderId == orderId &&
                (op.state == SyncOpState.queued ||
                    op.state == SyncOpState.failed)))
        .toList();

    final op = SyncOperation(
      id: _uuid.v4(),
      orderId: orderId,
      type: SyncOpType.updateStatus,
      payload: {
        'status': newStatus.name,
        'notes': notes,
      },
      // Keep original base version if a prior pending op existed for this order.
      baseVersion: () {
        if (!current.pendingSync) return current.version;
        final prior = queue.where((o) => o.orderId == orderId);
        return prior.isEmpty ? current.version : prior.first.baseVersion;
      }(),
      createdAt: DateTime.now(),
    );

    final nextOrders = [...orders]..[index] = updated;
    return (orders: nextOrders, queue: [...filtered, op]);
  }

  /// Push queued operations to the API when online.
  Future<SyncResult> drainQueue({
    required List<Order> orders,
    required List<SyncOperation> queue,
    required bool isOnline,
  }) async {
    if (!isOnline) {
      return SyncResult(
        synced: 0,
        conflicts: const [],
        failed: 0,
        orders: orders,
        remainingQueue: queue,
      );
    }

    _api.online = true;
    var workingOrders = [...orders];
    final remaining = <SyncOperation>[];
    final conflicts = <SyncConflict>[];
    var synced = 0;
    var failed = 0;

    // Preserve conflicted ops for later resolution; process queued/failed.
    for (final op in queue) {
      if (op.state == SyncOpState.conflict) {
        remaining.add(op);
        continue;
      }
      if (op.state == SyncOpState.done) continue;

      final syncing = op.copyWith(state: SyncOpState.syncing);
      try {
        final remote = await _api.updateOrderStatus(
          id: syncing.orderId,
          status: syncing.targetStatus,
          notes: syncing.notes,
          baseVersion: syncing.baseVersion,
        );

        workingOrders = _upsert(
          workingOrders,
          remote.copyWith(pendingSync: false, hasConflict: false),
        );
        synced++;
      } on ApiConflictException catch (e) {
        final local = workingOrders.firstWhere(
          (o) => o.id == syncing.orderId,
          orElse: () => e.serverOrder,
        );
        final conflictedLocal = local.copyWith(
          pendingSync: true,
          hasConflict: true,
        );
        workingOrders = _upsert(workingOrders, conflictedLocal);
        remaining.add(syncing.copyWith(
          state: SyncOpState.conflict,
          errorMessage: e.toString(),
        ));
        conflicts.add(SyncConflict(
          operation: syncing,
          localOrder: conflictedLocal,
          remoteOrder: e.serverOrder,
        ));
      } on ApiOfflineException {
        remaining.add(syncing.copyWith(state: SyncOpState.queued));
        failed++;
        // Stop draining — network dropped mid-sync; keep remaining ops queued.
        final idx = queue.indexWhere((o) => o.id == op.id);
        if (idx >= 0 && idx + 1 < queue.length) {
          remaining.addAll(
            queue.skip(idx + 1).where((o) => o.state != SyncOpState.done),
          );
        }
        break;
      } catch (e) {
        remaining.add(syncing.copyWith(
          state: SyncOpState.failed,
          errorMessage: e.toString(),
        ));
        failed++;
      }
    }

    return SyncResult(
      synced: synced,
      conflicts: conflicts,
      failed: failed,
      orders: workingOrders,
      remainingQueue: remaining,
    );
  }

  /// Resolve a conflict by keeping the local intended change (force overwrite).
  Future<({List<Order> orders, List<SyncOperation> queue})> resolveKeepLocal({
    required List<Order> orders,
    required List<SyncOperation> queue,
    required SyncConflict conflict,
  }) async {
    _api.online = true;
    // Rebase onto current server version, then push local intent.
    final remote = await _api.updateOrderStatus(
      id: conflict.operation.orderId,
      status: conflict.operation.targetStatus,
      notes: conflict.operation.notes,
      baseVersion: conflict.remoteOrder.version,
    );

    final nextOrders = _upsert(
      orders,
      remote.copyWith(pendingSync: false, hasConflict: false),
    );
    final nextQueue =
        queue.where((o) => o.id != conflict.operation.id).toList();
    return (orders: nextOrders, queue: nextQueue);
  }

  /// Resolve a conflict by accepting the server version.
  ({List<Order> orders, List<SyncOperation> queue}) resolveKeepRemote({
    required List<Order> orders,
    required List<SyncOperation> queue,
    required SyncConflict conflict,
  }) {
    final nextOrders = _upsert(
      orders,
      conflict.remoteOrder.copyWith(pendingSync: false, hasConflict: false),
    );
    final nextQueue =
        queue.where((o) => o.id != conflict.operation.id).toList();
    return (orders: nextOrders, queue: nextQueue);
  }

  List<Order> _upsert(List<Order> orders, Order order) {
    final index = orders.indexWhere((o) => o.id == order.id);
    if (index < 0) return [...orders, order];
    final next = [...orders];
    next[index] = order;
    return next;
  }
}
