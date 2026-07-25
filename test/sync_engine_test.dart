import 'package:digitask/data/mock_api.dart';
import 'package:digitask/models/order.dart';
import 'package:digitask/models/sync_operation.dart';
import 'package:digitask/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

Order _order({
  String id = 'ord_1',
  OrderStatus status = OrderStatus.pending,
  int version = 1,
  bool pendingSync = false,
}) {
  final now = DateTime(2026, 1, 1);
  return Order(
    id: id,
    customerName: 'Test User',
    customerEmail: 'test@example.com',
    items: const [OrderItem(name: 'Bean Bag', quantity: 1, unitPrice: 10)],
    status: status,
    notes: '',
    createdAt: now,
    updatedAt: now,
    version: version,
    pendingSync: pendingSync,
  );
}

void main() {
  late MockOrderApi api;
  late SyncEngine engine;

  setUp(() {
    api = MockOrderApi(random: null);
    api.latency = Duration.zero;
    engine = SyncEngine(api: api, uuid: const Uuid());
  });

  group('enqueueStatusUpdate', () {
    test('applies local status change and queues an op', () {
      final orders = [_order()];
      final result = engine.enqueueStatusUpdate(
        orders: orders,
        queue: const [],
        orderId: 'ord_1',
        newStatus: OrderStatus.confirmed,
        notes: 'ok',
      );

      expect(result.orders.single.status, OrderStatus.confirmed);
      expect(result.orders.single.pendingSync, isTrue);
      expect(result.queue, hasLength(1));
      expect(result.queue.single.baseVersion, 1);
      expect(result.queue.single.targetStatus, OrderStatus.confirmed);
      expect(result.queue.single.notes, 'ok');
    });

    test('coalesces multiple updates for the same order', () {
      var result = engine.enqueueStatusUpdate(
        orders: [_order()],
        queue: const [],
        orderId: 'ord_1',
        newStatus: OrderStatus.confirmed,
        notes: 'first',
      );
      result = engine.enqueueStatusUpdate(
        orders: result.orders,
        queue: result.queue,
        orderId: 'ord_1',
        newStatus: OrderStatus.preparing,
        notes: 'second',
      );

      expect(result.queue, hasLength(1));
      expect(result.queue.single.targetStatus, OrderStatus.preparing);
      expect(result.queue.single.baseVersion, 1);
      expect(result.orders.single.status, OrderStatus.preparing);
    });
  });

  group('drainQueue', () {
    test('does nothing while offline', () async {
      final orders = [_order(status: OrderStatus.confirmed, pendingSync: true)];
      final queue = [
        SyncOperation(
          id: 'op1',
          orderId: 'ord_1',
          type: SyncOpType.updateStatus,
          payload: {'status': 'confirmed', 'notes': ''},
          baseVersion: 1,
          createdAt: DateTime.now(),
        ),
      ];

      final result = await engine.drainQueue(
        orders: orders,
        queue: queue,
        isOnline: false,
      );

      expect(result.synced, 0);
      expect(result.remainingQueue, hasLength(1));
      expect(result.orders.single.pendingSync, isTrue);
    });

    test('syncs queued update and clears pending flag', () async {
      // Seed API with matching order version.
      api.online = true;
      final seeded = await api.fetchOrder('ord_1001');
      final local = seeded.copyWith(
        status: OrderStatus.confirmed,
        pendingSync: true,
      );

      final queued = engine.enqueueStatusUpdate(
        orders: [local.copyWith(status: OrderStatus.pending, pendingSync: false)],
        queue: const [],
        orderId: seeded.id,
        newStatus: OrderStatus.confirmed,
        notes: 'ship it',
      );

      final result = await engine.drainQueue(
        orders: queued.orders,
        queue: queued.queue,
        isOnline: true,
      );

      expect(result.synced, 1);
      expect(result.conflicts, isEmpty);
      expect(result.remainingQueue, isEmpty);
      final synced = result.orders.firstWhere((o) => o.id == seeded.id);
      expect(synced.pendingSync, isFalse);
      expect(synced.status, OrderStatus.confirmed);
      expect(synced.version, seeded.version + 1);
    });

    test('detects version conflict when server moved ahead', () async {
      api.online = true;
      final seeded = await api.fetchOrder('ord_1001');

      // Local queues an update based on v1.
      final queued = engine.enqueueStatusUpdate(
        orders: [seeded],
        queue: const [],
        orderId: seeded.id,
        newStatus: OrderStatus.confirmed,
        notes: 'local',
      );

      // Another client updates the server first.
      await api.forceRemoteUpdate(
        id: seeded.id,
        status: OrderStatus.cancelled,
        notes: 'remote cancel',
      );

      final result = await engine.drainQueue(
        orders: queued.orders,
        queue: queued.queue,
        isOnline: true,
      );

      expect(result.synced, 0);
      expect(result.conflicts, hasLength(1));
      expect(result.remainingQueue.single.state, SyncOpState.conflict);
      expect(result.orders.single.hasConflict, isTrue);
      expect(result.conflicts.single.remoteOrder.status, OrderStatus.cancelled);
    });
  });

  group('conflict resolution', () {
    test('keepRemote discards local intent and accepts server', () async {
      api.online = true;
      final seeded = await api.fetchOrder('ord_1001');
      final queued = engine.enqueueStatusUpdate(
        orders: [seeded],
        queue: const [],
        orderId: seeded.id,
        newStatus: OrderStatus.confirmed,
        notes: 'local',
      );
      await api.forceRemoteUpdate(
        id: seeded.id,
        status: OrderStatus.cancelled,
        notes: 'remote',
      );
      final drained = await engine.drainQueue(
        orders: queued.orders,
        queue: queued.queue,
        isOnline: true,
      );
      final conflict = drained.conflicts.single;

      final resolved = engine.resolveKeepRemote(
        orders: drained.orders,
        queue: drained.remainingQueue,
        conflict: conflict,
      );

      expect(resolved.queue, isEmpty);
      expect(resolved.orders.single.status, OrderStatus.cancelled);
      expect(resolved.orders.single.hasConflict, isFalse);
      expect(resolved.orders.single.pendingSync, isFalse);
    });

    test('keepLocal rebases onto server version and pushes intent', () async {
      api.online = true;
      final seeded = await api.fetchOrder('ord_1001');
      final queued = engine.enqueueStatusUpdate(
        orders: [seeded],
        queue: const [],
        orderId: seeded.id,
        newStatus: OrderStatus.confirmed,
        notes: 'local wins',
      );
      await api.forceRemoteUpdate(
        id: seeded.id,
        status: OrderStatus.cancelled,
        notes: 'remote',
      );
      final drained = await engine.drainQueue(
        orders: queued.orders,
        queue: queued.queue,
        isOnline: true,
      );

      final resolved = await engine.resolveKeepLocal(
        orders: drained.orders,
        queue: drained.remainingQueue,
        conflict: drained.conflicts.single,
      );

      expect(resolved.queue, isEmpty);
      expect(resolved.orders.single.status, OrderStatus.confirmed);
      expect(resolved.orders.single.notes, 'local wins');
      expect(resolved.orders.single.hasConflict, isFalse);
      expect(resolved.orders.single.pendingSync, isFalse);

      final server = await api.fetchOrder(seeded.id);
      expect(server.status, OrderStatus.confirmed);
    });
  });
}
