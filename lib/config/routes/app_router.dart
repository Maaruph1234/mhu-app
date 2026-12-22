import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_routes.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/auth/presentation/screens/onboarding_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/auth/presentation/screens/check_email_screen.dart';
import '../../features/auth/presentation/screens/profile_screen.dart';
import '../../features/auth/presentation/screens/notifications_screen.dart';
import '../../features/auth/presentation/screens/security_settings_screen.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/wallet/presentation/screens/wallet_screen.dart';
import '../../features/wallet/presentation/screens/send_money_screen.dart';
import '../../features/wallet/presentation/screens/receive_money_screen.dart';
import '../../features/wallet/presentation/screens/transaction_success_screen.dart';
import '../../features/wallet/presentation/screens/transaction_history_screen.dart';
import '../../features/wallet/presentation/screens/fund_wallet_screen.dart';
import '../../features/dispatch/presentation/screens/price_calculator_screen.dart';
import '../../features/dispatch/presentation/screens/interstate_delivery_screen.dart';
import '../../features/rider/presentation/screens/rider_dashboard_screen.dart';
import '../../features/rider/presentation/screens/delivery_request_screen.dart';
import '../../features/rider/presentation/screens/earnings_screen.dart';
import '../../features/services/presentation/screens/services_screen.dart';
import '../../features/services/presentation/screens/buy_airtime_screen.dart';
import '../../features/services/presentation/screens/esim_screen.dart';
import '../../features/services/presentation/screens/flight_booking_screen.dart';
import '../../features/services/presentation/screens/exam_pins_screen.dart';
import '../../features/services/presentation/screens/referrals_screen.dart';
import '../../features/chat/presentation/screens/chat_screen.dart';

/// Blocks navigation to /rider or /business routes unless the signed-in
/// user has actually onboarded into that role. "Onboarding" here means: a
/// `riders` row exists AND application_status = 'approved' (created via
/// DispatchService.applyToBeRider, wired to RiderEntryScreen's "Apply to
/// be a Rider" flow off profile_screen.dart's "Become a Rider" tap -- see
/// supabase/rider_application_schema.sql) for rider routes, or
/// `users.business_name` is set (collected by "Switch to Business", also
/// in profile_screen.dart) for business routes. Neither check runs against
/// `users.user_type` -- that column is only ever written by the legacy,
/// unused verify-otp function, so it's not a reliable signal.
///
/// This redirects silently to /profile rather than showing an error -- the
/// normal path (RiderEntryScreen / "Switch to Business") already shows the
/// right status screen (apply / under review / re-apply) before this guard
/// would ever fire, so this is really just a deep-link safety net.
Future<String?> _dispatchRoleGuard(BuildContext context, GoRouterState state) async {
  final path = state.matchedLocation;
  // Delivery / dispatch / rider are paused ("Coming soon") and business
  // accounts have been removed: send any deep link or stale navigation to
  // these screens back to Home instead of opening a map or dashboard.
  const pausedPaths = [
    AppRoutes.dispatch,
    AppRoutes.priceCalculator,
    AppRoutes.liveTracking,
    AppRoutes.interstateDelivery,
    AppRoutes.riderDashboard,
    AppRoutes.businessDashboard,
  ];
  if (pausedPaths.any(path.startsWith)) return AppRoutes.home;

  final isRiderPath = path.startsWith(AppRoutes.riderDashboard);
  final isBusinessPath = path.startsWith(AppRoutes.businessDashboard);
  if (!isRiderPath && !isBusinessPath) return null;

  final client = Supabase.instance.client;
  final user = client.auth.currentUser;
  if (user == null) return null; // let auth routing handle unauthenticated users

  try {
    if (isRiderPath) {
      final rider = await client
          .from('riders')
          .select('id, application_status')
          .eq('user_id', user.id)
          .maybeSingle();
      // No row yet, or an application that isn't approved (pending/rejected)
      // -- either way, this account hasn't actually onboarded into the
      // rider role yet. Send them back to /profile, where "Become a Rider"
      // shows the right status (apply / under review / re-apply) instead
      // of letting a pending applicant straight onto the dashboard.
      final status = rider?['application_status'] as String?;
      if (rider == null || (status != null && status != 'approved')) {
        return AppRoutes.profile;
      }
    }

    if (isBusinessPath) {
      final row = await client.from('users').select('business_name').eq('id', user.id).maybeSingle();
      final businessName = row?['business_name'] as String?;
      if (businessName == null || businessName.trim().isEmpty) return AppRoutes.profile;
    }
  } catch (_) {
    // Network/RLS hiccup -- fail open rather than stranding the user on a
    // blank redirect loop; the screens themselves handle missing data.
    return null;
  }

  return null;
}

