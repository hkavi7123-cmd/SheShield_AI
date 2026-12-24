import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

enum AppConnectivityState { online, offline }

/// Reports network-interface availability. A connected interface does not
/// guarantee that the internet or Firebase is reachable.
class ConnectivityService extends ChangeNotifier {
  ConnectivityService._();

  static final ConnectivityService instance = ConnectivityService._();

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  AppConnectivityState _state = AppConnectivityState.offline;

  AppConnectivityState get state => _state;
  bool get isOffline => _state == AppConnectivityState.offline;

  Future<void> initialize() async {
    if (_subscription != null) return;
    try {
      _setResult(await Connectivity().checkConnectivity());
      _subscription = Connectivity().onConnectivityChanged.listen(
        _setResult,
        onError: (_) => _setOffline(),
      );
    } catch (_) {
      _setOffline();
    }
  }

  void _setResult(List<ConnectivityResult> results) {
    if (results.isEmpty || results.every((result) => result == ConnectivityResult.none)) {
      _setOffline();
      return;
    }
    if (_state == AppConnectivityState.online) return;
    _state = AppConnectivityState.online;
    notifyListeners();
  }

  void _setOffline() {
    if (_state == AppConnectivityState.offline) return;
    _state = AppConnectivityState.offline;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
