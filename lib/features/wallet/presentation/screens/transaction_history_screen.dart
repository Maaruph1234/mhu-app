import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/services/supabase_providers.dart';
import '../../../../shared/utils/transaction_display.dart';
import '../../../../shared/widgets/receipt_sheet.dart';
import '../../../../shared/widgets/statement_picker_sheet.dart';
import '../../../../shared/widgets/mhu_top_glow.dart';

/// Real transaction history, backed by the live `transactions` table (via
/// transactionsProvider) -- this used to be a fixed list of 8 made-up
/// transactions ("Chidinma Okafor"-style fake data) that never reflected
/// what actually happened in the account. Every row here is something that
/// really happened: wallet-to-wallet transfers, bank payouts, bill
/// payments, wallet funding, etc. (all written server-side already).
class TransactionHistoryScreen extends ConsumerStatefulWidget {
  const TransactionHistoryScreen({super.key});

  @override
  ConsumerState<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState
    extends ConsumerState<TransactionHistoryScreen> {
  String _selectedFilter = 'All';

  final List<String> _filters = ['All', 'Money In', 'Money Out'];

  // Xpress Wallet's bank transfer (xpresswallet-transfer) is synchronous --
  // it debits and records "successful"/"failed" immediately, there's no
  // async webhook confirmation step the way Korapay's payout had. This
  // reconcile pass is mostly a formality now (it just re-reads whatever
  // status was already recorded at initiation time via the "status"
  // action), kept in case a transaction is ever left "pending" from a
  // request that dropped mid-flight. transactionsProvider is a realtime
  // stream, so once the edge function flips a row's status the UI updates
  // on its own -- no manual refresh needed here.
  final Set<String> _checkedReferences = {};

  // The realtime `.stream()` behind transactionsProvider can drop and
  // reconnect (token refresh, brief network blip, app resume) and briefly
  // surface that as a stream error -- which used to blank the whole screen
  // to "Could not load transactions" for a few seconds even though the data
  // hadn't actually gone anywhere. Same root cause/fix shape as the wallet
  // balance flicker: keep the last successfully loaded list around and keep
  // showing it through a transient loading/error blip instead of discarding
  // it. Only a real *first-load* failure (nothing cached yet) shows the
  // error message now.
  List<TransactionDisplay>? _lastGoodRows;

  // See home_screen.dart's _onRefresh comment -- same pull-to-refresh
  // pattern. This is also the fix for the "Pull down to try again" message
  // in the error state below actually meaning something: previously there
  // was no RefreshIndicator on this screen at all, so pulling down did
  // nothing.
  Future<void> _onRefresh() async {
    await ref.refresh(transactionsProvider.future);
  }

  void _reconcilePendingTransfers(List<TransactionDisplay> all) {
    for (final t in all) {
      if (t.status.toLowerCase() != 'pending' || t.reference.isEmpty) continue;
      // TransactionDisplay doesn't carry `type` (only icon/color derived
      // from it), so bank transfers are identified by icon instead --
      // matches transaction_display.dart's `_icons['bank_transfer_out']`.
      if (t.icon != Icons.account_balance_rounded) continue;
      if (!_checkedReferences.add(t.reference)) continue;
      _checkTransferStatus(t.reference);
    }
  }

  Future<void> _checkTransferStatus(String reference) async {
    try {
      await Supabase.instance.client.functions.invoke(
        'xpresswallet-transfer',
        body: {'action': 'status', 'reference': reference},
      );
    } catch (_) {
      // Best-effort -- if this particular check fails (network blip, etc.)
      // just leave it pending; it'll be retried next time this screen
      // loads since the reference stays unresolved server-side.
      _checkedReferences.remove(reference);
    }
  }

  List<TransactionDisplay> _applyFilter(List<TransactionDisplay> items) {
    switch (_selectedFilter) {
      case 'Money In':
        return items.where((t) => t.isCredit).toList();
      case 'Money Out':
        return items.where((t) => !t.isCredit).toList();
      default:
        return items;
    }
  }

  @override
  Widget build(BuildContext context) {
    final txAsync = ref.watch(transactionsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        // See wallet_screen.dart's flexibleSpace comment -- same MHU-brand
        // glow behind the status bar/app bar.
        flexibleSpace: const ClipRect(child: MhuTopGlow(height: 140)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
        title: Text('Transaction History', style: AppTextStyles.h3),
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long_outlined),
            tooltip: 'Statement',
            onPressed: () => showStatementPickerSheet(context),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppColors.border, height: 1),
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.primaryBlue,
        onRefresh: _onRefresh,
        child: txAsync.when(
          loading: () => _lastGoodRows != null
              ? _buildContent(_lastGoodRows!)
              : _scrollableMessage(const Center(child: CircularProgressIndicator())),
          error: (err, _) => _lastGoodRows != null
              ? _buildContent(_lastGoodRows!)
              : _scrollableMessage(
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSizes.pagePadding),
                      child: Text(
                        'Could not load transactions. Pull down to try again.',
                        style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
          data: (rows) {
            final all = rows.map(TransactionDisplay.fromRow).toList();
            _lastGoodRows = all;
            return _buildContent(all);
          },
        ),
      ),
    );
  }

