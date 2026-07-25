import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/connectivity_service.dart';
import '../data/local_store.dart';
import '../data/mock_api.dart';
import '../models/order.dart';
import '../models/sync_operation.dart';
import '../models/user_profile.dart';
import '../sync/sync_engine.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('Override SharedPreferences in main()');
});

final localStoreProvider = Provider<LocalStore>((ref) {
  return LocalStore(ref.watch(sharedPreferencesProvider));
});

final mockApiProvider = Provider<MockOrderApi>((ref) => MockOrderApi());

final syncEngineProvider = Provider<SyncEngine>((ref) {
  return SyncEngine(api: ref.watch(mockApiProvider));
});

final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  final store = ref.watch(localStoreProvider);
  final service = ConnectivityService(
    simulateOffline: () => store.loadProfile().simulateOffline,
  );
  ref.onDispose(service.dispose);
  return service;
});

final isOnlineProvider = StreamProvider<bool>((ref) async* {
  final service = ref.watch(connectivityServiceProvider);
  await service.start();
  yield service.isOnline;
  yield* service.onlineStream;
});

class OrdersState {
  const OrdersState({
    this.orders = const [],
    this.queue = const [],
    this.conflicts = const [],
    this.isLoading = false,
    this.isSyncing = false,
    this.error,
    this.statusFilter,
    this.searchQuery = '',
    this.lastSyncMessage,
  });

  final List<Order> orders;
  final List<SyncOperation> queue;
  final List<SyncConflict> conflicts;
  final bool isLoading;
  final bool isSyncing;
  final String? error;
  final OrderStatus? statusFilter;
  final String searchQuery;
  final String? lastSyncMessage;

  int get pendingCount =>
      queue.where((o) => o.state != SyncOpState.done).length;

  List<Order> get filtered {
    var list = List<Order>.from(orders);
    if (statusFilter != null) {
      list = list.where((o) => o.status == statusFilter).toList();
    }
    final q = searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list
          .where((o) =>
              o.id.toLowerCase().contains(q) ||
              o.customerName.toLowerCase().contains(q) ||
              o.customerEmail.toLowerCase().contains(q))
          .toList();
    }
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  OrdersState copyWith({
    List<Order>? orders,
    List<SyncOperation>? queue,
    List<SyncConflict>? conflicts,
    bool? isLoading,
    bool? isSyncing,
    String? error,
    OrderStatus? statusFilter,
    bool clearStatusFilter = false,
    String? searchQuery,
    String? lastSyncMessage,
    bool clearError = false,
  }) {
    return OrdersState(
      orders: orders ?? this.orders,
      queue: queue ?? this.queue,
      conflicts: conflicts ?? this.conflicts,
      isLoading: isLoading ?? this.isLoading,
      isSyncing: isSyncing ?? this.isSyncing,
      error: clearError ? null : (error ?? this.error),
      statusFilter:
          clearStatusFilter ? null : (statusFilter ?? this.statusFilter),
      searchQuery: searchQuery ?? this.searchQuery,
      lastSyncMessage: lastSyncMessage ?? this.lastSyncMessage,
    );
  }
}

class OrdersNotifier extends StateNotifier<OrdersState> {
  OrdersNotifier({
    required LocalStore store,
    required MockOrderApi api,
    required SyncEngine engine,
    required ConnectivityService connectivity,
    required bool Function() autoSyncEnabled,
  })  : _store = store,
        _api = api,
        _engine = engine,
        _connectivity = connectivity,
        _autoSyncEnabled = autoSyncEnabled,
        super(const OrdersState()) {
    _onlineSub = connectivity.onlineStream.listen((online) {
      if (online && autoSyncEnabled()) {
        syncNow();
      }
    });
  }

  final LocalStore _store;
  final MockOrderApi _api;
  final SyncEngine _engine;
  final ConnectivityService _connectivity;
  final bool Function() _autoSyncEnabled;
  StreamSubscription<bool>? _onlineSub;

  Future<void> bootstrap() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final localOrders = _store.loadOrders();
      final queue = _store.loadQueue();

