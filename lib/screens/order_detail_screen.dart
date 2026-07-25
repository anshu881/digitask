import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../models/order.dart';
import '../models/sync_operation.dart';
import '../providers/app_providers.dart';
import '../widgets/app_footer.dart';
import '../widgets/common_widgets.dart';
import 'status_update_screen.dart';

class OrderDetailScreen extends ConsumerWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(ordersProvider);
    Order? order;
    for (final o in state.orders) {
      if (o.id == orderId) {
        order = o;
        break;
      }
    }
    SyncConflict? conflict;
    for (final c in state.conflicts) {
      if (c.operation.orderId == orderId) {
        conflict = c;
        break;
      }
    }

    if (order == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Order')),
        body: const EmptyState(
          icon: Icons.search_off,
          title: 'Order not found',
          subtitle: 'It may have been removed from the local cache.',
        ),
      );
    }

    final current = order;
    final currency = NumberFormat.simpleCurrency();
    final canUpdate = current.status.nextStatuses.isNotEmpty;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(current.id),
        actions: [
          if (canUpdate)
            TextButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => StatusUpdateScreen(orderId: current.id),
                  ),
                );
              },
              child: const Text('Update'),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (current.hasConflict || conflict != null) ...[
                  _ConflictCard(
                    order: current,
                    conflict: conflict,
                    onResolve: (resolution) async {
                      if (conflict == null) return;
                      await ref
                          .read(ordersProvider.notifier)
                          .resolveConflict(conflict, resolution);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              resolution == ConflictResolution.keepLocal
                                  ? 'Kept your local change'
                                  : 'Accepted server version',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                current.customerName,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            StatusBadge(status: current.status),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          current.customerEmail,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 16),
                        _MetaRow(
                          label: 'Version',
                          value: 'v${current.version}',
                        ),
                        _MetaRow(
                          label: 'Created',
                          value: DateFormat.yMMMd()
                              .add_jm()
                              .format(current.createdAt),
                        ),
                        _MetaRow(
                          label: 'Updated',
                          value: DateFormat.yMMMd()
                              .add_jm()
                              .format(current.updatedAt),
                        ),
                        if (current.pendingSync)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Row(
                              children: [
                                Icon(Icons.cloud_upload_outlined,
                                    size: 16, color: scheme.tertiary),
                                const SizedBox(width: 6),
                                Text(
                                  'Waiting to sync',
                                  style: TextStyle(
                                    color: scheme.tertiary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Items',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...current.items.map(
                          (item) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: scheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${item.quantity}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: scheme.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        currency.format(item.unitPrice),
                                        style: TextStyle(
                                          color: scheme.onSurfaceVariant,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  currency.format(item.lineTotal),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(height: 24),
                        Row(
                          children: [
                            const Text(
                              'Total',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const Spacer(),
                            Text(
                              currency.format(current.total),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (current.notes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Notes',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(current.notes),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (canUpdate)
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              StatusUpdateScreen(orderId: current.id),
                        ),
                      );
                    },
                    icon: const Icon(Icons.sync_alt),
                    label: const Text('Update status'),
                  ),
              ],
            ),
          ),
          const AppFooter(),
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConflictCard extends StatelessWidget {
  const _ConflictCard({
    required this.order,
    required this.conflict,
    required this.onResolve,
  });

  final Order order;
  final SyncConflict? conflict;
  final void Function(ConflictResolution) onResolve;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer.withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: scheme.error),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Sync conflict',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              conflict == null
                  ? 'This order changed on the server while a local update was queued.'
                  : 'Your local intent: ${conflict!.operation.targetStatus.label}. '
                      'Server has: ${conflict!.remoteOrder.status.label} '
                      '(v${conflict!.remoteOrder.version}).',
              style: TextStyle(color: scheme.onSurface, height: 1.35),
            ),
            if (conflict != null) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          onResolve(ConflictResolution.keepRemote),
                      child: const Text('Keep remote'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => onResolve(ConflictResolution.keepLocal),
                      child: const Text('Keep local'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
