import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/services/balance_visibility_service.dart';

class BalanceCard extends StatefulWidget {
  final String balance;
  final VoidCallback onFundWallet;

  const BalanceCard({
    super.key,
    required this.balance,
    required this.onFundWallet,
  });

  @override
  State<BalanceCard> createState() => _BalanceCardState();
}

class _BalanceCardState extends State<BalanceCard> {
  bool _isBalanceHidden = false;
  final _balanceVisibility = BalanceVisibilityService();

  @override
  void initState() {
    super.initState();
    _balanceVisibility.isHidden().then((hidden) {
      if (mounted) setState(() => _isBalanceHidden = hidden);
    });
  }

  void _toggleHidden() {
    final next = !_isBalanceHidden;
    setState(() => _isBalanceHidden = next);
    _balanceVisibility.setHidden(next);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: AppColors.walletCardGradient,
        borderRadius: BorderRadius.circular(AppSizes.radiusXl),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withOpacity(0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          // MHU logo watermark in the empty right side of the card.
          Positioned(
            right: -28,
            bottom: -28,
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.16,
                child: Image.asset('assets/images/logo.png', width: 190, height: 190),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSizes.lg),
            child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row — label + hide toggle
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Wallet Balance',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.white.withOpacity(0.8),
                ),
              ),
              GestureDetector(
                onTap: _toggleHidden,
                child: Icon(
                  _isBalanceHidden
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppColors.white.withOpacity(0.8),
                  size: 20,
                ),
              ),
            ],
          ),

          const SizedBox(height: AppSizes.sm),

          // Balance amount
          Text(
            _isBalanceHidden ? '₦ ••••••' : widget.balance,
            style: AppTextStyles.walletBalance,
          ),

          const SizedBox(height: AppSizes.lg),

          // Fund wallet button
          GestureDetector(
            onTap: widget.onFundWallet,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.md,
                vertical: AppSizes.sm,
              ),
              decoration: BoxDecoration(
                color: AppColors.white.withOpacity(0.20),
                borderRadius: BorderRadius.circular(AppSizes.radiusRound),
                border: Border.all(
                  color: AppColors.white.withOpacity(0.40),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.add_circle_outline_rounded,
                    color: AppColors.white,
                    size: AppSizes.iconSm,
                  ),
                  const SizedBox(width: AppSizes.xs),
                  Text(
                    'Fund Wallet',
                    style: AppTextStyles.labelMedium.copyWith(
                      color: AppColors.white,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
          ),
        ],
      ),
    );
  }
}