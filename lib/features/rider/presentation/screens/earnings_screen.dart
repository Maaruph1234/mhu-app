import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/services/dispatch_service.dart';
import '../../../../shared/services/supabase_providers.dart';
import '../../../../shared/widgets/mhu_button.dart';

/// Real earnings, computed from the rider's own delivered dispatches --
/// replaces a screen that was entirely hardcoded (fixed ₦8,450/₦45,600/
/// ₦120,000 totals and five fake "Delivery #100x" rows generated with
/// List.generate regardless of whether the rider had done any deliveries
/// at all).
class EarningsScreen extends StatefulWidget {
  const EarningsScreen({super.key});

  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen> {
  String? _riderId;
  bool _loadingRider = true;

  @override
  void initState() {
    super.initState();
    DispatchService.getMyRiderRow().then((rider) {
      if (mounted) {
        setState(() {
          _riderId = rider?.id;
          _loadingRider = false;
        });
      }
    });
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
          onPressed: () => context.pop(),
        ),
        title: Text('Earnings', style: AppTextStyles.h3),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppColors.border, height: 1),
        ),
      ),
      body: _loadingRider
          ? const Center(child: CircularProgressIndicator(color: AppColors.primaryBlue))
          : _riderId == null
              ? _buildNoRider()
              : StreamBuilder<List<Dispatch>>(
                  stream: DispatchService.myDeliveredDispatchesStream(_riderId!),
                  builder: (context, snapshot) {
                    final deliveries = snapshot.data ?? [];
                    return _buildBody(deliveries);
                  },
                ),
    );
  }

  Widget _buildNoRider() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.pagePadding),
        child: Text(
          "You're not registered as a rider yet.",
          style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _buildBody(List<Dispatch> deliveries) {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final startOfWeek = startOfToday.subtract(Duration(days: now.weekday - 1));
    final startOfMonth = DateTime(now.year, now.month, 1);

    double sumSince(DateTime since) => deliveries
        .where((d) => d.createdAt != null && d.createdAt!.isAfter(since))
        .fold<double>(0, (sum, d) => sum + d.amount);

    final todayTotal = sumSince(startOfToday);
    final weekTotal = sumSince(startOfWeek);
    final monthTotal = sumSince(startOfMonth);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSizes.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _EarningsCard(
                  period: 'Today',
                  amount: formatCurrency(todayTotal),
                  color: AppColors.primaryBlue,
                ),
              ),
              const SizedBox(width: AppSizes.md),
              Expanded(
                child: _EarningsCard(
                  period: 'This Week',
                  amount: formatCurrency(weekTotal),
                  color: AppColors.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.md),
          _EarningsCard(
            period: 'This Month',
            amount: formatCurrency(monthTotal),
            color: AppColors.darkBlue,
            isWide: true,
          ),
          const SizedBox(height: AppSizes.lg),
          MhuButton(
            label: 'Withdraw Earnings',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("Withdrawals aren't available yet — contact support to cash out."),
                ),
              );
            },
          ),
          const SizedBox(height: AppSizes.lg),
          Text('Recent Deliveries', style: AppTextStyles.h3),
          const SizedBox(height: AppSizes.md),
          if (deliveries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSizes.xl),
              child: Center(
                child: Text(
                  'No completed deliveries yet',
                  style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
                ),
              ),
            )
          else
            ...deliveries.take(20).map((d) => _DeliveryTile(dispatch: d)),
        ],
      ),
    );
  }
}

class _DeliveryTile extends StatelessWidget {
  final Dispatch dispatch;
  const _DeliveryTile({required this.dispatch});

  String _formatDate(DateTime? date) {
    if (date == null) return '';
    final now = DateTime.now();
    final isToday = date.year == now.year && date.month == now.month && date.day == now.day;
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final ampm = date.hour >= 12 ? 'PM' : 'AM';
    final time = '$hour:$minute $ampm';
    return isToday ? 'Today, $time' : '${date.day}/${date.month}/${date.year}, $time';
  }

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
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.lightBlue,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: const Icon(
              Icons.delivery_dining_rounded,
              color: AppColors.primaryBlue,
              size: 22,
            ),
          ),
          const SizedBox(width: AppSizes.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dispatch.dropoff,
                  style: AppTextStyles.labelMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(_formatDate(dispatch.createdAt), style: AppTextStyles.caption),
              ],
            ),
          ),
          Text(
            '+ ${formatCurrency(dispatch.amount)}',
            style: AppTextStyles.labelMedium.copyWith(color: AppColors.success),
          ),
        ],
      ),
    );
  }
}

class _EarningsCard extends StatelessWidget {
  final String period;
  final String amount;
  final Color color;
  final bool isWide;

  const _EarningsCard({
    required this.period,
    required this.amount,
    required this.color,
    this.isWide = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: isWide ? double.infinity : null,
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(period, style: AppTextStyles.bodySmall),
          const SizedBox(height: AppSizes.xs),
          Text(
            amount,
            style: AppTextStyles.h2.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