final GoRouter appRouter = GoRouter(
  initialLocation: AppRoutes.splash,
  redirect: _dispatchRoleGuard,
  routes: [
    GoRoute(
      path: AppRoutes.splash,
      builder: (context, state) => const SplashScreen(),
    ),
    GoRoute(
      path: AppRoutes.onboarding,
      builder: (context, state) => const OnboardingScreen(),
    ),
    GoRoute(
      path: AppRoutes.login,
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: AppRoutes.register,
      builder: (context, state) => const RegisterScreen(),
    ),
    GoRoute(
      path: AppRoutes.checkEmail,
      builder: (context, state) {
        final data = state.extra as Map<String, dynamic>? ?? {};
        return CheckEmailScreen(
          email: data['email'] as String? ?? '',
          phone: data['phone'] as String? ?? '',
          password: data['password'] as String? ?? '',
          userId: data['userId'] as String? ?? '',
          phoneWarning: data['phoneWarning'] as String?,
        );
      },
    ),
    GoRoute(
      path: AppRoutes.home,
      builder: (context, state) => const HomeScreen(),
    ),
    GoRoute(
      path: AppRoutes.wallet,
      builder: (context, state) => const WalletScreen(),
    ),
    GoRoute(
      path: AppRoutes.sendMoney,
      builder: (context, state) => const SendMoneyScreen(),
    ),
    GoRoute(
      path: AppRoutes.receiveMoney,
      builder: (context, state) => const ReceiveMoneyScreen(),
    ),
    GoRoute(
      path: AppRoutes.fundWallet,
      builder: (context, state) => const FundWalletScreen(),
    ),
    GoRoute(
      path: AppRoutes.transactionSuccess,
      builder: (context, state) {
        final data = state.extra as Map<String, dynamic>? ?? {};
        return TransactionSuccessScreen(
          amount: data['amount'] as String? ?? '0',
          recipient: data['recipient'] as String? ?? '',
          reference: data['reference'] as String?,
        );
      },
    ),
    GoRoute(
      path: AppRoutes.transactionHistory,
      builder: (context, state) => const TransactionHistoryScreen(),
    ),
    GoRoute(
      path: AppRoutes.dispatch,
      builder: (context, state) => const SizedBox.shrink(), // paused, redirected to Home
    ),
    GoRoute(
      path: AppRoutes.priceCalculator,
      builder: (context, state) {
        final data = state.extra as Map<String, dynamic>? ?? {};
        return PriceCalculatorScreen(
          pickup: data['pickup'] as String? ?? '',
          dropoff: data['dropoff'] as String? ?? '',
          package: data['package'] as String? ?? 'Medium',
          delivery: data['delivery'] as String? ?? 'Standard',
          distanceKm: data['distanceKm'] as double?,
          durationMinutes: data['durationMinutes'] as double?,
          pickupLat: data['pickupLat'] as double?,
          pickupLng: data['pickupLng'] as double?,
          dropoffLat: data['dropoffLat'] as double?,
          dropoffLng: data['dropoffLng'] as double?,
        );
      },
    ),
    GoRoute(
      path: AppRoutes.liveTracking,
      builder: (context, state) => const SizedBox.shrink(), // paused, redirected to Home
    ),
    GoRoute(
      path: AppRoutes.chat,
      builder: (context, state) {
        final data = state.extra as Map<String, dynamic>? ?? {};
        return ChatScreen(
          riderName: data['riderName'] as String? ?? 'Rider',
          orderId: data['orderId'] as String? ?? '',
        );
      },
    ),
    GoRoute(
      path: AppRoutes.services,
      builder: (context, state) => const ServicesScreen(),
    ),
    GoRoute(
      path: AppRoutes.buyAirtime,
      builder: (context, state) =>
          const BuyAirtimeScreen(serviceType: 'Airtime'),
    ),
    GoRoute(
      path: AppRoutes.buyData,
      builder: (context, state) =>
          const BuyAirtimeScreen(serviceType: 'Data'),
    ),
    GoRoute(
      path: AppRoutes.buyVoice,
      builder: (context, state) =>
          const BuyAirtimeScreen(serviceType: 'Voice Minutes'),
    ),
    GoRoute(
      path: AppRoutes.buyElectricity,
      builder: (context, state) =>
          const BuyAirtimeScreen(serviceType: 'Electricity'),
    ),
    GoRoute(
      path: AppRoutes.buyCableTv,
      builder: (context, state) =>
          const BuyAirtimeScreen(serviceType: 'Cable TV'),
    ),
    GoRoute(
      path: AppRoutes.interstateDelivery,
      builder: (context, state) {
        final fromCity = state.extra as String? ?? 'Abuja';
        return InterstateDeliveryScreen(fromCity: fromCity);
      },
    ),
    GoRoute(
      path: AppRoutes.examPins,
      builder: (context, state) => const ExamPinsScreen(),
    ),
    GoRoute(
      path: AppRoutes.referrals,
      builder: (context, state) => const ReferralsScreen(),
    ),
    GoRoute(
      path: AppRoutes.riderDashboard,
      builder: (context, state) => const RiderDashboardScreen(),
    ),
    GoRoute(
      path: AppRoutes.deliveryRequest,
      builder: (context, state) => const DeliveryRequestScreen(),
    ),
    GoRoute(
      path: AppRoutes.earnings,
      builder: (context, state) => const EarningsScreen(),
    ),
    GoRoute(
      path: AppRoutes.profile,
      builder: (context, state) => const ProfileScreen(),
    ),
    GoRoute(
      path: AppRoutes.notifications,
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: AppRoutes.securitySettings,
      builder: (context, state) => const SecuritySettingsScreen(),
    ),
    GoRoute(
      path: AppRoutes.esim,
      builder: (context, state) => const EsimScreen(),
    ),
    GoRoute(
      path: AppRoutes.flightBooking,
      builder: (context, state) => const FlightBookingScreen(),
    ),
  ],
);
