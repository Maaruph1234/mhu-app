import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/services/supabase_providers.dart';
import '../../../../shared/services/vtpass_service.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../../../../shared/utils/error_display.dart';
import '../../../../shared/utils/pin_flow.dart';

/// Exam result-checker pin purchase (WAEC) -- wired to the same shared
/// `vtpass-purchase` Edge Function used by BuyAirtimeScreen and by the
/// sibling React web app's ExamPins.tsx. Only WAEC is offered: VTpass has
/// no NECO result-checker product, and JAMB needs an extra profile-ID field
/// not built here -- see vtpass-purchase/index.ts's header comment, this
/// mirrors that same deliberate scope.
class ExamPinsScreen extends ConsumerStatefulWidget {
  const ExamPinsScreen({super.key});

  @override
  ConsumerState<ExamPinsScreen> createState() => _ExamPinsScreenState();
}

class _ExamBody {
  final String id;
  final String name;
  final double price;
  const _ExamBody(this.id, this.name, this.price);
}

// Matches src/data/reference.ts EXAM_BODIES exactly -- same VTpass price.
const _examBodies = [_ExamBody('waec', 'WAEC', 3400)];

class _ExamPinsScreenState extends ConsumerState<ExamPinsScreen> {
  String _examId = _examBodies.first.id;
  int _quantity = 1;
  bool _isLoading = false;
  String? _error;

  _ExamBody get _exam => _examBodies.firstWhere((e) => e.id == _examId);
  double get _total => _exam.price * _quantity;

  void _pay() async {
    final pinOk = await requireTransactionPin(context);
    if (!mounted) return;
    if (!pinOk) {
      setState(() => _error = 'Purchase cancelled — a transaction PIN is required to pay.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final result = await VtpassService.purchase(
        service: 'exam-pin',
        serviceId: _examId,
        quantity: _quantity,
        amount: _total,
      );
      if (!result.success) throw Exception(result.message);

      ref.refresh(walletBalanceProvider);
      if (!mounted) return;
      setState(() => _isLoading = false);
      context.push(
        AppRoutes.transactionSuccess,
        extra: {
          'amount': _total.toStringAsFixed(0),
          'recipient': '${_quantity} ${_exam.name} pin(s)',
          'reference': result.reference,
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final walletBalance = ref.watch(walletBalanceProvider);
    // See home_screen.dart's balanceText comment -- .value keeps the last
    // known balance visible through loading/reconnect blips instead of
    // flashing to ₦0.00.
    final balanceText = walletBalance.value != null
        ? formatCurrency(walletBalance.value!)
        : '₦0.00';

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
        title: Text('Exam Pins', style: AppTextStyles.h3),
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
            Container(
              padding: const EdgeInsets.all(AppSizes.md),
              decoration: BoxDecoration(
                color: AppColors.lightBlue,
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Wallet Balance',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.primaryBlue,
                    ),
                  ),
                  Text(
                    balanceText,
                    style: AppTextStyles.labelLarge.copyWith(
                      color: AppColors.primaryBlue,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSizes.lg),
            Text('Exam body', style: AppTextStyles.labelLarge),
            const SizedBox(height: AppSizes.sm),
            Row(
              children: _examBodies.map((e) {
                final isSelected = _examId == e.id;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _examId = e.id),
                    child: Container(
                      margin: const EdgeInsets.only(right: AppSizes.xs),
                      padding: const EdgeInsets.all(AppSizes.md),
                      decoration: BoxDecoration(
                        color: isSelected ? AppColors.lightBlue : AppColors.white,
                        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                        border: Border.all(
                          color: isSelected ? AppColors.primaryBlue : AppColors.border,
                          width: isSelected ? 1.5 : 0.5,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.name,
                            style: AppTextStyles.labelMedium.copyWith(
                              color: isSelected ? AppColors.primaryBlue : AppColors.darkText,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${formatCurrency(e.price)} / pin',
                            style: AppTextStyles.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSizes.md),
            Text('Quantity', style: AppTextStyles.labelLarge),
            const SizedBox(height: AppSizes.sm),
            Row(
              children: [
                _QtyButton(
                  icon: Icons.remove_rounded,
                  onTap: _quantity > 1
                      ? () => setState(() => _quantity--)
                      : null,
                ),
                Container(
                  width: 56,
                  alignment: Alignment.center,
                  child: Text('$_quantity', style: AppTextStyles.h3),
                ),
                _QtyButton(
                  icon: Icons.add_rounded,
                  onTap: _quantity < 20
                      ? () => setState(() => _quantity++)
                      : null,
                ),
              ],
            ),
            const SizedBox(height: AppSizes.md),
            Text(
              'Total: ${formatCurrency(_total)}',
              style: AppTextStyles.labelLarge,
            ),
            const SizedBox(height: AppSizes.lg),
            if (_error != null) ...[
              Text(
                _error!,
                style: const TextStyle(color: AppColors.error, fontSize: 13),
              ),
              const SizedBox(height: AppSizes.md),
            ],
            MhuButton(
              label: 'Buy Pin',
              onPressed: _isLoading ? null : _pay,
              isLoading: _isLoading,
            ),
          ],
        ),
      ),
    );
  }
}

class _QtyButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  const _QtyButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSizes.radiusMd),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        ),
        child: Icon(
          icon,
          size: 18,
          color: onTap == null ? AppColors.greyText : AppColors.darkText,
        ),
      ),
    );
  }
}
