import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/services/supabase_providers.dart';
import '../../../../shared/utils/transaction_display.dart';

/// Shows the user's 3 most recent REAL transactions (from the live
/// `transactions` table, via transactionsProvider) -- this used to show 3
/// hardcoded sample rows regardless of what actually happened on the
/// account.
class RecentTransactions extends ConsumerWidget {
  final VoidCallback onViewAll;

  const RecentTransactions({super.key, required this.onViewAll});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txAsync = ref.watch(transactionsProvider);

    return Column(
      children: [
        // Header row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Recent Transactions', style: AppTextStyles.h3),
            TextButton(
              onPressed: onViewAll,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
              ),
              child: Text(
                'View all',
                style: AppTextStyles.labelMedium.copyWith(
                  color: AppColors.primaryBlue,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: AppSizes.sm),

        txAsync.when(
          data: (rows) {
            if (rows.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSizes.lg),
                child: Text(
                  'No transactions yet',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.greyText,
                  ),
                ),
              );
            }
            final items = rows.take(3).map(TransactionDisplay.fromRow).toList();
            return Column(
              children: items.map((tx) => _TransactionTile(transaction: tx)).toList(),
            );
          },
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSizes.lg),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, __) => Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSizes.lg),
            child: Text(
              'Could not load transactions',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.greyText,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TransactionTile extends StatelessWidget {
  final TransactionDisplay transaction;

  const _TransactionTile({required this.transaction});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSizes.sm),
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(color: AppColors.border, width: 0.5),
      ),
      child: Row(
        children: [
          // Icon
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: transaction.color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: Icon(
              transaction.icon,
              color: transaction.color,
              size: AppSizes.iconMd,
            ),
          ),

          const SizedBox(width: AppSizes.md),

          // Title + subtitle
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(transaction.title, style: AppTextStyles.labelMedium),
                const SizedBox(height: 2),
                Text(transaction.dateLabel, style: AppTextStyles.caption),
              ],
            ),
          ),

          // Amount
          Text(
            transaction.amountLabel,
            style: AppTextStyles.labelMedium.copyWith(
              color: transaction.isCredit
                  ? AppColors.success
                  : AppColors.darkText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
