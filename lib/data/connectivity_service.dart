import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Combines real device connectivity with an optional offline simulation flag.
class ConnectivityService {
  ConnectivityService({
    Connectivity? connectivity,
    bool Function()? simulateOffline,
  })  : _connectivity = connectivity ?? Connectivity(),
        _simulateOffline = simulateOffline ?? (() => false);

  final Connectivity _connectivity;
  final bool Function() _simulateOffline;

  StreamSubscription<List<ConnectivityResult>>? _sub;
  final _controller = StreamController<bool>.broadcast();
  bool _deviceOnline = true;

  Stream<bool> get onlineStream => _controller.stream;

  bool get isOnline => !_simulateOffline() && _deviceOnline;

  Future<void> start() async {
    final initial = await _connectivity.checkConnectivity();
    _deviceOnline = _isOnlineResult(initial);
    _controller.add(isOnline);

    _sub = _connectivity.onConnectivityChanged.listen((results) {
      _deviceOnline = _isOnlineResult(results);
      _controller.add(isOnline);
    });
  }

  void notifySimulatedChange() {
    _controller.add(isOnline);
  }

  bool _isOnlineResult(List<ConnectivityResult> results) {
    if (results.isEmpty) return false;
    return results.any((r) => r != ConnectivityResult.none);
  }

  Future<void> dispose() async {
    await _sub?.cancel();
    await _controller.close();
  }
}
