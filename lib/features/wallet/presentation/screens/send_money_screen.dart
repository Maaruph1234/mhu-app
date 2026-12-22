import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/services/supabase_providers.dart';
import '../../../../shared/services/xpress_wallet_service.dart';
import '../../../../shared/utils/pin_flow.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../../../../shared/widgets/mhu_text_field.dart';
import '../../../../shared/utils/error_display.dart';
import '../../../../shared/utils/amount_input.dart';
import '../../../../shared/utils/daily_limit_dialog.dart';

/// Two transfer paths, matching src/pages/dashboard/Transfer.tsx in the
/// sibling React project exactly (same shared Supabase project):
///   - "Transfer to MHU user": calls the `transfer_funds` RPC, which moves
///     money between two real wallets atomically server-side (previously
///     this screen only ever debited the sender via a plain UPDATE and
///     never credited anyone -- that bug is fixed by using the RPC).
///   - "Transfer to bank": Xpress Wallet transfer, via the shared
///     `xpresswallet-transfer` Edge Function (list banks / resolve account
///     name / payout). Debits a REAL Providus Bank sub-account belonging to
///     this user, not a shared pooled balance -- see xpress_wallet_service.dart.
class SendMoneyScreen extends ConsumerStatefulWidget {
  const SendMoneyScreen({super.key});

  @override
  ConsumerState<SendMoneyScreen> createState() => _SendMoneyScreenState();
}

enum _Tab { mhu, bank }

class _SendMoneyScreenState extends ConsumerState<SendMoneyScreen> {
  _Tab _tab = _Tab.mhu;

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
        title: Text('Send Money', style: AppTextStyles.h3),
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
                    'Available Balance',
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
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _TabButton(
                      label: 'MHU user',
                      selected: _tab == _Tab.mhu,
                      onTap: () => setState(() => _tab = _Tab.mhu),
                    ),
                  ),
                  Expanded(
                    child: _TabButton(
                      label: 'Bank account',
                      selected: _tab == _Tab.bank,
                      onTap: () => setState(() => _tab = _Tab.bank),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSizes.lg),
            if (_tab == _Tab.mhu)
              _TransferToMhuUser(onDone: () => ref.refresh(walletBalanceProvider))
            else
              _TransferToBank(onDone: () => ref.refresh(walletBalanceProvider)),
          ],
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(AppSizes.radiusSm),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 4,
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: AppTextStyles.labelMedium.copyWith(
            color: selected ? AppColors.darkText : AppColors.greyText,
          ),
        ),
      ),
    );
  }
}

class _TransferToMhuUser extends StatefulWidget {
  final VoidCallback onDone;
  const _TransferToMhuUser({required this.onDone});

  @override
  State<_TransferToMhuUser> createState() => _TransferToMhuUserState();
}

class _TransferToMhuUserState extends State<_TransferToMhuUser> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _identifierController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _submit() async {
    if (!_formKey.currentState!.validate()) return;

    // Transaction PIN gate: money doesn't move until this returns true. If
    // the user has no PIN yet, requireTransactionPin sends them to set one
    // up first -- backing out of THAT screen used to bring them back here
    // with nothing on screen explaining why the transfer didn't happen, as
    // if the app had silently failed. Now it says so explicitly.
    final pinOk = await requireTransactionPin(context);
    if (!mounted) return;
    if (!pinOk) {
      setState(() => _error = 'Transfer cancelled — a transaction PIN is required to send money.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final amount = parseAmount(_amountController.text);
      final reference = await XpressWalletService.peerTransfer(
        identifier: _identifierController.text.trim(),
        amount: amount,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
      );
      widget.onDone();
      if (!mounted) return;
      context.push(
        AppRoutes.transactionSuccess,
        extra: {
          'amount': parseAmount(_amountController.text).toString(),
          'recipient': _identifierController.text.trim(),
          'reference': reference,
        },
      );
    } catch (e) {
      if (isDailyLimitError(e)) {
        if (mounted) showDailyLimitDialog(context);
      } else {
        setState(
          () => _error = describeError(e),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Send money instantly to any MHU user, free of charge.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: AppSizes.md),
          MhuTextField(
            label: 'Recipient',
            hint: 'Phone number or email',
            controller: _identifierController,
            prefixIcon: Icons.person_outline_rounded,
            textInputAction: TextInputAction.next,
            validator: (value) =>
                (value == null || value.isEmpty) ? 'Required' : null,
          ),
          const SizedBox(height: AppSizes.md),
          MhuTextField(
            label: 'Amount (₦)',
            hint: '0.00',
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            prefixIcon: Icons.payments_outlined,
            inputFormatters: [AmountInputFormatter()],
            textInputAction: TextInputAction.next,
            validator: (value) {
              final amount = parseAmount(value);
              if (amount < 100) return 'Minimum amount is ₦100';
              return null;
            },
          ),
          const SizedBox(height: AppSizes.md),
          MhuTextField(
            label: 'Note (optional)',
            hint: "What's this for?",
            controller: _noteController,
            textInputAction: TextInputAction.done,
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
            label: 'Send money',
            onPressed: _isLoading ? null : _submit,
            isLoading: _isLoading,
          ),
        ],
      ),
    );
  }
}

