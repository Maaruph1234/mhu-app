import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/services/firestore_providers.dart';
import '../../../../shared/services/xpress_wallet_service.dart';
import '../../../../shared/widgets/mhu_bottom_nav.dart';
import '../../../../shared/widgets/mhu_top_glow.dart';
import '../../../../shared/widgets/security_setup_prompt.dart';
import '../widgets/balance_card.dart';
import '../widgets/daily_limit_bar.dart';
import '../widgets/promo_carousel.dart';
import '../widgets/quick_actions.dart';
import '../widgets/recent_transactions.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _currentNavIndex = 0;
  // Tiered onboarding (matches the website): signup stays light, so most
  // users land here without a real Providus Bank account yet. `null` =
  // "still checking" so the banner doesn't flash in then out once the
  // lookup resolves.
  bool? _needsVerification;

  @override
  void initState() {
    super.initState();
    _checkVerification();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) maybePromptSecuritySetup(context);
    });
  }

  Future<void> _checkVerification() async {
    try {
      final account = await XpressWalletService.getMyAccount();
      if (mounted) setState(() => _needsVerification = account == null);
    } catch (_) {
      if (mounted) setState(() => _needsVerification = false);
    }
  }

  void _onNavTap(int index) {
    setState(() => _currentNavIndex = index);
    switch (index) {
      case 1:
        context.push(AppRoutes.wallet);
        break;
      case 2:
        context.push(AppRoutes.transactionHistory);
        break;
      case 3:
        context.push(AppRoutes.profile);
        break;
    }
  }

  // Pull-to-refresh: these are realtime StreamProviders so they normally
  // update on their own, but a manual pull still gives people a way to force
  // a fresh reconnect/refetch (and the reassurance that something happened)
  // instead of just wondering whether the screen is stuck. `.future` on a
  // StreamProvider both restarts it and resolves once its next value
  // arrives, which is exactly what RefreshIndicator needs to await.
  Future<void> _onRefresh() async {
    await Future.wait([
      ref.refresh(walletBalanceProvider.future),
      ref.refresh(userDataProvider.future),
      ref.refresh(transactionsProvider.future),
      _checkVerification(),
    ]);
  }

  void _onQuickAction(String action) {
    switch (action) {
      case 'Transfer':
        context.push(AppRoutes.sendMoney);
        break;
      case 'Airtime':
        context.push(AppRoutes.buyAirtime);
        break;
      case 'Data':
        context.push(AppRoutes.buyData);
        break;
      case 'Electricity':
        context.push(AppRoutes.buyElectricity);
        break;
      case 'Cable TV':
        context.push(AppRoutes.buyCableTv);
        break;
      case 'More':
        context.push(AppRoutes.services);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final walletBalance = ref.watch(walletBalanceProvider);
    final userData = ref.watch(userDataProvider);
    final transactions = ref.watch(transactionsProvider);

    // Bug fix: this read 'displayName' (camelCase), but the real `users`
    // table column (and every other screen that reads it) is 'display_name'
    // -- so the key never matched and the greeting always fell back to the
    // generic 'User' placeholder regardless of who was signed in. Also now
    // shows just the first name (display_name is stored as "First Last"),
    // per the requested "Hi, <first name>" greeting.
    final displayName = userData.maybeWhen(
      data: (data) {
        final fullName = (data?['display_name'] as String?)?.trim();
        if (fullName == null || fullName.isEmpty) return 'User';
        return fullName.split(RegExp(r'\s+')).first;
      },
      orElse: () => 'User',
    );

    // Was .maybeWhen(data: ..., orElse: () => '₦0.00') -- fell back to a
    // hardcoded zero on EVERY non-data AsyncValue state, including the
    // brief "loading" blip every time this StreamProvider's realtime
    // channel resubscribes (on ref.refresh() elsewhere, or reconnecting
    // after the app was backgrounded) -- causing the balance to visibly
    // flash to ₦0.00 and back. `.value` keeps showing the last known
    // balance through those transitions instead; ₦0.00 now only shows
    // before the very first real value has ever arrived.
    final balanceText = walletBalance.value != null
        ? formatCurrency(walletBalance.value!)
        : '₦0.00';

    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning,'
        : hour < 17
            ? 'Good afternoon,'
            : 'Good evening,';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          const Positioned(top: 0, left: 0, right: 0, child: MhuTopGlow()),
          SafeArea(
        child: RefreshIndicator(
          color: AppColors.primaryBlue,
          onRefresh: _onRefresh,
          child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: _buildHeader(greeting, displayName),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSizes.pagePadding,
                ),
                child: BalanceCard(
                  balance: balanceText,
                  onFundWallet: () => context.push(AppRoutes.fundWallet),
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: AppSizes.md),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSizes.pagePadding,
                ),
                child: PromoCarousel(
                  onTap: (_) => context.push(AppRoutes.sendMoney),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: AppSizes.sm)),
            const SliverToBoxAdapter(child: SizedBox(height: AppSizes.md)),
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSizes.pagePadding),
                child: DailyLimitBar(),
              ),
            ),
            if (_needsVerification == true) ...[
              const SliverToBoxAdapter(
                child: SizedBox(height: AppSizes.md),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSizes.pagePadding,
                  ),
                  child: _buildVerifyBanner(),
                ),
              ),
            ],
            const SliverToBoxAdapter(
              child: SizedBox(height: AppSizes.lg),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSizes.pagePadding,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Quick Actions', style: AppTextStyles.h3),
                    const SizedBox(height: AppSizes.md),
                    QuickActions(onActionTap: _onQuickAction),
                  ],
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: AppSizes.lg),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSizes.pagePadding,
                ),
                child: transactions.when(
                  data: (txList) => txList.isEmpty
                      ? _buildEmptyTransactions()
                      : RecentTransactions(
                          onViewAll: () => context.push(
                            AppRoutes.transactionHistory,
                          ),
                        ),
                  loading: () => const Center(
                    child: CircularProgressIndicator(
                      color: AppColors.primaryBlue,
                    ),
                  ),
                  error: (_, __) => RecentTransactions(
                    onViewAll: () =>
                        context.push(AppRoutes.transactionHistory),
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: AppSizes.xxl),
            ),
          ],
          ),
        ),
      ),
        ],
      ),
      bottomNavigationBar: MhuBottomNav(
        currentIndex: _currentNavIndex,
        onTap: _onNavTap,
      ),
    );
  }

  Widget _buildHeader(String greeting, String displayName) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSizes.pagePadding,
        AppSizes.md,
        AppSizes.pagePadding,
        AppSizes.md,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius:
                      BorderRadius.circular(AppSizes.radiusRound),
                ),
                child: const Icon(
                  Icons.person_rounded,
                  color: AppColors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: AppSizes.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(greeting, style: AppTextStyles.bodySmall),
                  Text(
                    'Hi, $displayName 👋',
                    style: AppTextStyles.h3,
                  ),
                ],
              ),
            ],
          ),
          GestureDetector(
            onTap: () => context.push(AppRoutes.notifications),
            child: Stack(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius:
                        BorderRadius.circular(AppSizes.radiusMd),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Icon(
                    Icons.notifications_outlined,
                    color: AppColors.darkText,
                    size: 22,
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.error,
                      shape: BoxShape.circle,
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

  Widget _buildVerifyBanner() {
    return GestureDetector(
      onTap: () => context.push(AppRoutes.fundWallet),
      child: Container(
        padding: const EdgeInsets.all(AppSizes.md),
        decoration: BoxDecoration(
          color: AppColors.lightBlue,
          borderRadius: BorderRadius.circular(AppSizes.radiusLg),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.shield_outlined, color: AppColors.primaryBlue, size: 20),
            const SizedBox(width: AppSizes.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Verify your account', style: AppTextStyles.labelLarge),
                  const SizedBox(height: 2),
                  Text(
                    'Takes a minute — get a dedicated bank account number for deposits and bank transfers.',
                    style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSizes.sm),
            const Icon(Icons.chevron_right_rounded, color: AppColors.primaryBlue, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyTransactions() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Recent Transactions', style: AppTextStyles.h3),
            TextButton(
              onPressed: () =>
                  context.push(AppRoutes.transactionHistory),
              child: Text(
                'View all',
                style: AppTextStyles.labelMedium.copyWith(
                  color: AppColors.primaryBlue,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSizes.xl),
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
    );
  }
}
