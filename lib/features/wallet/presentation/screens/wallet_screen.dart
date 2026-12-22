import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/services/balance_visibility_service.dart';
import '../../../../shared/services/firestore_providers.dart';
import '../../../../shared/widgets/mhu_top_glow.dart';

class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
  bool _isHidden = false;
  final _balanceVisibility = BalanceVisibilityService();

  @override
  void initState() {
    super.initState();
    // Shares the same persisted flag as home_screen.dart's BalanceCard --
    // see balance_visibility_service.dart -- so this no longer resets to
    // visible every time the app is closed and reopened.
    _balanceVisibility.isHidden().then((hidden) {
      if (mounted) setState(() => _isHidden = hidden);
    });
  }

  void _toggleHidden() {
    final next = !_isHidden;
    setState(() => _isHidden = next);
    _balanceVisibility.setHidden(next);
  }

  // See home_screen.dart's _onRefresh comment -- same pull-to-refresh
  // pattern, restarting the realtime streams this screen watches.
  Future<void> _onRefresh() async {
    await Future.wait([
      ref.refresh(walletBalanceProvider.future),
      ref.refresh(transactionsProvider.future),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final walletBalance = ref.watch(walletBalanceProvider);
    final transactions = ref.watch(transactionsProvider);

    // See home_screen.dart's balanceText comment -- .value keeps the last
    // known balance visible through loading/reconnect blips instead of
    // flashing to ₦0.00.
    final balanceText = walletBalance.value != null
        ? formatCurrency(walletBalance.value!)
        : '₦0.00';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        // Soft MHU-brand (blue/green/red) glow behind the status bar/app
        // bar, matching the same treatment used on the home tab -- an
        // AppBar always paints under the status bar, so this is where it
        // reads best for screens that have their own AppBar chrome.
        flexibleSpace: const ClipRect(child: MhuTopGlow(height: 140)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
        title: Text('My Wallet', style: AppTextStyles.h3),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppColors.border, height: 1),
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.primaryBlue,
        onRefresh: _onRefresh,
        child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSizes.pagePadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Balance card ─────────────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSizes.lg),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                          _isHidden
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: AppColors.white.withOpacity(0.8),
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSizes.sm),
                  // hasValue (not .when's data/loading/error) so the last
                  // known balance keeps showing through a stream
                  // resubscribe/reconnect instead of replacing it with a
                  // spinner -- the spinner now only ever appears on the
                  // very first load, before any value has arrived at all.
                  walletBalance.hasValue
                      ? Text(
                          _isHidden ? '₦ ••••••' : balanceText,
                          style: AppTextStyles.walletBalance,
                        )
                      : walletBalance.hasError
                          ? Text('₦0.00', style: AppTextStyles.walletBalance)
                          : const CircularProgressIndicator(
                              color: AppColors.white,
                              strokeWidth: 2,
                            ),
                  const SizedBox(height: AppSizes.lg),
                  GestureDetector(
                    onTap: () {},
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSizes.md,
                        vertical: AppSizes.sm,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.white.withOpacity(0.20),
                        borderRadius:
                            BorderRadius.circular(AppSizes.radiusRound),
                        border: Border.all(
                          color: AppColors.white.withOpacity(0.40),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.add_circle_outline_rounded,
                            color: AppColors.white,
                            size: 16,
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

            const SizedBox(height: AppSizes.lg),
            Text('Quick Actions', style: AppTextStyles.h3),
            const SizedBox(height: AppSizes.md),

            // ── Quick actions ────────────────────────────────────
            ...[
              {
                'icon': Icons.send_rounded,
                'label': 'Send Money',
                'color': const Color(0xFF3B82F6),
                'route': AppRoutes.sendMoney,
              },
              {
                'icon': Icons.download_rounded,
                'label': 'Receive Money',
                'color': const Color(0xFF10B981),
                'route': AppRoutes.receiveMoney,
              },
              {
                'icon': Icons.account_balance_rounded,
                'label': 'Transfer to Bank',
                'color': const Color(0xFF8B5CF6),
                'route': AppRoutes.sendMoney,
              },
              {
                'icon': Icons.receipt_long_rounded,
                'label': 'Transaction History',
                'color': const Color(0xFFF59E0B),
                'route': AppRoutes.transactionHistory,
              },
            ].map((action) {
              return GestureDetector(
                onTap: () => context.push(action['route'] as String),
                child: Container(
                  margin: const EdgeInsets.only(bottom: AppSizes.sm),
                  padding: const EdgeInsets.all(AppSizes.md),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius:
                        BorderRadius.circular(AppSizes.radiusMd),
                    border:
                        Border.all(color: AppColors.border, width: 0.5),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: (action['color'] as Color)
                              .withOpacity(0.12),
                          borderRadius:
                              BorderRadius.circular(AppSizes.radiusMd),
                        ),
                        child: Icon(
                          action['icon'] as IconData,
                          color: action['color'] as Color,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: AppSizes.md),
                      Expanded(
                        child: Text(
                          action['label'] as String,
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

            const SizedBox(height: AppSizes.lg),
            Text('Transaction History', style: AppTextStyles.h3),
            const SizedBox(height: AppSizes.md),

            // ── Real transactions from Firestore ─────────────────
            transactions.when(
              data: (txList) => txList.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSizes.xl),
                        child: Column(
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 48,
                              color: AppColors.greyText.withOpacity(0.4),
                            ),
                            const SizedBox(height: AppSizes.md),
                            Text(
                              'No transactions yet',
                              style: AppTextStyles.bodyMedium.copyWith(
                                color: AppColors.greyText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Column(
                      children: txList.take(10).map((tx) {
                        final isCredit = (tx['amount'] as num) > 0;
                        return Container(
                          margin:
                              const EdgeInsets.only(bottom: AppSizes.sm),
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
                                  color: isCredit
                                      ? AppColors.successLight
                                      : AppColors.lightBlue,
                                  borderRadius: BorderRadius.circular(
                                    AppSizes.radiusMd,
                                  ),
                                ),
                                child: Icon(
                                  isCredit
                                      ? Icons.download_rounded
                                      : Icons.send_rounded,
                                  color: isCredit
                                      ? AppColors.success
                                      : AppColors.primaryBlue,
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
                                      tx['title'] as String? ?? 'Transaction',
                                      style: AppTextStyles.labelMedium,
                                    ),
                                    Text(
                                      tx['subtitle'] as String? ?? '',
                                      style: AppTextStyles.caption,
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                isCredit
                                    ? '+${formatCurrency((tx['amount'] as num).toDouble())}'
                                    : formatCurrency(
                                        (tx['amount'] as num)
                                            .toDouble()
                                            .abs(),
                                      ),
                                style: AppTextStyles.labelMedium.copyWith(
                                  color: isCredit
                                      ? AppColors.success
                                      : AppColors.darkText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(AppSizes.xl),
                  child: CircularProgressIndicator(
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
              error: (_, __) => const SizedBox.shrink(),
            ),

            const SizedBox(height: AppSizes.xxl),
          ],
        ),
        ),
      ),
    );
  }
}
