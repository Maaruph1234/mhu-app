import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';

class ServicesScreen extends StatelessWidget {
  const ServicesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final services = [
      _ServiceItem(
        icon: Icons.phone_android_rounded,
        label: 'Airtime Top Up',
        color: const Color(0xFF8B5CF6),
        onTap: () => context.push(AppRoutes.buyAirtime),
      ),
      _ServiceItem(
        icon: Icons.wifi_rounded,
        label: 'Data Bundles',
        color: const Color(0xFF06B6D4),
        onTap: () => context.push(AppRoutes.buyData),
      ),
      _ServiceItem(
        icon: Icons.phone_in_talk_rounded,
        label: 'Voice Minutes',
        color: const Color(0xFF10B981),
        onTap: () => context.push(AppRoutes.buyVoice),
      ),
      _ServiceItem(
        icon: Icons.flash_on_rounded,
        label: 'Electricity Bills',
        color: const Color(0xFFF59E0B),
        onTap: () => context.push(AppRoutes.buyElectricity),
      ),
      _ServiceItem(
        icon: Icons.tv_rounded,
        label: 'Cable TV',
        color: const Color(0xFFEF4444),
        onTap: () => context.push(AppRoutes.buyCableTv),
      ),
      _ServiceItem(
        icon: Icons.account_balance_wallet_rounded,
        label: 'Wallet to Wallet',
        color: const Color(0xFF10B981),
        onTap: () => context.push(AppRoutes.sendMoney),
      ),
      _ServiceItem(
        icon: Icons.account_balance_rounded,
        label: 'Wallet to Bank',
        color: const Color(0xFF3B82F6),
        onTap: () => context.push(AppRoutes.sendMoney),
      ),
      _ServiceItem(
        icon: Icons.school_rounded,
        label: 'Exam Pins',
        color: const Color(0xFF8B5CF6),
        onTap: () => context.push(AppRoutes.examPins),
      ),
      _ServiceItem(
        icon: Icons.card_giftcard_rounded,
        label: 'Referral & Rewards',
        color: const Color(0xFFEC4899),
        onTap: () => context.push(AppRoutes.referrals),
      ),
      _ServiceItem(
        icon: Icons.security_rounded,
        label: 'Delivery Insurance',
        color: const Color(0xFF6366F1),
        onTap: () {},
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
        title: Text('Services', style: AppTextStyles.h3),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppColors.border, height: 1),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSizes.pagePadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: AppSizes.md),

            // ── Featured banner ──────────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSizes.lg),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(AppSizes.radiusXl),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pay Bills & Save',
                          style: AppTextStyles.h2.copyWith(
                            color: AppColors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Get cashback on every bill payment',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.white.withOpacity(0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.local_offer_rounded,
                    color: AppColors.white,
                    size: 48,
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSizes.lg),

            Text('All Services', style: AppTextStyles.h3),
            const SizedBox(height: AppSizes.md),

            // ── Services list ────────────────────────────────────
            ...services.map((service) {
              return GestureDetector(
                onTap: service.onTap,
                child: Container(
                  margin: const EdgeInsets.only(bottom: AppSizes.sm),
                  padding: const EdgeInsets.all(AppSizes.md),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    border: Border.all(color: AppColors.border, width: 0.5),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: service.color.withOpacity(0.12),
                          borderRadius:
                              BorderRadius.circular(AppSizes.radiusMd),
                        ),
                        child: Icon(
                          service.icon,
                          color: service.color,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: AppSizes.md),
                      Expanded(
                        child: Text(
                          service.label,
                          style: AppTextStyles.labelMedium,
                        ),
                      ),
                      const Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 14,
                        color: AppColors.greyText,
                      ),
                    ],
                  ),
                ),
              );
            }),

            const SizedBox(height: AppSizes.xxl),
          ],
        ),
      ),
    );
  }
}

class _ServiceItem {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  _ServiceItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
}
