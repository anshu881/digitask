import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/order.dart';
import '../providers/app_providers.dart';
import '../widgets/app_footer.dart';
import '../widgets/common_widgets.dart';
import 'order_detail_screen.dart';
import 'settings_screen.dart';

class OrderListScreen extends ConsumerStatefulWidget {
  const OrderListScreen({super.key});

  @override
  ConsumerState<OrderListScreen> createState() => _OrderListScreenState();
}

class _OrderListScreenState extends ConsumerState<OrderListScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ordersProvider);
    final onlineAsync = ref.watch(isOnlineProvider);
    final isOnline = onlineAsync.valueOrNull ?? true;
    final filtered = state.filtered;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Orders'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          SyncBanner(
            isOnline: isOnline,
            pendingCount: state.pendingCount,
            isSyncing: state.isSyncing,
            message: state.lastSyncMessage ?? state.error,
            onSync: () => ref.read(ordersProvider.notifier).syncNow(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _searchController,
              onChanged: (v) =>
                  ref.read(ordersProvider.notifier).setSearchQuery(v),
              decoration: const InputDecoration(
                hintText: 'Search by customer or order ID',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FilterChip(
                    label: const Text('All'),
                    selected: state.statusFilter == null,
                    onSelected: (_) =>
                        ref.read(ordersProvider.notifier).setStatusFilter(null),
                  ),
                ),
                ...OrderStatus.values.map(
                  (s) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FilterChip(
                      label: Text(s.label),
                      selected: state.statusFilter == s,
                      onSelected: (_) => ref
                          .read(ordersProvider.notifier)
                          .setStatusFilter(s),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (state.isLoading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (filtered.isEmpty)
            Expanded(
              child: EmptyState(
                icon: Icons.inbox_outlined,
                title: state.orders.isEmpty
                    ? 'No orders yet'
                    : 'No matching orders',
                subtitle: state.orders.isEmpty
                    ? (state.error ??
                        'Pull to refresh when you are back online.')
                    : 'Try a different filter or search term.',
              ),
            )
          else
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  await ref.read(ordersProvider.notifier).refreshFromServer();
                  await ref.read(ordersProvider.notifier).syncNow();
                },
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(top: 4, bottom: 8),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final order = filtered[index];
                    return OrderCard(
                      order: order,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => OrderDetailScreen(orderId: order.id),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          const AppFooter(),
        ],
      ),
    );
  }
}
