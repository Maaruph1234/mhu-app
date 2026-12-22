import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/routes/app_router.dart';
import '../../config/routes/app_routes.dart';
import '../services/auth_preferences_service.dart';
import '../services/pin_service.dart';

/// Signs the user out after a period of inactivity, and also if the app sat in
/// the background longer than that. Wrap the whole app with this.
class SessionTimeout extends StatefulWidget {
  final Widget child;
  /// Idle time while the app is open and in use.
  final Duration timeout;
  /// Time away from the app (backgrounded) before a password is needed again.
  final Duration awayTimeout;
  const SessionTimeout({
    super.key,
    required this.child,
    this.timeout = const Duration(minutes: 5),
    this.awayTimeout = const Duration(minutes: 1),
  });

  @override
  State<SessionTimeout> createState() => _SessionTimeoutState();
}

class _SessionTimeoutState extends State<SessionTimeout> with WidgetsBindingObserver {
  Timer? _timer;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reset();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  bool get _signedIn => Supabase.instance.client.auth.currentSession != null;

  void _reset() {
    _timer?.cancel();
    _timer = Timer(widget.timeout, _expire);
  }

  Future<void> _expire() async {
    if (!_signedIn) {
      _reset();
      return;
    }
    // Already on the login/lock screen -- nothing more to do.
    final path = appRouter.routerDelegate.currentConfiguration.uri.path;
    if (path == AppRoutes.login) {
      _reset();
      return;
    }
    // If the user set up biometrics or a login PIN, only LOCK the app: keep
    // the Supabase session so those can unlock it. Without either, the
    // password is the only way in, so sign out fully.
    final prefs = AuthPreferencesService();
    final hasQuickUnlock = (await prefs.isBiometricEnabled() && await prefs.canUseBiometrics()) ||
        await PinService().hasLoginPin();
    if (!hasQuickUnlock) {
      await Supabase.instance.client.auth.signOut();
    }
    appRouter.go(AppRoutes.login);
    final ctx = appRouter.routerDelegate.navigatorKey.currentContext;
    if (ctx != null && ctx.mounted) {
      ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
        SnackBar(content: Text(hasQuickUnlock ? 'App locked. Unlock to continue.' : 'You were signed out due to inactivity.')),
      );
    }
    _reset();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final at = _pausedAt;
      _pausedAt = null;
      if (at != null && DateTime.now().difference(at) >= widget.awayTimeout) {
        _expire();
      } else {
        _reset();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _reset(),
      onPointerMove: (_) => _reset(),
      child: widget.child,
    );
  }
}
