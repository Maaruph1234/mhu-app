import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/services/dispatch_service.dart';
import '../../../../shared/services/supabase_service.dart';
import '../../../../shared/utils/error_display.dart';

class RiderDashboardScreen extends StatefulWidget {
  const RiderDashboardScreen({super.key});

  @override
  State<RiderDashboardScreen> createState() => _RiderDashboardScreenState();
}

class _RiderDashboardScreenState extends State<RiderDashboardScreen> {
  bool _isOnline = false;
  bool _togglingOnline = false;
  int _currentIndex = 0;
  String _riderName = '';

  @override
  void initState() {
    super.initState();
    // Load the rider's persisted online/offline status (if they've toggled
    // it before -- getMyRiderRow() returns null on a brand new rider).
    DispatchService.getMyRiderRow().then((rider) {
      if (mounted && rider != null) setState(() => _isOnline = rider.isOnline);
    });
    // Was a hardcoded "Aminu S." -- now the rider's own registered name,
    // same pattern used for the customer home screen's greeting.
    SupabaseService().getUser().then((user) {
      final name = (user?['display_name'] as String? ?? '').trim();
      if (mounted && name.isNotEmpty) {
        setState(() => _riderName = name.split(RegExp(r'\s+')).first);
      }
    });
  }

  Future<void> _toggleOnline() async {
    final next = !_isOnline;
    setState(() {
      _isOnline = next;
      _togglingOnline = true;
    });
    try {
      await DispatchService.setOnline(next);
    } catch (e) {
      if (!mounted) return;
      // Revert on failure so the UI never claims a status that didn't save.
      setState(() => _isOnline = !next);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(describeError(e))),
      );
    } finally {
      if (mounted) setState(() => _togglingOnline = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSizes.pagePadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ─────────────────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: AppColors.primaryGradient,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.person_rounded,
                          color: AppColors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: AppSizes.sm),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Welcome back,',
                            style: AppTextStyles.bodySmall,
                          ),
                          Text(
                            _riderName.isEmpty ? 'Rider 👋' : '$_riderName 👋',
                            style: AppTextStyles.h3,
                          ),
                        ],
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

              // ── Online/Offline Toggle ──────────────────────────
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSizes.lg),
                decoration: BoxDecoration(
                  gradient: _isOnline
                      ? AppColors.primaryGradient
                      : const LinearGradient(
                          colors: [Color(0xFF6B7280), Color(0xFF4B5563)],
                        ),
                  borderRadius: BorderRadius.circular(AppSizes.radiusXl),
                  boxShadow: [
                    BoxShadow(
                      color: (_isOnline
                              ? AppColors.primaryBlue
                              : AppColors.greyText)
                          .withOpacity(0.30),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isOnline ? 'You are Online' : 'You are Offline',
                              style: AppTextStyles.h2.copyWith(
                                color: AppColors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _isOnline
                                  ? 'Check the Orders tab for pending deliveries'
                                  : 'Go online to see delivery requests',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.white.withOpacity(0.8),
                              ),
                            ),
                          ],
                        ),
                        // Toggle switch
                        GestureDetector(
                          onTap: _togglingOnline ? null : _toggleOnline,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            width: 56,
                            height: 30,
                            decoration: BoxDecoration(
                              color: _isOnline
                                  ? AppColors.white.withOpacity(0.3)
                                  : AppColors.white.withOpacity(0.2),
                              borderRadius:
                                  BorderRadius.circular(AppSizes.radiusRound),
                              border: Border.all(
                                color: AppColors.white.withOpacity(0.5),
                              ),
                            ),
                            child: AnimatedAlign(
                              duration: const Duration(milliseconds: 300),
                              alignment: _isOnline
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                width: 24,
                                height: 24,
                                margin: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(
                                  color: AppColors.white,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSizes.lg),

              // ── Today's Stats ──────────────────────────────────
              Text("Today's Earnings", style: AppTextStyles.h3),
              const SizedBox(height: AppSizes.md),
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      label: 'Earnings',
                      value: '₦8,450',
                      icon: Icons.payments_rounded,
                      color: AppColors.success,
                    ),
                  ),
                  const SizedBox(width: AppSizes.md),
                  Expanded(
                    child: _StatCard(
                      label: 'Trips',
                      value: '12',
                      icon: Icons.delivery_dining_rounded,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                  const SizedBox(width: AppSizes.md),
                  Expanded(
                    child: _StatCard(
                      label: 'Rating',
                      value: '4.8',
                      icon: Icons.star_rounded,
                      color: const Color(0xFFF59E0B),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: AppSizes.lg),

              // ── Wallet Balance ─────────────────────────────────
              Container(
                padding: const EdgeInsets.all(AppSizes.md),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(AppSizes.radiusLg),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Wallet Balance',
                          style: AppTextStyles.bodySmall,
                        ),
                        const SizedBox(height: 4),
                        Text('₦3,200.00', style: AppTextStyles.h2),
                      ],
                    ),
                    ElevatedButton(
                      onPressed: () =>
                          context.push(AppRoutes.earnings),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppSizes.radiusMd),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSizes.md,
                          vertical: AppSizes.sm,
                        ),
                        minimumSize: Size.zero,
                        elevation: 0,
                      ),
                      child: Text(
                        'View Earnings',
                        style: AppTextStyles.labelMedium.copyWith(
                          color: AppColors.white,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSizes.lg),

              // ── Performance ────────────────────────────────────
              Text('Performance', style: AppTextStyles.h3),
              const SizedBox(height: AppSizes.md),
              _PerformanceCard(),

              const SizedBox(height: AppSizes.xxl),
            ],
          ),
        ),
      ),

      // ── Bottom Nav ─────────────────────────────────────────────
      bottomNavigationBar: _RiderBottomNav(
        currentIndex: _currentIndex,
        onTap: (i) {
          setState(() => _currentIndex = i);
          if (i == 1) context.push(AppRoutes.earnings);
          if (i == 2) context.push(AppRoutes.deliveryRequest);
        },
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: AppSizes.sm),
          Text(value, style: AppTextStyles.h2),
          Text(label, style: AppTextStyles.caption),
        ],
      ),
    );
  }
}

