import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/order.dart';
import '../models/sync_operation.dart';
import '../models/user_profile.dart';

/// Local persistence for orders, sync queue, and profile settings.
class LocalStore {
  LocalStore(this._prefs);

  final SharedPreferences _prefs;

  static const _ordersKey = 'orders_v1';
  static const _queueKey = 'sync_queue_v1';
  static const _profileKey = 'profile_v1';
  static const _bootstrappedKey = 'bootstrapped_v1';

  bool get hasBootstrapped => _prefs.getBool(_bootstrappedKey) ?? false;

  Future<void> markBootstrapped() => _prefs.setBool(_bootstrappedKey, true);

  List<Order> loadOrders() {
    final raw = _prefs.getString(_ordersKey);
    if (raw == null || raw.isEmpty) return const [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => Order.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> saveOrders(List<Order> orders) async {
    final encoded = jsonEncode(orders.map((o) => o.toJson()).toList());
    await _prefs.setString(_ordersKey, encoded);
  }

  List<SyncOperation> loadQueue() {
    final raw = _prefs.getString(_queueKey);
    if (raw == null || raw.isEmpty) return const [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) =>
            SyncOperation.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> saveQueue(List<SyncOperation> queue) async {
    final encoded = jsonEncode(queue.map((o) => o.toJson()).toList());
    await _prefs.setString(_queueKey, encoded);
  }

  UserProfile loadProfile() {
    final raw = _prefs.getString(_profileKey);
    if (raw == null || raw.isEmpty) return UserProfile.defaults;
    return UserProfile.fromJson(
      Map<String, dynamic>.from(jsonDecode(raw) as Map),
    );
  }

  Future<void> saveProfile(UserProfile profile) async {
    await _prefs.setString(_profileKey, jsonEncode(profile.toJson()));
  }

  Future<void> clearAll() async {
    await _prefs.remove(_ordersKey);
    await _prefs.remove(_queueKey);
    await _prefs.remove(_profileKey);
    await _prefs.remove(_bootstrappedKey);
  }
}
