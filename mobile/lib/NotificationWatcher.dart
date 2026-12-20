import 'dart:async';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/auth_store.dart';
import 'package:house_of_tutor/services/in_app_notification_service.dart';

/// Mount once in MaterialApp.builder to keep the global notification badge
/// current while the app is foregrounded.
class NotificationWatcher extends StatefulWidget {
  const NotificationWatcher({super.key});

  @override
  State<NotificationWatcher> createState() => _NotificationWatcherState();
}

class _NotificationWatcherState extends State<NotificationWatcher>
    with WidgetsBindingObserver {
  static const Duration _pollInterval = Duration(seconds: 20);
  Timer? _timer;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    _timer = Timer.periodic(_pollInterval, (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _refresh();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    if (!mounted || _checking) return;
    _checking = true;
    try {
      await AuthStore.instance.hydrate();
      if (!mounted) return;
      final token = AuthStore.instance.token;
      if (token == null || token.isEmpty) {
        NotificationCountStore.clear();
        return;
      }
      await NotificationCountStore.refresh();
    } catch (error) {
      debugPrint('Notification watcher failed: $error');
    } finally {
      _checking = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
