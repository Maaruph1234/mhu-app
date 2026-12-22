import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/services/supabase_providers.dart';

final businessOrdersProvider =
    StreamProvider<List<Map<String, dynamic>>>((ref) {
  final user = Supabase.instance.client.auth.currentUser;
  if (user == null) return Stream.value([]);

  return Supabase.instance.client
      .from('dispatches')
      .stream(primaryKey: ['id'])
      .eq('user_id', user.id)
      .order('created_at', ascending: false)
      .limit(10)
      .map((rows) => rows.cast<Map<String, dynamic>>());
});

class BusinessDashboardScreen extends ConsumerStatefulWidget {
  const BusinessDashboardScreen({super.key});

  @override
  ConsumerState<BusinessDashboardScreen> createState() =>
      _BusinessDashboardScreenState();
}

class _BusinessDashboardScreenState
    extends ConsumerState<BusinessDashboardScreen> {
  int _currentIndex = 0;

  Color _statusColor(String status) {
    switch (status) {
      case 'delivered':
        return AppColors.success;
      case 'assigned':
      case 'in_transit':
        return AppColors.primaryBlue;
      case 'pending':
        return const Color(0xFFF59E0B);
      default:
        return AppColors.greyText;
    }
  }

  // See home_screen.dart's _onRefresh comment -- same pull-to-refresh
  // pattern, restarting the realtime streams this screen watches.
  Future<void> _onRefresh() async {
    await Future.wait([
      ref.refresh(walletBalanceProvider.future),
      ref.refresh(userDataProvider.future),
      ref.refresh(businessOrdersProvider.future),
    ]);
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'delivered':
        return 'Delivered';
      case 'assigned':
        return 'Assigned';
      case 'in_transit':
        return 'In Transit';
      case 'pending':
        return 'Pending';
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final userData = ref.watch(userDataProvider);
    final walletBalance = ref.watch(walletBalanceProvider);
    final orders = ref.watch(businessOrdersProvider);

    final businessName = userData.maybeWhen(
      data: (data) => data?['business_name'] as String? ??
          data?['display_name'] as String? ??
          'My Business',
      orElse: () => 'My Business',
    );

    // See home_screen.dart's balanceText comment -- .value keeps the last
    // known balance visible through loading/reconnect blips instead of
    // flashing to ₦0.00.
    final balanceText = walletBalance.value != null
        ? formatCurrency(walletBalance.value!)
        : '₦0.00';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primaryBlue,
          onRefresh: _onRefresh,
          child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSizes.pagePadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(businessName, style: AppTextStyles.h3),
                      Text(
                        'Business Dashboard',
                        style: AppTextStyles.bodySmall,
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () => context.push(AppRoutes.notifications),
                    icon: const Icon(Icons.notifications_outlined),
                  ),
                ],
              ),
              const SizedBox(height: AppSizes.lg),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSizes.lg),
                decoration: BoxDecoration(
                  gradient: AppColors.walletCardGradient,
                  borderRadius: BorderRadius.circular(AppSizes.radiusXl),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryBlue.withOpacity(0.30),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Wallet Balance',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.white.withOpacity(0.8),
                      ),
                    ),
                    const SizedBox(height: AppSizes.sm),
                    Text(balanceText, style: AppTextStyles.walletBalance),
                  ],
                ),
              ),
              const SizedBox(height: AppSizes.lg),
              Text('Quick Actions', style: AppTextStyles.h3),
              const SizedBox(height: AppSizes.md),
              Row(
                children: [
                  Expanded(
                    child: _BusinessActionCard(
                      icon: Icons.local_shipping_rounded,
                      label: 'Bulk Delivery',
                      color: AppColors.primaryBlue,
                      onTap: () => context.push(AppRoutes.bulkDelivery),
                    ),
                  ),
                  const SizedBox(width: AppSizes.md),
                  Expanded(
                    child: _BusinessActionCard(
                      icon: Icons.receipt_long_rounded,
                      label: 'Invoices',
                      color: AppColors.success,
                      onTap: () => context.push(AppRoutes.invoices),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSizes.md),
              Row(
                children: [
                  Expanded(
                    child: _BusinessActionCard(
                      icon: Icons.delivery_dining_rounded,
                      label: 'Rider Tracking',
                      color: const Color(0xFFF59E0B),
                      onTap: () => context.push(AppRoutes.liveTracking),
                    ),
                  ),
                  const SizedBox(width: AppSizes.md),
                  Expanded(
                    child: _BusinessActionCard(
                      icon: Icons.analytics_rounded,
                      label: 'Analytics',
                      color: const Color(0xFF8B5CF6),
                      onTap: () {},
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSizes.lg),
              Text('Recent Orders', style: AppTextStyles.h3),
              const SizedBox(height: AppSizes.md),
              orders.when(
                data: (orderList) {
                  if (orderList.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(AppSizes.xl),
                      alignment: Alignment.center,
                      child: Column(
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 48,
                            color: AppColors.greyText.withOpacity(0.4),
                          ),
                          const SizedBox(height: AppSizes.md),
                          Text(
                            'No orders yet',
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: AppColors.greyText,
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return Column(
                    children: orderList.map((order) {
                      final status = order['status'] as String? ?? 'pending';
                      return Container(
                        margin: const EdgeInsets.only(bottom: AppSizes.sm),
                        padding: const EdgeInsets.all(AppSizes.md),
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius:
                              BorderRadius.circular(AppSizes.radiusMd),
                          border: Border.all(
                            color: AppColors.border,
                            width: 0.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.lightBlue,
                                borderRadius: BorderRadius.circular(
                                  AppSizes.radiusMd,
                                ),
                              ),
                              child: const Icon(
                                Icons.inventory_2_outlined,
                                color: AppColors.primaryBlue,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: AppSizes.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Order #${(order['id'] as String).substring(0, 8).toUpperCase()}',
                                    style: AppTextStyles.labelMedium,
                                  ),
                                  Text(
                                    order['dropoff'] as String? ?? '',
                                    style: AppTextStyles.caption,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSizes.sm,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _statusColor(status).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(
                                  AppSizes.radiusRound,
                                ),
                              ),
                              child: Text(
                                _statusLabel(status),
                                style: AppTextStyles.caption.copyWith(
                                  color: _statusColor(status),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  );
                },
                loading: () => const Center(
                  child: CircularProgressIndicator(
                    color: AppColors.primaryBlue,
                  ),
                ),
                error: (_, __) => const SizedBox.shrink(),
              ),
              const SizedBox(height: AppSizes.xxl),
            ],
          ),
          ),
        ),
      ),
      bottomNavigationBar: _BusinessBottomNav(
        currentIndex: _currentIndex,
        onTap: (i) => setState(() => _currentIndex = i),
      ),
    );
  }
}

class _BusinessActionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _BusinessActionCard({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSizes.md),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(AppSizes.radiusLg),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: AppSizes.sm),
            Text(label, style: AppTextStyles.labelMedium),
          ],
        ),
      ),
    );
  }
}

