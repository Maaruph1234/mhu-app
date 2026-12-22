import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/services/supabase_providers.dart';
import '../../../../shared/services/xpress_wallet_service.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../../../../shared/widgets/mhu_text_field.dart';
import '../../../../shared/utils/error_display.dart';

/// Wallet funding via a permanent Xpress Wallet (Providus Bank) account --
/// matches the web app's FundWallet.tsx exactly (same shared backend). The
/// user gets one dedicated, REAL Providus Bank account number (created
/// once, using their BVN/DOB/address) and any transfer into it credits
/// their wallet automatically via xpresswallet-webhook.
class FundWalletScreen extends ConsumerStatefulWidget {
  const FundWalletScreen({super.key});

  @override
  ConsumerState<FundWalletScreen> createState() => _FundWalletScreenState();
}

class _FundWalletScreenState extends ConsumerState<FundWalletScreen> {
  XpressWalletAccount? _account;
  bool _loadingAccount = true;
  bool _creating = false;
  String? _createError;
  final _bvnController = TextEditingController();
  final _addressController = TextEditingController();
  DateTime? _dateOfBirth;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _loadAccount();
  }

  @override
  void dispose() {
    _bvnController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _loadAccount() async {
    try {
      final account = await XpressWalletService.getMyAccount();
      if (mounted) setState(() => _account = account);
    } finally {
      if (mounted) setState(() => _loadingAccount = false);
    }
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 25),
      firstDate: DateTime(now.year - 100),
      lastDate: DateTime(now.year - 16),
    );
    if (picked != null && mounted) setState(() => _dateOfBirth = picked);
  }

  Future<void> _createAccount() async {
    setState(() => _createError = null);
    if (_bvnController.text.trim().length != 11) {
      setState(() => _createError = 'Enter a valid 11-digit BVN');
      return;
    }
    if (_dateOfBirth == null) {
      setState(() => _createError = 'Enter your date of birth');
      return;
    }
    if (_addressController.text.trim().isEmpty) {
      setState(() => _createError = 'Enter your address');
      return;
    }
    setState(() => _creating = true);
    try {
      final dob = _dateOfBirth!;
      final dobString =
          '${dob.year.toString().padLeft(4, '0')}-${dob.month.toString().padLeft(2, '0')}-${dob.day.toString().padLeft(2, '0')}';
      final account = await XpressWalletService.createAccount(
        bvn: _bvnController.text.trim(),
        dateOfBirth: dobString,
        address: _addressController.text.trim(),
      );
      if (mounted) setState(() => _account = account);
    } catch (e) {
      if (mounted) setState(() => _createError = describeError(e));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  void _copyAccountNumber() {
    if (_account == null) return;
    Clipboard.setData(ClipboardData(text: _account!.accountNumber));
    setState(() => _copied = true);
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = false);
    });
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
        title: Text('Fund Wallet', style: AppTextStyles.h3),
        bottom: PreferredSize(
          preferredSize: const Size(double.infinity, 1),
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
              width: double.infinity,
              padding: const EdgeInsets.all(AppSizes.lg),
              decoration: BoxDecoration(
                gradient: AppColors.walletCardGradient,
                borderRadius: BorderRadius.circular(AppSizes.radiusLg),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Current Balance',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.white.withOpacity(0.8),
                    ),
                  ),
                  const SizedBox(height: AppSizes.xs),
                  Text(balanceText, style: AppTextStyles.walletBalance),
                ],
              ),
            ),
            const SizedBox(height: AppSizes.xl),

            if (_loadingAccount)
              const Center(child: CircularProgressIndicator())
            else if (_account == null) ...[
              Text('Verify your identity to get a funding account', style: AppTextStyles.labelLarge),
              const SizedBox(height: AppSizes.sm),
              Container(
                padding: const EdgeInsets.all(AppSizes.md),
                decoration: BoxDecoration(
                  color: AppColors.lightBlue,
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.shield_outlined, color: AppColors.primaryBlue, size: 18),
                    const SizedBox(width: AppSizes.sm),
                    Expanded(
                      child: Text(
                        "We need your BVN, date of birth, and address to generate a dedicated bank "
                        "account in your name. This is a one-time step required by regulation — it's "
                        "sent securely and only used to create the account.",
                        style: AppTextStyles.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSizes.md),
              MhuTextField(
                label: 'BVN',
                hint: '11-digit BVN',
                controller: _bvnController,
                keyboardType: TextInputType.number,
                prefixIcon: Icons.verified_user_outlined,
              ),
              const SizedBox(height: AppSizes.md),
              Text('Date of birth', style: AppTextStyles.labelMedium),
              const SizedBox(height: AppSizes.xs),
              GestureDetector(
                onTap: _pickDateOfBirth,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: AppSizes.md),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today_outlined, size: 18, color: AppColors.greyText),
                      const SizedBox(width: AppSizes.sm),
                      Expanded(
                        child: Text(
                          _dateOfBirth == null
                              ? 'Select your date of birth'
                              : '${_dateOfBirth!.year}-${_dateOfBirth!.month.toString().padLeft(2, '0')}-${_dateOfBirth!.day.toString().padLeft(2, '0')}',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: _dateOfBirth == null ? AppColors.greyText : AppColors.darkText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSizes.md),
              MhuTextField(
                label: 'Address',
                hint: 'Your home or business address',
                controller: _addressController,
                prefixIcon: Icons.home_outlined,
              ),
              if (_createError != null) ...[
                const SizedBox(height: AppSizes.sm),
                Text(_createError!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
              ],
              const SizedBox(height: AppSizes.md),
              MhuButton(
                label: 'Generate my funding account',
                onPressed: _creating ? null : _createAccount,
                isLoading: _creating,
              ),
            ] else ...[
              Text('Bank transfer', style: AppTextStyles.labelLarge),
              const SizedBox(height: AppSizes.sm),
              Container(
                padding: const EdgeInsets.all(AppSizes.md),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                ),
                child: Column(
                  children: [
                    _accountRow('Bank', _account!.bankName),
                    const SizedBox(height: AppSizes.sm),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Account number', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText)),
                        GestureDetector(
                          onTap: _copyAccountNumber,
                          child: Row(
                            children: [
                              Text(_account!.accountNumber, style: AppTextStyles.labelMedium),
                              const SizedBox(width: 4),
                              const Icon(Icons.copy_rounded, size: 14, color: AppColors.greyText),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSizes.sm),
                    _accountRow('Account name', _account!.accountName),
                  ],
                ),
              ),
              if (_copied) ...[
                const SizedBox(height: AppSizes.xs),
                const Text('Account number copied.', style: TextStyle(color: AppColors.success, fontSize: 12)),
              ],
              const SizedBox(height: AppSizes.sm),
              Text(
                'Transfers to this account reflect in your wallet automatically, usually within a minute.',
                style: AppTextStyles.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _accountRow(String label, String value) {
    // crossAxisAlignment.start + Expanded/right-align lets long values (like
    // a long account name) wrap onto a second line and stay right-aligned,
    // instead of overflowing off-screen and overlapping the label (a plain
    // spaceBetween Row with two unconstrained Text widgets doesn't wrap).
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText)),
        const SizedBox(width: AppSizes.sm),
        Expanded(
          child: Text(
            value,
            style: AppTextStyles.labelMedium,
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }
}
