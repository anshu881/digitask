import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../widgets/app_footer.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(profileProvider);
    _nameController = TextEditingController(text: profile.name);
    _emailController = TextEditingController(text: profile.email);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final orders = ref.watch(ordersProvider);
    final isOnline = ref.watch(isOnlineProvider).valueOrNull ?? true;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile & settings')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: scheme.primaryContainer,
                          child: Text(
                            profile.name.isNotEmpty
                                ? profile.name.characters.first.toUpperCase()
                                : '?',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                ),
                              ),
                              Text(
                                profile.role,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Profile',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(labelText: 'Display name'),
                  onSubmitted: (v) =>
                      ref.read(profileProvider.notifier).setName(v.trim()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _emailController,
                  decoration: const InputDecoration(labelText: 'Email'),
                  keyboardType: TextInputType.emailAddress,
                  onSubmitted: (v) =>
                      ref.read(profileProvider.notifier).setEmail(v.trim()),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () async {
                      await ref.read(profileProvider.notifier).update(
                            profile.copyWith(
                              name: _nameController.text.trim(),
                              email: _emailController.text.trim(),
                            ),
                          );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Profile saved')),
                        );
                      }
                    },
                    child: const Text('Save profile'),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Sync & connectivity',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 8),
                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: const Text('Simulate offline'),
                        subtitle: Text(
                          isOnline
                              ? 'Device can reach the mock API'
                              : 'Writes queue until you reconnect',
                        ),
                        value: profile.simulateOffline,
                        onChanged: (v) async {
                          await ref
                              .read(profileProvider.notifier)
                              .setSimulateOffline(v);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  v
                                      ? 'Offline simulation on'
                                      : 'Back online — syncing…',
                                ),
                              ),
                            );
                          }
                          if (!v) {
                            await ref.read(ordersProvider.notifier).syncNow();
                          }
                        },
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        title: const Text('Auto-sync when online'),
                        subtitle: const Text(
                          'Drain the update queue as soon as connectivity returns',
                        ),
                        value: profile.autoSync,
                        onChanged: (v) => ref
                            .read(profileProvider.notifier)
                            .setAutoSync(v),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        title: const Text('Pending sync ops'),
                        trailing: Text(
                          '${orders.pendingCount}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      ListTile(
                        title: const Text('Open conflicts'),
                        trailing: Text(
                          '${orders.conflicts.length}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: orders.conflicts.isEmpty
                                ? null
                                : scheme.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Conflict demo',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 8),
                Text(
                  'Simulate another device editing an order on the server, '
                  'then update the same order locally to produce a version conflict.',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: orders.orders.isEmpty
                      ? null
                      : () async {
                          final firstEditable = orders.orders.firstWhere(
                            (o) => o.status.nextStatuses.isNotEmpty,
                            orElse: () => orders.orders.first,
                          );
                          await ref
                              .read(ordersProvider.notifier)
                              .simulateRemoteEdit(firstEditable.id);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Remote edit on ${firstEditable.id}. '
                                  'Now update it (ideally offline) to conflict.',
                                ),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.devices),
                  label: const Text('Simulate remote edit'),
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: () =>
                      ref.read(ordersProvider.notifier).syncNow(),
                  icon: const Icon(Icons.sync),
                  label: const Text('Sync now'),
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
