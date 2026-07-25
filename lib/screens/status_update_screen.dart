import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/order.dart';
import '../providers/app_providers.dart';
import '../widgets/app_footer.dart';
import '../widgets/common_widgets.dart';

class StatusUpdateScreen extends ConsumerStatefulWidget {
  const StatusUpdateScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<StatusUpdateScreen> createState() => _StatusUpdateScreenState();
}

class _StatusUpdateScreenState extends ConsumerState<StatusUpdateScreen> {
  OrderStatus? _selected;
  late final TextEditingController _notesController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final order = ref.read(ordersProvider.notifier).orderById(widget.orderId);
    _notesController = TextEditingController(text: order?.notes ?? '');
    final next = order?.status.nextStatuses ?? const <OrderStatus>[];
    _selected = next.isNotEmpty ? next.first : null;
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final selected = _selected;
    if (selected == null) return;

    setState(() => _saving = true);
    try {
      await ref.read(ordersProvider.notifier).updateStatus(
            orderId: widget.orderId,
            newStatus: selected,
            notes: _notesController.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Status set to ${selected.label}'),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Order? order;
    for (final o in ref.watch(ordersProvider).orders) {
      if (o.id == widget.orderId) {
        order = o;
        break;
      }
    }

    if (order == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Update status')),
        body: const EmptyState(
          icon: Icons.error_outline,
          title: 'Order missing',
          subtitle: 'Return to the list and try again.',
        ),
      );
    }

    final next = order.status.nextStatuses;
    final scheme = Theme.of(context).colorScheme;
    final online = ref.watch(isOnlineProvider).valueOrNull ?? true;

    return Scaffold(
      appBar: AppBar(title: const Text('Update status')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          order.customerName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              'Current',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                            const SizedBox(width: 10),
                            StatusBadge(status: order.status),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  online
                      ? 'Choose the next status. Changes save locally and sync when online.'
                      : 'You are offline. This update will queue and sync later.',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                if (next.isEmpty)
                  const EmptyState(
                    icon: Icons.lock_outline,
                    title: 'Terminal status',
                    subtitle:
                        'Delivered and cancelled orders cannot change further.',
                  )
                else
                  ...next.map((status) {
                    final selected = _selected == status;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: selected
                            ? scheme.primaryContainer.withValues(alpha: 0.55)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => setState(() => _selected = status),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? scheme.primary
                                    : scheme.outlineVariant,
                                width: selected ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  selected
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  color: selected
                                      ? scheme.primary
                                      : scheme.outline,
                                ),
                                const SizedBox(width: 12),
                                StatusBadge(status: status),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                const SizedBox(height: 12),
                TextField(
                  controller: _notesController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Notes',
                    alignLabelWithHint: true,
                    hintText: 'Optional note for this status change',
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: (_selected == null || _saving) ? null : _submit,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(online ? 'Save & sync' : 'Save offline'),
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
