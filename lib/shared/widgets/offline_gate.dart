import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_sizes.dart';
import '../../core/theme/text_styles.dart';

/// Blocks the whole app behind a "No internet connection" screen while the
/// phone can't reach our servers. A wallet shouldn't be usable (or show stale
/// balances) offline. The app underneath stays mounted, so nothing is lost:
/// when the connection returns the screen just disappears.
///
/// Checks real reachability (a DNS lookup of the Supabase host), not just
/// "Wi-Fi is on", re-checking every few seconds, on network changes, and when
/// the app comes back to the foreground. Needs two failures in a row before
/// showing, so a single blip doesn't flash the screen.
class OfflineGate extends StatefulWidget {
  final Widget child;
  const OfflineGate({super.key, required this.child});

  @override
  State<OfflineGate> createState() => _OfflineGateState();
}

class _OfflineGateState extends State<OfflineGate> with WidgetsBindingObserver {
  bool _offline = false;
  bool _checking = false;
  int _failures = 0;
  Timer? _timer;
  StreamSubscription? _sub;

  String get _host {
    final url = dotenv.env['SUPABASE_URL'] ?? '';
    final host = Uri.tryParse(url)?.host ?? '';
    return host.isNotEmpty ? host : 'google.com';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _check());
    _sub = Connectivity().onConnectivityChanged.listen((_) => _check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check({bool manual = false}) async {
    if (_checking) return;
    if (manual) setState(() => _checking = true);
    _checking = true;
    bool ok;
    try {
      final r = await InternetAddress.lookup(_host).timeout(const Duration(seconds: 3));
      ok = r.isNotEmpty && r.first.rawAddress.isNotEmpty;
    } catch (_) {
      ok = false;
    }
    _checking = false;
    if (!mounted) return;
    _failures = ok ? 0 : _failures + 1;
    final offline = manual ? !ok : _failures >= 2;
    setState(() => _offline = ok ? false : offline);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_offline)
          Positioned.fill(
            child: Material(
              color: AppColors.white,
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSizes.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 96,
                          height: 96,
                          decoration: const BoxDecoration(
                            color: AppColors.lightBlue,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.wifi_off_rounded, size: 48, color: AppColors.primaryBlue),
                        ),
                        const SizedBox(height: AppSizes.lg),
                        Text('No internet connection', style: AppTextStyles.h2, textAlign: TextAlign.center),
                        const SizedBox(height: AppSizes.sm),
                        Text(
                          'Connect to Wi-Fi or turn on mobile data to use MHU. '
                          'We\'ll reconnect automatically.',
                          style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSizes.xl),
                        SizedBox(
                          width: double.infinity,
                          height: 60,
                          child: ElevatedButton(
                            onPressed: _checking ? null : () => _check(manual: true),
                            child: _checking
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                                  )
                                : const Text('Try again'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
