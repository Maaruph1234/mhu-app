import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';

/// Referral code + share link -- mirrors src/pages/dashboard/Referrals.tsx
/// in the sibling React web app exactly: same 8-char code derived from the
/// user's own UUID (`id.replace('-', '').slice(0, 8).toUpperCase()`), same
/// `/register?ref=CODE` link shape, so a code generated on one platform is
/// valid and trackable from the other. Previously this was just a
/// "Referral & Rewards" tile on the Services screen with an empty onTap --
/// this screen is what it now opens.
class ReferralsScreen extends StatelessWidget {
  const ReferralsScreen({super.key});

  // Same production domain used elsewhere for links that must work
  // regardless of which environment generated them (see emailRedirectTo in
  // register_screen.dart) -- referral links should never point at a local
  // dev build.
  static const _appUrl = 'https://mhuglobal.com';

  String get _code {
    final id = Supabase.instance.client.auth.currentUser?.id ?? '';
    return id.replaceAll('-', '').substring(0, id.length >= 8 ? 8 : id.length).toUpperCase();
  }

  void _copy(BuildContext context, String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label copied to clipboard'), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final code = _code;
    final link = '$_appUrl/register?ref=$code';

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
        title: Text('Referrals', style: AppTextStyles.h3),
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
            Text(
              'Invite friends and earn a bonus for every signup.',
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
            ),
            const SizedBox(height: AppSizes.lg),
            Container(
              padding: const EdgeInsets.all(AppSizes.md),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                border: Border.all(color: AppColors.border, width: 0.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your referral code', style: AppTextStyles.labelLarge),
                  const SizedBox(height: AppSizes.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: AppSizes.sm),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          code,
                          style: AppTextStyles.h3.copyWith(
                            color: AppColors.primaryBlue,
                            letterSpacing: 1.5,
                          ),
                        ),
                        GestureDetector(
                          onTap: () => _copy(context, code, 'Code'),
                          child: Row(
                            children: [
                              const Icon(Icons.copy_rounded, size: 14, color: AppColors.greyText),
                              const SizedBox(width: 4),
                              Text('Copy', style: AppTextStyles.bodySmall),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSizes.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: AppSizes.sm),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            link,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodySmall,
                          ),
                        ),
                        const SizedBox(width: AppSizes.sm),
                        GestureDetector(
                          onTap: () => _copy(context, link, 'Link'),
                          child: const Icon(Icons.copy_rounded, size: 14, color: AppColors.greyText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSizes.lg),
            Row(
              children: [
                Expanded(
                  child: _InfoCard(
                    icon: Icons.card_giftcard_rounded,
                    title: 'Earn on every signup',
                    body: 'You and your friend both get a wallet bonus once they fund their wallet for the first time.',
                  ),
                ),
                const SizedBox(width: AppSizes.sm),
                Expanded(
                  child: _InfoCard(
                    icon: Icons.groups_rounded,
                    title: 'No limit',
                    body: "Invite as many people as you want — there's no cap on referral bonuses.",
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _InfoCard({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(color: AppColors.border, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.primaryBlue, size: 20),
          const SizedBox(height: AppSizes.sm),
          Text(title, style: AppTextStyles.labelMedium),
          const SizedBox(height: 4),
          Text(body, style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText)),
        ],
      ),
    );
  }
}
