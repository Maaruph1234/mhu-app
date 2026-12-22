import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';

final invoicesProvider = StreamProvider<List<Map<String, dynamic>>>((ref) {
  final user = Supabase.instance.client.auth.currentUser;
  if (user == null) return Stream.value([]);

  return Supabase.instance.client
      .from('invoices')
      .stream(primaryKey: ['id'])
      .eq('business_id', user.id)
      .order('created_at', ascending: false)
      .map((rows) => rows.cast<Map<String, dynamic>>());
});

class InvoicesScreen extends ConsumerStatefulWidget {
  const InvoicesScreen({super.key});

  @override
  ConsumerState<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends ConsumerState<InvoicesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'paid':
        return AppColors.success;
      case 'pending':
        return AppColors.warning;
      case 'overdue':
        return AppColors.error;
      default:
        return AppColors.greyText;
    }
  }

  Color _getStatusBgColor(String status) {
    switch (status) {
      case 'paid':
        return AppColors.successLight;
      case 'pending':
        return AppColors.warningLight;
      case 'overdue':
        return AppColors.errorLight;
      default:
        return AppColors.background;
    }
  }

  @override
  Widget build(BuildContext context) {
    final invoicesAsync = ref.watch(invoicesProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
        title: Text('Invoices', style: AppTextStyles.h3),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            color: AppColors.primaryBlue,
            onPressed: () => _showCreateInvoiceSheet(context),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primaryBlue,
          unselectedLabelColor: AppColors.greyText,
          indicatorColor: AppColors.primaryBlue,
          tabs: const [
            Tab(text: 'All'),
            Tab(text: 'Pending'),
            Tab(text: 'Paid'),
          ],
        ),
      ),
      body: invoicesAsync.when(
        data: (invoices) {
          final totalInvoiced = invoices.fold<double>(
            0,
            (sum, inv) => sum + ((inv['amount'] as num?)?.toDouble() ?? 0),
          );
          final pendingAmount = invoices
              .where((inv) => inv['status'] == 'pending')
              .fold<double>(
                0,
                (sum, inv) =>
                    sum + ((inv['amount'] as num?)?.toDouble() ?? 0),
              );
          final paidAmount = invoices
              .where((inv) => inv['status'] == 'paid')
              .fold<double>(
                0,
                (sum, inv) =>
                    sum + ((inv['amount'] as num?)?.toDouble() ?? 0),
              );

          return Column(
            children: [
              Container(
                color: AppColors.white,
                padding: const EdgeInsets.all(AppSizes.pagePadding),
                child: Row(
                  children: [
                    Expanded(
                      child: _SummaryCard(
                        label: 'Total Invoiced',
                        amount: '₦${totalInvoiced.toStringAsFixed(0)}',
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    const SizedBox(width: AppSizes.sm),
                    Expanded(
                      child: _SummaryCard(
                        label: 'Pending',
                        amount: '₦${pendingAmount.toStringAsFixed(0)}',
                        color: AppColors.warning,
                      ),
                    ),
                    const SizedBox(width: AppSizes.sm),
                    Expanded(
                      child: _SummaryCard(
                        label: 'Received',
                        amount: '₦${paidAmount.toStringAsFixed(0)}',
                        color: AppColors.success,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildInvoiceList(invoices, null),
                    _buildInvoiceList(invoices, 'pending'),
                    _buildInvoiceList(invoices, 'paid'),
                  ],
                ),
              ),
            ],
          );
        },
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.primaryBlue),
        ),
        error: (_, __) => Center(
          child: Text(
            'Failed to load invoices',
            style: AppTextStyles.bodyMedium,
          ),
        ),
      ),
    );
  }

  Widget _buildInvoiceList(
    List<Map<String, dynamic>> invoices,
    String? filter,
  ) {
    final filtered = filter == null
        ? invoices
        : invoices.where((i) => i['status'] == filter).toList();

    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 48,
              color: AppColors.greyText.withOpacity(0.4),
            ),
            const SizedBox(height: AppSizes.md),
            Text(
              'No invoices yet',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.greyText,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AppSizes.pagePadding),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final invoice = filtered[index];
        final status = invoice['status'] as String? ?? 'pending';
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
                  Icons.receipt_rounded,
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
                      invoice['invoice_number'] as String? ?? '',
                      style: AppTextStyles.labelMedium,
                    ),
                    Text(
                      invoice['client_name'] as String? ?? '',
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '₦${invoice['amount']}',
                    style: AppTextStyles.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSizes.sm,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _getStatusBgColor(status),
                      borderRadius:
                          BorderRadius.circular(AppSizes.radiusRound),
                    ),
                    child: Text(
                      status[0].toUpperCase() + status.substring(1),
                      style: AppTextStyles.caption.copyWith(
                        color: _getStatusColor(status),
                        fontWeight: FontWeight.w600,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _showCreateInvoiceSheet(BuildContext context) {
    final clientController = TextEditingController();
    final amountController = TextEditingController();
    final descController = TextEditingController();

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
        ),
        child: Container(
          padding: const EdgeInsets.all(AppSizes.pagePadding),
          decoration: const BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(AppSizes.radiusXl),
              topRight: Radius.circular(AppSizes.radiusXl),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSizes.lg),
              Text('Create Invoice', style: AppTextStyles.h2),
              const SizedBox(height: AppSizes.lg),
              TextFormField(
                controller: clientController,
                decoration: InputDecoration(
                  labelText: 'Client Name',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  ),
                ),
              ),
              const SizedBox(height: AppSizes.md),
              TextFormField(
                controller: amountController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Amount (₦)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  ),
                ),
              ),
              const SizedBox(height: AppSizes.md),
              TextFormField(
                controller: descController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Description',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  ),
                ),
              ),
              const SizedBox(height: AppSizes.xl),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () async {
                    final user = Supabase.instance.client.auth.currentUser;
                    if (user == null) return;
                    if (clientController.text.isEmpty ||
                        amountController.text.isEmpty) return;

                    final invoiceNumber =
                        'INV-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

                    await Supabase.instance.client.from('invoices').insert({
                      'business_id': user.id,
                      'invoice_number': invoiceNumber,
                      'client_name': clientController.text,
                      'amount': double.tryParse(amountController.text) ?? 0,
                      'description': descController.text,
                      'status': 'pending',
                    });

                    if (sheetContext.mounted) {
                      Navigator.pop(sheetContext);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppSizes.radiusMd),
                    ),
                  ),
                  child: Text(
                    'Create Invoice',
                    style: AppTextStyles.buttonText,
                  ),
                ),
              ),
              const SizedBox(height: AppSizes.md),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final String amount;
  final Color color;

  const _SummaryCard({
    required this.label,
    required this.amount,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSizes.sm),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTextStyles.caption.copyWith(color: color)),
          const SizedBox(height: 4),
          Text(
            amount,
            style: AppTextStyles.labelMedium.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