      if (!_store.hasBootstrapped || localOrders.isEmpty) {
        if (_connectivity.isOnline) {
          _api.online = true;
          final remote = await _api.fetchOrders();
          await _store.saveOrders(remote);
          await _store.markBootstrapped();
          state = state.copyWith(
            orders: remote,
            queue: queue,
            isLoading: false,
          );
        } else if (localOrders.isNotEmpty) {
          state = state.copyWith(
            orders: localOrders,
            queue: queue,
            isLoading: false,
          );
        } else {
          state = state.copyWith(
            isLoading: false,
            error: 'No cached orders and device is offline.',
          );
        }
      } else {
        state = state.copyWith(
          orders: localOrders,
          queue: queue,
          isLoading: false,
        );
        if (_connectivity.isOnline && _autoSyncEnabled()) {
          await refreshFromServer();
          await syncNow();
        }
      }
    } catch (e) {
      final fallback = _store.loadOrders();
      state = state.copyWith(
        orders: fallback,
        queue: _store.loadQueue(),
        isLoading: false,
        error: fallback.isEmpty ? e.toString() : 'Showing cached data. $e',
      );
    }
  }

  Future<void> refreshFromServer() async {
    if (!_connectivity.isOnline) {
      state = state.copyWith(error: 'Cannot refresh while offline.');
      return;
    }
    try {
      _api.online = true;
      final remote = await _api.fetchOrders();
      // Preserve local pending/conflict flags for in-flight orders.
      final pendingIds = {
        for (final o in state.orders.where((o) => o.pendingSync || o.hasConflict))
          o.id: o,
      };
      final merged = remote.map((r) {
        final local = pendingIds[r.id];
        if (local == null) return r;
        return local;
      }).toList();

      await _store.saveOrders(merged);
      state = state.copyWith(orders: merged, clearError: true);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  void setStatusFilter(OrderStatus? status) {
    if (status == null) {
      state = state.copyWith(clearStatusFilter: true);
    } else {
      state = state.copyWith(statusFilter: status);
    }
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  Order? orderById(String id) {
    try {
      return state.orders.firstWhere((o) => o.id == id);
    } catch (_) {
      return null;
    }
  }

  Future<void> updateStatus({
    required String orderId,
    required OrderStatus newStatus,
    required String notes,
  }) async {
    final result = _engine.enqueueStatusUpdate(
      orders: state.orders,
      queue: state.queue,
      orderId: orderId,
      newStatus: newStatus,
      notes: notes,
    );
    await _persist(result.orders, result.queue);
    state = state.copyWith(
      orders: result.orders,
      queue: result.queue,
      lastSyncMessage: 'Saved locally — queued for sync',
      clearError: true,
    );

    if (_connectivity.isOnline && _autoSyncEnabled()) {
      await syncNow();
    }
  }

  Future<void> syncNow() async {
    if (state.isSyncing) return;
    if (!_connectivity.isOnline) {
      state = state.copyWith(lastSyncMessage: 'Offline — changes stay queued');
      return;
    }

    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      _api.online = true;
      final result = await _engine.drainQueue(
        orders: state.orders,
        queue: state.queue,
        isOnline: true,
      );
      await _persist(result.orders, result.remainingQueue);

      String message;
      if (result.conflicts.isNotEmpty) {
        message =
            '${result.synced} synced, ${result.conflicts.length} conflict(s)';
      } else if (result.synced > 0) {
        message = 'Synced ${result.synced} update(s)';
      } else if (result.failed > 0) {
        message = '${result.failed} update(s) failed';
      } else {
        message = 'Everything up to date';
      }

      state = state.copyWith(
        orders: result.orders,
        queue: result.remainingQueue,
        conflicts: result.conflicts,
        isSyncing: false,
        lastSyncMessage: message,
      );
    } catch (e) {
      state = state.copyWith(isSyncing: false, error: e.toString());
    }
  }

  Future<void> resolveConflict(
    SyncConflict conflict,
    ConflictResolution resolution,
  ) async {
    try {
      if (resolution == ConflictResolution.keepLocal) {
        final result = await _engine.resolveKeepLocal(
          orders: state.orders,
          queue: state.queue,
          conflict: conflict,
        );
        await _persist(result.orders, result.queue);
        state = state.copyWith(
          orders: result.orders,
          queue: result.queue,
          conflicts:
              state.conflicts.where((c) => c.operation.id != conflict.operation.id).toList(),
          lastSyncMessage: 'Conflict resolved — kept local',
          clearError: true,
        );
      } else {
        final result = _engine.resolveKeepRemote(
          orders: state.orders,
          queue: state.queue,
          conflict: conflict,
        );
        await _persist(result.orders, result.queue);
        state = state.copyWith(
          orders: result.orders,
          queue: result.queue,
          conflicts:
              state.conflicts.where((c) => c.operation.id != conflict.operation.id).toList(),
          lastSyncMessage: 'Conflict resolved — kept remote',
          clearError: true,
        );
      }
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  /// Creates a remote change so the next local sync hits a version conflict.
  Future<void> simulateRemoteEdit(String orderId) async {
    if (!_connectivity.isOnline) {
      state = state.copyWith(error: 'Go online to simulate a remote edit.');
      return;
    }
    final order = orderById(orderId);
    if (order == null) return;

    final next = order.status.nextStatuses.isNotEmpty
        ? order.status.nextStatuses.first
        : OrderStatus.cancelled;

    _api.online = true;
    await _api.forceRemoteUpdate(
      id: orderId,
      status: next,
      notes: 'Updated by another device',
    );
    state = state.copyWith(
      lastSyncMessage:
          'Remote edit applied on server. Update this order offline to demo conflict.',
    );
  }

  Future<void> _persist(List<Order> orders, List<SyncOperation> queue) async {
    await _store.saveOrders(orders);
    await _store.saveQueue(queue);
  }

  @override
  void dispose() {
    _onlineSub?.cancel();
    super.dispose();
  }
}

final ordersProvider =
    StateNotifierProvider<OrdersNotifier, OrdersState>((ref) {
  final store = ref.watch(localStoreProvider);
  return OrdersNotifier(
    store: store,
    api: ref.watch(mockApiProvider),
    engine: ref.watch(syncEngineProvider),
    connectivity: ref.watch(connectivityServiceProvider),
    autoSyncEnabled: () => store.loadProfile().autoSync,
  );
});

class ProfileNotifier extends StateNotifier<UserProfile> {
  ProfileNotifier(this._store, this._connectivity)
      : super(_store.loadProfile());

  final LocalStore _store;
  final ConnectivityService _connectivity;

  Future<void> update(UserProfile profile) async {
    state = profile;
    await _store.saveProfile(profile);
    _connectivity.notifySimulatedChange();
  }

  Future<void> setSimulateOffline(bool value) async {
    await update(state.copyWith(simulateOffline: value));
  }

  Future<void> setAutoSync(bool value) async {
    await update(state.copyWith(autoSync: value));
  }

  Future<void> setName(String name) async {
    await update(state.copyWith(name: name));
  }

  Future<void> setEmail(String email) async {
    await update(state.copyWith(email: email));
  }
}

final profileProvider =
    StateNotifierProvider<ProfileNotifier, UserProfile>((ref) {
  return ProfileNotifier(
    ref.watch(localStoreProvider),
    ref.watch(connectivityServiceProvider),
  );
});