  // RefreshIndicator needs a Scrollable descendant to detect the pull
  // gesture -- a bare Center() (used for the first-load spinner/error, with
  // nothing cached yet to show instead) has none, so the pull would
  // silently do nothing. Wrapping it in a ListView with
  // AlwaysScrollableScrollPhysics gives it something to attach to even
  // though there's nothing to actually scroll.
  Widget _scrollableMessage(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: constraints.maxHeight,
            child: child,
          ),
        ],
      ),
    );
  }

  Widget _buildContent(List<TransactionDisplay> all) {
          _reconcilePendingTransfers(all);
          final filtered = _applyFilter(all);

          final totalIn = all
              .where((t) => t.isCredit)
              .fold<double>(0, (sum, t) => sum + t.amount);
          final totalOut = all
              .where((t) => !t.isCredit)
              .fold<double>(0, (sum, t) => sum + t.amount);

          return Column(
            children: [
              // ── Summary cards ────────────────────────────────────
              Container(
                color: AppColors.white,
                padding: const EdgeInsets.all(AppSizes.pagePadding),
                child: Row(
                  children: [
                    Expanded(
                      child: _SummaryCard(
                        label: 'Total Income',
                        amount: formatCurrency(totalIn),
                        isCredit: true,
                      ),
                    ),
                    const SizedBox(width: AppSizes.md),
                    Expanded(
                      child: _SummaryCard(
                        label: 'Total Spent',
                        amount: formatCurrency(totalOut),
                        isCredit: false,
                      ),
                    ),
                  ],
                ),
              ),

              // ── Filter chips ─────────────────────────────────────
              Container(
                color: AppColors.white,
                padding: const EdgeInsets.fromLTRB(
                  AppSizes.pagePadding,
                  0,
                  AppSizes.pagePadding,
                  AppSizes.md,
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _filters.map((filter) {
                      final isSelected = _selectedFilter == filter;
                      return GestureDetector(
                        onTap: () => setState(() => _selectedFilter = filter),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.only(right: AppSizes.sm),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSizes.md,
                            vertical: AppSizes.xs,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.primaryBlue
                                : AppColors.background,
                            borderRadius:
                                BorderRadius.circular(AppSizes.radiusRound),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.primaryBlue
                                  : AppColors.border,
                            ),
                          ),
                          child: Text(
                            filter,
                            style: AppTextStyles.labelMedium.copyWith(
                              color: isSelected
                                  ? AppColors.white
                                  : AppColors.greyText,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),

              const SizedBox(height: AppSizes.sm),

              // ── Transaction list ─────────────────────────────────
              Expanded(
                child: filtered.isEmpty
                    ? LayoutBuilder(
                        builder: (context, constraints) => ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            SizedBox(
                              height: constraints.maxHeight,
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.receipt_long_outlined,
                                      size: 64,
                                      color: AppColors.greyText.withOpacity(0.5),
                                    ),
                                    const SizedBox(height: AppSizes.md),
                                    Text(
                                      'No transactions found',
                                      style: AppTextStyles.h3.copyWith(
                                        color: AppColors.greyText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSizes.pagePadding,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final tx = filtered[index];
                          return _TransactionCard(
                            transaction: tx,
                            onTap: () => _showTransactionDetail(context, tx),
                          );
                        },
                      ),
              ),
            ],
          );
  }

  // Receipt bottom sheet extracted to shared/widgets/receipt_sheet.dart,
  // styled to match the website's ReceiptModal.tsx (logo, dashed dividers,
  // status circle, rows, footer) -- also reused by
  // TransactionSuccessScreen's "View Receipt" button.
  void _showTransactionDetail(BuildContext context, TransactionDisplay tx) {
    showReceiptSheet(context, tx);
  }
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final String amount;
  final bool isCredit;

  const _SummaryCard({
    required this.label,
    required this.amount,
    required this.isCredit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: isCredit ? AppColors.successLight : AppColors.errorLight,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isCredit ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                color: isCredit ? AppColors.success : AppColors.error,
                size: 16,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: AppTextStyles.caption.copyWith(
                  color: isCredit ? AppColors.success : AppColors.error,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            amount,
            style: AppTextStyles.h3.copyWith(
              color: isCredit ? AppColors.success : AppColors.error,
            ),
          ),
        ],
      ),
    );
  }
}

class _TransactionCard extends StatelessWidget {
  final TransactionDisplay transaction;
  final VoidCallback onTap;

  const _TransactionCard({
    required this.transaction,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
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
                color: transaction.color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              ),
              child: Icon(
                transaction.icon,
                color: transaction.color,
                size: 22,
              ),
            ),
            const SizedBox(width: AppSizes.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transaction.title,
                    style: AppTextStyles.labelMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    transaction.dateLabel,
                    style: AppTextStyles.caption,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  transaction.amountLabel,
                  style: AppTextStyles.labelMedium.copyWith(
                    color: transaction.isCredit
                        ? AppColors.success
                        : AppColors.darkText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: transaction.status.toLowerCase() == 'successful'
                        ? AppColors.successLight
                        : transaction.status.toLowerCase() == 'failed'
                            ? AppColors.errorLight
                            : AppColors.background,
                    borderRadius: BorderRadius.circular(AppSizes.radiusRound),
                  ),
                  child: Text(
                    transaction.status.isEmpty
                        ? 'Success'
                        : '${transaction.status[0].toUpperCase()}${transaction.status.substring(1)}',
                    style: AppTextStyles.caption.copyWith(
                      color: transaction.status.toLowerCase() == 'successful'
                          ? AppColors.success
                          : transaction.status.toLowerCase() == 'failed'
                              ? AppColors.error
                              : AppColors.greyText,
                      fontWeight: FontWeight.w600,
                      fontSize: 10,
                    ),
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

