import 'dart:async';
import 'dart:math';

import '../models/order.dart';

/// In-memory mock REST API with versioned writes for conflict detection.
///
/// Simulates network latency and can throw when [online] is false.
class MockOrderApi {
  MockOrderApi({Random? random}) : _random = random ?? Random(42) {
    _seed();
  }

  final Random _random;
  final Map<String, Order> _orders = {};
  bool online = true;
  Duration latency = const Duration(milliseconds: 280);

  void _seed() {
    final now = DateTime.now();
    final seed = <Order>[
      Order(
        id: 'ord_1001',
        customerName: 'Maya Chen',
        customerEmail: 'maya.chen@example.com',
        items: const [
          OrderItem(name: 'Espresso Blend 1kg', quantity: 2, unitPrice: 24.50),
          OrderItem(name: 'Ceramic Mug', quantity: 4, unitPrice: 12.00),
        ],
        status: OrderStatus.pending,
        notes: 'Gift wrap if possible',
        createdAt: now.subtract(const Duration(hours: 5)),
        updatedAt: now.subtract(const Duration(hours: 5)),
        version: 1,
      ),
      Order(
        id: 'ord_1002',
        customerName: 'Jordan Blake',
        customerEmail: 'j.blake@example.com',
        items: const [
          OrderItem(name: 'Cold Brew Concentrate', quantity: 6, unitPrice: 18.00),
        ],
        status: OrderStatus.confirmed,
        notes: '',
        createdAt: now.subtract(const Duration(hours: 12)),
        updatedAt: now.subtract(const Duration(hours: 3)),
        version: 2,
      ),
      Order(
        id: 'ord_1003',
        customerName: 'Sam Okonkwo',
        customerEmail: 'sam.o@example.com',
        items: const [
          OrderItem(name: 'Pour-Over Kit', quantity: 1, unitPrice: 89.00),
          OrderItem(name: 'Filters (100pk)', quantity: 2, unitPrice: 8.50),
        ],
        status: OrderStatus.preparing,
        notes: 'Leave at side door',
        createdAt: now.subtract(const Duration(days: 1)),
        updatedAt: now.subtract(const Duration(hours: 1)),
        version: 3,
      ),
      Order(
        id: 'ord_1004',
        customerName: 'Riley Patel',
        customerEmail: 'riley.p@example.com',
        items: const [
          OrderItem(name: 'Single Origin — Ethiopia', quantity: 3, unitPrice: 22.00),
        ],
        status: OrderStatus.outForDelivery,
        notes: 'Call on arrival',
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(minutes: 40)),
        version: 4,
      ),
      Order(
        id: 'ord_1005',
        customerName: 'Casey Nguyen',
        customerEmail: 'casey.n@example.com',
        items: const [
          OrderItem(name: 'Latte Art Pitcher', quantity: 1, unitPrice: 34.00),
          OrderItem(name: 'Tamper 58mm', quantity: 1, unitPrice: 45.00),
        ],
        status: OrderStatus.delivered,
        notes: '',
        createdAt: now.subtract(const Duration(days: 4)),
        updatedAt: now.subtract(const Duration(days: 3)),
        version: 5,
      ),
      Order(
        id: 'ord_1006',
        customerName: 'Taylor Brooks',
        customerEmail: 't.brooks@example.com',
        items: const [
          OrderItem(name: 'Decaf House Blend', quantity: 5, unitPrice: 19.50),
        ],
        status: OrderStatus.cancelled,
        notes: 'Customer requested cancel',
        createdAt: now.subtract(const Duration(days: 3)),
        updatedAt: now.subtract(const Duration(days: 2)),
        version: 2,
      ),
      Order(
        id: 'ord_1007',
        customerName: 'Avery Kim',
        customerEmail: 'avery.kim@example.com',
        items: const [
          OrderItem(name: 'Subscription Box — Monthly', quantity: 1, unitPrice: 42.00),
        ],
        status: OrderStatus.pending,
        notes: 'First month promo',
        createdAt: now.subtract(const Duration(hours: 2)),
        updatedAt: now.subtract(const Duration(hours: 2)),
        version: 1,
      ),
      Order(
        id: 'ord_1008',
        customerName: 'Morgan Lee',
        customerEmail: 'morgan.lee@example.com',
        items: const [
          OrderItem(name: 'Grinder Burrs', quantity: 1, unitPrice: 65.00),
          OrderItem(name: 'Cleaning Tablets', quantity: 3, unitPrice: 9.00),
        ],
        status: OrderStatus.confirmed,
        notes: '',
        createdAt: now.subtract(const Duration(hours: 8)),
        updatedAt: now.subtract(const Duration(hours: 6)),
        version: 2,
      ),
    ];

    for (final order in seed) {
      _orders[order.id] = order;
    }
  }

  Future<void> _delay() async {
    final jitter = _random.nextInt(120);
    await Future<void>.delayed(latency + Duration(milliseconds: jitter));
  }

  void _ensureOnline() {
    if (!online) {
      throw const ApiOfflineException();
    }
  }

  Future<List<Order>> fetchOrders() async {
    await _delay();
    _ensureOnline();
    final list = _orders.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list.map(_clone).toList();
  }

  Future<Order> fetchOrder(String id) async {
    await _delay();
    _ensureOnline();
    final order = _orders[id];
    if (order == null) throw ApiNotFoundException(id);
    return _clone(order);
  }

  /// Optimistic concurrency: client must send [baseVersion] matching server.
  Future<Order> updateOrderStatus({
    required String id,
    required OrderStatus status,
    required String notes,
    required int baseVersion,
  }) async {
    await _delay();
    _ensureOnline();
    final current = _orders[id];
    if (current == null) throw ApiNotFoundException(id);

    if (current.version != baseVersion) {
      throw ApiConflictException(serverOrder: _clone(current));
    }

    final updated = current.copyWith(
      status: status,
      notes: notes,
      updatedAt: DateTime.now(),
      version: current.version + 1,
      pendingSync: false,
      hasConflict: false,
    );
    _orders[id] = updated;
    return _clone(updated);
  }

  /// Simulates another client updating the order (for conflict demos).
  Future<Order> forceRemoteUpdate({
    required String id,
    required OrderStatus status,
    String? notes,
  }) async {
    final current = _orders[id];
    if (current == null) throw ApiNotFoundException(id);
    final updated = current.copyWith(
      status: status,
      notes: notes ?? current.notes,
      updatedAt: DateTime.now(),
      version: current.version + 1,
    );
    _orders[id] = updated;
    return _clone(updated);
  }

  Order _clone(Order o) => Order.fromJson(o.toJson());
}

class ApiOfflineException implements Exception {
  const ApiOfflineException();

  @override
  String toString() => 'API is offline';
}

class ApiNotFoundException implements Exception {
  const ApiNotFoundException(this.id);
  final String id;

  @override
  String toString() => 'Order not found: $id';
}

class ApiConflictException implements Exception {
  const ApiConflictException({required this.serverOrder});
  final Order serverOrder;

  @override
  String toString() =>
      'Version conflict for ${serverOrder.id} (server v${serverOrder.version})';
}
