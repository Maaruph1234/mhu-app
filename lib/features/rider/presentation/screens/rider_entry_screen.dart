import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/services/dispatch_service.dart';
import '../../../../shared/widgets/mhu_button.dart';
import 'rider_application_screen.dart';

/// What "Become a Rider" on the profile screen now opens, replacing the
/// old behavior of silently creating a blank riders row and dropping the
/// user straight onto the rider dashboard with no application step at all.
///
/// Three states, based on the caller's own riders row (if any):
///   - none yet          -> "Apply to be a Rider" (opens the application form)
///   - application_status == 'pending'  -> "Application under review"
///   - application_status == 'rejected' -> can re-apply
///   - application_status == 'approved' -> "Login as a Rider" -> dashboard
class RiderEntryScreen extends StatefulWidget {
  const RiderEntryScreen({super.key});

  @override
  State<RiderEntryScreen> createState() => _RiderEntryScreenState();
}

class _RiderEntryScreenState extends State<RiderEntryScreen> {
  Rider? _rider;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final rider = await DispatchService.getMyRiderRow();
    if (mounted) {
      setState(() {
        _rider = rider;
        _loading = false;
      });
    }
  }

  Future<void> _apply() async {
    final applied = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const RiderApplicationScreen()),
    );
    if (applied == true) _load();
  }

  void _loginAsRider() {
    context.push(AppRoutes.riderDashboard);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text('Become a Rider', style: AppTextStyles.h3),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primaryBlue))
          : Padding(
              padding: const EdgeInsets.all(AppSizes.pagePadding),
              child: _buildBody(),
            ),
    );
  }

  Widget _buildBody() {
    final rider = _rider;

    if (rider == null) {
      return _StatusCard(
        icon: Icons.delivery_dining_rounded,
        iconColor: AppColors.primaryBlue,
        title: 'Deliver with MHU',
        message: 'Earn money making deliveries on your own schedule. Apply in a couple of minutes — vehicle details and ID are all we need to get started.',
        button: MhuButton(label: 'Apply to be a Rider', onPressed: _apply),
      );
    }

    if (rider.isPending) {
      return _StatusCard(
        icon: Icons.hourglass_top_rounded,
        iconColor: AppColors.warning,
        title: 'Application under review',
        message: 'Thanks for applying! We\'re reviewing your details (${rider.vehicleType ?? 'vehicle'} · plate ${rider.plateNumber ?? '—'}). This usually doesn\'t take long — check back soon.',
        button: OutlinedButton(
          onPressed: _load,
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AppColors.primaryBlue),
            minimumSize: const Size(double.infinity, AppSizes.buttonHeight),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
          ),
          child: Text('Check Status', style: AppTextStyles.buttonText.copyWith(color: AppColors.primaryBlue)),
        ),
      );
    }

    if (rider.isRejected) {
      return _StatusCard(
        icon: Icons.cancel_outlined,
        iconColor: AppColors.error,
        title: 'Application not approved',
        message: 'Your last rider application wasn\'t approved. You can review your details and apply again.',
        button: MhuButton(label: 'Apply Again', onPressed: _apply),
      );
    }

    return _StatusCard(
      icon: Icons.verified_rounded,
      iconColor: AppColors.success,
      title: 'You\'re an approved rider',
      message: 'Log in to your rider dashboard to go online and start accepting deliveries.',
      button: MhuButton(label: 'Login as a Rider', onPressed: _loginAsRider),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String message;
  final Widget button;

  const _StatusCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.message,
    required this.button,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(color: iconColor.withOpacity(0.12), shape: BoxShape.circle),
          child: Icon(icon, color: iconColor, size: 44),
        ),
        const SizedBox(height: AppSizes.lg),
        Text(title, style: AppTextStyles.h2, textAlign: TextAlign.center),
        const SizedBox(height: AppSizes.sm),
        Text(
          message,
          style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSizes.xl),
        button,
      ],
    );
  }
}