class _BusinessBottomNav extends StatelessWidget {
  final int currentIndex;
  final Function(int) onTap;

  const _BusinessBottomNav({
    required this.currentIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      {'icon': Icons.home_outlined, 'active': Icons.home_rounded, 'label': 'Home'},
      {'icon': Icons.store_outlined, 'active': Icons.store_rounded, 'label': 'Business'},
      {'icon': Icons.delivery_dining_outlined, 'active': Icons.delivery_dining_rounded, 'label': 'Dispatch'},
      {'icon': Icons.receipt_outlined, 'active': Icons.receipt_rounded, 'label': 'Invoices'},
      {'icon': Icons.person_outline_rounded, 'active': Icons.person_rounded, 'label': 'More'},
    ];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        boxShadow: [
          BoxShadow(
            color: AppColors.darkText.withOpacity(0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSizes.sm),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(items.length, (index) {
              final item = items[index];
              final isActive = currentIndex == index;
              return GestureDetector(
                onTap: () => onTap(index),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isActive
                          ? item['active'] as IconData
                          : item['icon'] as IconData,
                      color: isActive
                          ? AppColors.primaryBlue
                          : AppColors.greyText,
                      size: 24,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item['label'] as String,
                      style: AppTextStyles.caption.copyWith(
                        color: isActive
                            ? AppColors.primaryBlue
                            : AppColors.greyText,
                        fontWeight:
                            isActive ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
