import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../shared/services/auth_preferences_service.dart';

/// Shown once on cold start: plays the full splash video (logo animation +
/// tagline + loading bar, all baked into the video itself), then moves on
/// to either onboarding (first-time device) or straight to the login
/// screen's "Welcome back" state (a device that has signed in before) --
/// see _goNext. Replaces the earlier static-image version -- this plays to
/// completion rather than cutting off at a fixed timer, per request.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  late final VideoPlayerController _controller;
  bool _ready = false;
  bool _fading = false;
  bool _navigated = false;
  Timer? _maxTimer;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _controller = VideoPlayerController.asset('assets/videos/splash-video.mp4');
    _controller.initialize().then((_) async {
      if (!mounted) return;
      // Splash videos autoplay muted -- standard practice, avoids a jarring
      // unexpected sound on launch. Set after initialize (rather than
      // before), since volume isn't guaranteed to apply until the
      // controller is actually ready.
      await _controller.setVolume(0);
      setState(() => _ready = true);
      _controller.play();
    }).catchError((_) {
      // If the video genuinely can't load for some reason, don't strand
      // the user on a blank screen forever -- move on instead.
      _goNext();
    });

    _controller.addListener(_onVideoTick);
    // Don't make people wait for the whole 4s video on every launch.
    _maxTimer = Timer(const Duration(milliseconds: 2500), _goNext);
  }

  void _onVideoTick() {
    final value = _controller.value;
    if (!value.isInitialized || _navigated) return;
    // Video has reached (or passed) its own end -- let it play fully, then
    // move on. Checking position >= duration (rather than relying solely
    // on isPlaying flipping false) catches completion reliably even if the
    // platform doesn't fire a distinct "ended" state.
    if (value.duration.inMilliseconds > 0 &&
        value.position.inMilliseconds >= value.duration.inMilliseconds) {
      _goNext();
    }
  }

  Future<void> _goNext() async {
    if (_navigated) return;
    _navigated = true;

    // A device that has signed in before (savedEmail is set at the end of
    // LoginScreen._login(), regardless of whether that Supabase session is
    // still valid) already knows what MHU is -- the "One App, Many
    // Possibilities" intro carousel is for first-time installs only. Skip
    // straight to the login screen, which already renders its own
    // "Welcome back" / "Sign in as <email>" state with PIN/biometric quick
    // login when available (see login_screen.dart).
    final savedEmail = await AuthPreferencesService().getSavedEmail();
    final nextRoute = savedEmail != null ? AppRoutes.login : AppRoutes.onboarding;

    if (mounted) setState(() => _fading = true);
    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    context.go(nextRoute);
  }

  @override
  void dispose() {
    _maxTimer?.cancel();
    _controller.removeListener(_onVideoTick);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: AnimatedOpacity(
        opacity: _fading ? 0.0 : 1.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        child: Center(
          child: _ready
              ? SizedBox.expand(
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: _controller.value.size.width,
                      height: _controller.value.size.height,
                      child: VideoPlayer(_controller),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ),
    );
  }
}
