import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'providers/app_providers.dart';
import 'screens/order_list_screen.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const DigiTaskApp(),
    ),
  );
}

class DigiTaskApp extends ConsumerStatefulWidget {
  const DigiTaskApp({super.key});

  @override
  ConsumerState<DigiTaskApp> createState() => _DigiTaskAppState();
}

class _DigiTaskAppState extends ConsumerState<DigiTaskApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(ordersProvider.notifier).bootstrap());
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DigiTask Orders',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const OrderListScreen(),
    );
  }
}
