import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/update_provider.dart';
import 'force_update_screen.dart';

/// Wraps the application inside [MaterialApp.builder] to run automatic GitHub
/// update checks on launch and resume, and presents [ForceUpdateScreen] as an
/// opaque, non-dismissible route whenever a newer release is confirmed online.
class UpdateGate extends ConsumerStatefulWidget {
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  const UpdateGate({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  @override
  ConsumerState<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends ConsumerState<UpdateGate>
    with WidgetsBindingObserver {
  Route<void>? _forceUpdateRoute;
  bool _syncScheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(updateProvider.notifier).checkForUpdates(manual: false);
      _syncForceUpdateRoute();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref.read(updateProvider.notifier).onAppResumed();
    }
  }

  void _syncForceUpdateRoute() {
    if (_syncScheduled) return;
    _syncScheduled = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (!mounted) return;

      final navigator = widget.navigatorKey.currentState;
      if (navigator == null) return;

      final currentBlocking = ref.read(updateProvider).isForceUpdateBlocking;
      final existingRoute = _forceUpdateRoute;

      if (currentBlocking) {
        if (existingRoute == null || !existingRoute.isActive) {
          final route = PageRouteBuilder<void>(
            settings: const RouteSettings(name: '/force_update'),
            opaque: true,
            barrierDismissible: false,
            transitionDuration: const Duration(milliseconds: 220),
            reverseTransitionDuration: const Duration(milliseconds: 180),
            pageBuilder: (_, __, ___) => const ForceUpdateScreen(),
            transitionsBuilder: (_, animation, __, child) {
              return FadeTransition(opacity: animation, child: child);
            },
          );
          _forceUpdateRoute = route;
          navigator.push(route).whenComplete(() {
            if (_forceUpdateRoute == route) {
              _forceUpdateRoute = null;
            }
          });
        }
      } else if (existingRoute != null) {
        _forceUpdateRoute = null;
        if (existingRoute.isActive) {
          navigator.removeRoute(existingRoute);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(
      updateProvider.select((s) => s.isForceUpdateBlocking),
      (_, __) => _syncForceUpdateRoute(),
    );

    return widget.child;
  }
}
