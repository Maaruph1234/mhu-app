import 'package:flutter/material.dart';
import '../../../../shared/services/supabase_providers.dart' show formatCurrency;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../../../../shared/widgets/receipt_sheet.dart';
import '../../../../shared/utils/transaction_display.dart';

class TransactionSuccessScreen extends StatefulWidget {
  final String amount;
  final String recipient;
  final String? reference;

  const TransactionSuccessScreen({
    super.key,
    required this.amount,
    required this.recipient,
    this.reference,
  });

  @override
  State<TransactionSuccessScreen> createState() =>
      _TransactionSuccessScreenState();
}

class _TransactionSuccessScreenState extends State<TransactionSuccessScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _scaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.elasticOut),
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.4, 1.0, curve: Curves.easeIn),
      ),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.pagePadding),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Spacer(),

              // Animated success checkmark
              AnimatedBuilder(
                animation: _scaleAnimation,
                builder: (context, child) {
                  return Transform.scale(
                    scale: _scaleAnimation.value,
                    child: child,
                  );
                },
                child: Container(
                  width: 100,
                  height: 100,
                  decoration: const BoxDecoration(
                    color: AppColors.success,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: AppColors.white,
                    size: 56,
                  ),
                ),
              ),

              const SizedBox(height: AppSizes.xl),

              // Success text
              FadeTransition(
                opacity: _fadeAnimation,
                child: Column(
                  children: [
                    Text(
                      'Payment Successful!',
                      style: AppTextStyles.h1.copyWith(
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(height: AppSizes.md),
                    Text(
                      'You sent',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.greyText,
                      ),
                    ),
                    const SizedBox(height: AppSizes.xs),
                    Text(
                      formatCurrency(double.tryParse(widget.amount.replaceAll(',', '')) ?? 0),
                      style: AppTextStyles.h1.copyWith(fontSize: 36),
                    ),
                    const SizedBox(height: AppSizes.sm),
                    Text(
                      'to ${widget.recipient}',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.greyText,
                      ),
                    ),
                    const SizedBox(height: AppSizes.lg),

                    // Reference number
                    Container(
                      padding: const EdgeInsets.all(AppSizes.md),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius:
                            BorderRadius.circular(AppSizes.radiusMd),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Reference',
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: AppColors.greyText,
                            ),
                          ),
                          Text(
                            widget.reference?.isNotEmpty == true
                                ? widget.reference!
                                : '—',
                            style: AppTextStyles.labelMedium,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const Spacer(),

              // Buttons
              FadeTransition(
                opacity: _fadeAnimation,
                child: Column(
                  children: [
                    MhuButton(
                      label: 'Back to Home',
                      onPressed: () => context.go(AppRoutes.home),
                    ),
                    const SizedBox(height: AppSizes.md),
                    MhuButton(
                      label: 'View Receipt',
                      // Was a no-op () {} -- nothing happened at all when
                      // tapped. This screen only ever gets amount/
                      // recipient/reference (see app_router.dart), not a
                      // full transactions row, so a TransactionDisplay is
                      // built directly from what's on hand rather than
                      // re-fetching; styled the same as every other
                      // receipt in the app via showReceiptSheet.
                      onPressed: () async {
                        // Show the REAL transaction row (it carries the
                        // recipient/sender details); fall back to what this
                        // screen knows if the lookup fails.
                        final amt = double.tryParse(widget.amount.replaceAll(',', '')) ?? 0;
                        TransactionDisplay? tx;
                        try {
                          final ref = widget.reference ?? '';
                          if (ref.isNotEmpty) {
                            final row = await Supabase.instance.client
                                .from('transactions')
                                .select()
                                .eq('reference', ref)
                                .eq('user_id', Supabase.instance.client.auth.currentUser!.id)
                                .maybeSingle();
                            if (row != null) tx = TransactionDisplay.fromRow(row);
                          }
                        } catch (_) {}
                        tx ??= TransactionDisplay(
                          type: 'transfer_out',
                          title: 'Money sent',
                          subtitle: 'To ${widget.recipient}',
                          amount: amt,
                          amountLabel: formatCurrency(amt),
                          isCredit: false,
                          icon: Icons.send_rounded,
                          color: AppColors.primaryBlue,
                          status: 'successful',
                          reference: widget.reference ?? '',
                          createdAt: DateTime.now(),
                          dateLabel: DateFormat('MMM d, yyyy, h:mm a').format(DateTime.now()),
                          details: {'recipient_name': widget.recipient},
                        );
                        if (context.mounted) showReceiptSheet(context, tx);
                      },
                      variant: MhuButtonVariant.outline,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSizes.xl),
            ],
          ),
        ),
      ),
    );
  }
}