class _PerformanceCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          _PerformanceRow(label: 'Acceptance Rate', value: '94%', progress: 0.94),
          const SizedBox(height: AppSizes.md),
          _PerformanceRow(label: 'Completion Rate', value: '98%', progress: 0.98),
          const SizedBox(height: AppSizes.md),
          _PerformanceRow(label: 'On-time Rate', value: '89%', progress: 0.89),
        ],
      ),
    );
  }
}

class _PerformanceRow extends StatelessWidget {
  final String label;
  final String value;
  final double progress;

  const _PerformanceRow({
    required this.label,
    required this.value,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppTextStyles.bodySmall),
            Text(
              value,
              style: AppTextStyles.labelMedium.copyWith(
                color: AppColors.primaryBlue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppSizes.radiusRound),
          child: LinearProgressIndicator(
            value: progress,
            backgroundColor: AppColors.lightBlue,
            valueColor: const AlwaysStoppedAnimation(AppColors.primaryBlue),
            minHeight: 6,
          ),
        ),
      ],
    );
  }
}

class _RiderBottomNav extends StatelessWidget {
  final int currentIndex;
  final Function(int) onTap;

  const _RiderBottomNav({
    required this.currentIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      {'icon': Icons.home_outlined, 'active': Icons.home_rounded, 'label': 'Home'},
      {'icon': Icons.payments_outlined, 'active': Icons.payments_rounded, 'label': 'Earnings'},
      {'icon': Icons.delivery_dining_outlined, 'active': Icons.delivery_dining_rounded, 'label': 'Orders'},
      {'icon': Icons.person_outline_rounded, 'active': Icons.person_rounded, 'label': 'Account'},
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
                        fontWeight: isActive
                            ? FontWeight.w600
                            : FontWeight.w400,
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