class _TransferToBank extends StatefulWidget {
  final VoidCallback onDone;
  const _TransferToBank({required this.onDone});

  @override
  State<_TransferToBank> createState() => _TransferToBankState();
}

class _TransferToBankState extends State<_TransferToBank> {
  final _formKey = GlobalKey<FormState>();
  final _accountController = TextEditingController();
  final _amountController = TextEditingController();
  final _narrationController = TextEditingController();
  List<Map<String, dynamic>> _banks = [];
  String? _bankCode;
  bool _loadingBanks = true;
  bool _resolving = false;
  String? _accountName;
  bool _isLoading = false;
  String? _error;
  Timer? _quoteTimer;
  Map<String, dynamic>? _quote; // fee preview from the server

  @override
  void initState() {
    super.initState();
    _loadBanks();
  }

  void _onAmountChanged(String v) {
    _quoteTimer?.cancel();
    final a = parseAmount(v);
    if (a < 100) {
      if (_quote != null) setState(() => _quote = null);
      return;
    }
    _quoteTimer = Timer(const Duration(milliseconds: 500), () => _fetchQuote(a));
  }

  Future<void> _fetchQuote(double amount) async {
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'xpresswallet-transfer',
        body: {'action': 'quote', 'amount': amount},
      );
      final data = res.data as Map<String, dynamic>? ?? {};
      if (mounted && parseAmount(_amountController.text) == amount && data['totalFee'] != null) {
        setState(() => _quote = data);
      }
    } catch (_) {
      // Preview only -- the real fee is applied on the server regardless.
    }
  }

  Widget _feeSummary() {
    final q = _quote!;
    final amount = parseAmount(_amountController.text);
    final fee = (q['totalFee'] as num).toDouble();
    final total = (q['totalDebit'] as num).toDouble();
    Widget row(String l, String v, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l, style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText)),
              Text(v,
                  style: AppTextStyles.bodyMedium.copyWith(
                      fontWeight: bold ? FontWeight.w700 : FontWeight.w500, color: AppColors.darkText)),
            ],
          ),
        );
    return Container(
      margin: const EdgeInsets.only(top: AppSizes.sm),
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
      ),
      child: Column(
        children: [
          row('Amount', formatCurrency(amount)),
          row('Transfer fee', formatCurrency(fee)),
          const Divider(height: 14),
          row('Total to be debited', formatCurrency(total), bold: true),
        ],
      ),
    );
  }

  Future<void> _loadBanks() async {
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'xpresswallet-transfer',
        body: {'action': 'banks'},
      );
      final data = res.data as Map<String, dynamic>? ?? {};
      final banks = (data['banks'] as List? ?? [])
          .cast<Map<String, dynamic>>();
      if (mounted) {
        setState(() {
          _banks = banks;
          // No longer auto-selecting the first bank in the list -- with a
          // real bank picker now (see _pickBank), silently pre-selecting
          // an arbitrary bank risks someone not noticing and sending to
          // the wrong one.
          _loadingBanks = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = describeError(e);
          _loadingBanks = false;
        });
      }
    }
  }

  String? get _selectedBankName {
    if (_bankCode == null) return null;
    for (final b in _banks) {
      if (b['code'] == _bankCode) return b['name'] as String?;
    }
    return null;
  }

  Future<void> _pickBank() async {
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppSizes.radiusLg)),
      ),
      builder: (_) => _BankPickerSheet(banks: _banks),
    );
    if (selected != null && mounted) {
      setState(() {
        _bankCode = selected['code'] as String?;
        _accountName = null;
      });
      if (_accountController.text.trim().length == 10) _resolveAccount();
    }
  }

  Future<void> _resolveAccount() async {
    if (_bankCode == null || _accountController.text.trim().length < 10) {
      return;
    }
    setState(() {
      _resolving = true;
      _accountName = null;
      _error = null;
    });
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'xpresswallet-transfer',
        body: {
          'action': 'resolve',
          'bankCode': _bankCode,
          'accountNumber': _accountController.text.trim(),
        },
      );
      final data = res.data as Map<String, dynamic>? ?? {};
      if (mounted) {
        setState(() => _accountName = data['accountName'] as String?);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = describeError(e));
      }
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  void _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_accountName == null) {
      // Don't clobber a more specific error already surfaced by the resolve
      // attempt (e.g. the real reason Payvessel rejected the account) with
      // this generic fallback -- only set it if nothing else already
      // explains what's wrong.
      setState(
        () => _error ??=
            'Resolve the account number first so you can confirm who you\'re sending to.',
      );
      return;
    }

    // Transaction PIN gate: money doesn't move until this returns true. If
    // the user has no PIN yet, requireTransactionPin sends them to set one
    // up first -- backing out of THAT screen used to bring them back here
    // with nothing on screen explaining why the transfer didn't happen, as
    // if the app had silently failed. Now it says so explicitly.
    final pinOk = await requireTransactionPin(context);
    if (!mounted) return;
    if (!pinOk) {
      setState(() => _error = 'Transfer cancelled — a transaction PIN is required to send money.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'xpresswallet-transfer',
        body: {
          'bankCode': _bankCode,
          'accountNumber': _accountController.text.trim(),
          'accountName': _accountName,
          'amount': parseAmount(_amountController.text),
          'narration': _narrationController.text.trim(),
        },
      );
      final data = res.data as Map<String, dynamic>? ?? {};
      if (data['success'] != true) {
        throw Exception(data['message'] as String? ?? 'Bank transfer failed');
      }
      widget.onDone();
      if (!mounted) return;
      context.push(
        AppRoutes.transactionSuccess,
        extra: {
          'amount': parseAmount(_amountController.text).toString(),
          'recipient': _accountName ?? _accountController.text.trim(),
          'reference': data['reference'] as String? ?? '',
        },
      );
    } catch (e) {
      if (isDailyLimitError(e)) {
        if (mounted) showDailyLimitDialog(context);
      } else {
        setState(() => _error = describeError(e));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _quoteTimer?.cancel();
    _accountController.dispose();
    _amountController.dispose();
    _narrationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Send money from your wallet to any Nigerian bank account.',
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: AppSizes.md),
          Text('Bank', style: AppTextStyles.labelMedium),
          const SizedBox(height: AppSizes.xs),
          // A plain dropdown of every Nigerian bank (40-90+ entries
          // depending on Payvessel's list) meant scrolling past dozens of
          // names to find one. This opens a searchable picker instead.
          GestureDetector(
            onTap: _loadingBanks ? null : _pickBank,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: AppSizes.md),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _loadingBanks
                          ? 'Loading banks…'
                          : (_selectedBankName ?? 'Select a bank'),
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: _selectedBankName == null ? AppColors.greyText : AppColors.darkText,
                      ),
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.greyText),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSizes.md),
          MhuTextField(
            label: 'Account number',
            hint: '10-digit account number',
            controller: _accountController,
            keyboardType: TextInputType.number,
            maxLines: 1,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
            ],
            onChanged: (v) {
              if (_accountName != null) setState(() => _accountName = null);
              if (v.length == 10) _resolveAccount();
            },
            validator: (value) =>
                (value == null || value.length < 10) ? 'Enter a valid account number' : null,
          ),
          if (_resolving)
            Padding(
              padding: const EdgeInsets.only(top: AppSizes.xs),
              child: Text(
                'Confirming account name…',
                style: AppTextStyles.bodySmall,
              ),
            ),
          if (_accountName != null)
            Container(
              margin: const EdgeInsets.only(top: AppSizes.xs),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.md,
                vertical: AppSizes.sm,
              ),
              decoration: BoxDecoration(
                color: AppColors.successLight,
                borderRadius: BorderRadius.circular(AppSizes.radiusSm),
              ),
              child: Text(
                _accountName!,
                style: const TextStyle(
                  color: AppColors.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(height: AppSizes.md),
          MhuTextField(
            label: 'Amount (₦)',
            hint: '0.00',
            controller: _amountController,
            keyboardType: TextInputType.number,
            inputFormatters: [AmountInputFormatter()],
            onChanged: _onAmountChanged,
            validator: (value) {
              final amount = parseAmount(value);
              if (amount < 100) return 'Minimum amount is ₦100';
              return null;
            },
          ),
          if (_quote != null) _feeSummary(),
          const SizedBox(height: AppSizes.md),
          MhuTextField(
            label: 'Narration (optional)',
            hint: "What's this for?",
            controller: _narrationController,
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
            label: 'Send to bank',
            onPressed: _isLoading ? null : _submit,
            isLoading: _isLoading,
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet with a search field over the full bank list -- replaces a
/// plain DropdownButton that made someone scroll past every one of
/// Payvessel's 40-90+ supported banks to find theirs.
class _BankPickerSheet extends StatefulWidget {
  final List<Map<String, dynamic>> banks;
  const _BankPickerSheet({required this.banks});

  @override
  State<_BankPickerSheet> createState() => _BankPickerSheetState();
}

class _BankPickerSheetState extends State<_BankPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _query.isEmpty
        ? widget.banks
        : widget.banks
            .where((b) => (b['name'] as String? ?? '').toLowerCase().contains(_query.toLowerCase()))
            .toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            const SizedBox(height: AppSizes.sm),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: const EdgeInsets.all(AppSizes.pagePadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Select bank', style: AppTextStyles.h3),
                  const SizedBox(height: AppSizes.md),
                  TextField(
                    controller: _searchController,
                    autofocus: true,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Search banks',
                      prefixIcon: const Icon(Icons.search_rounded),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                        borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text('No banks match "$_query"', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText)),
                    )
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, i) {
                        final bank = filtered[i];
                        return ListTile(
                          title: Text(bank['name'] as String? ?? '', style: AppTextStyles.bodyMedium),
                          onTap: () => Navigator.of(context).pop(bank),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
