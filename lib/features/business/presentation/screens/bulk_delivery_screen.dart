import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/widgets/mhu_button.dart';

class BulkDeliveryScreen extends StatefulWidget {
  const BulkDeliveryScreen({super.key});

  @override
  State<BulkDeliveryScreen> createState() => _BulkDeliveryScreenState();
}

class _BulkDeliveryScreenState extends State<BulkDeliveryScreen> {
  final List<Map<String, String>> _deliveries = [
    {'name': 'Aliyu Musa', 'address': 'Garki, Abuja', 'status': 'Pending'},
    {'name': 'Fatima Bello', 'address': 'Wuse 2, Abuja', 'status': 'Pending'},
    {'name': 'Chukwu Emeka', 'address': 'Maitama, Abuja', 'status': 'Pending'},
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
        title: Text('Bulk Delivery', style: AppTextStyles.h3),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppColors.border, height: 1),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(AppSizes.pagePadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: AppSizes.md),

            // ── Upload CSV banner ─────────────────────────────────
            GestureDetector(
              onTap: () {},
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSizes.lg),
                decoration: BoxDecoration(
                  color: AppColors.lightBlue,
                  borderRadius: BorderRadius.circular(AppSizes.radiusLg),
                  border: Border.all(
                    color: AppColors.primaryBlue.withOpacity(0.3),
                    style: BorderStyle.solid,
                  ),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.upload_file_rounded,
                      color: AppColors.primaryBlue,
                      size: 36,
                    ),
                    const SizedBox(height: AppSizes.sm),
                    Text(
                      'Upload CSV / Add List',
                      style: AppTextStyles.labelLarge.copyWith(
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tap to upload a CSV file with delivery addresses',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.primaryBlue.withOpacity(0.7),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: AppSizes.lg),

            // ── Stats row ─────────────────────────────────────────
            Row(
              children: [
                _BulkStat(
                  label: 'No. of Deliveries',
                  value: '${_deliveries.length}',
                ),
                const SizedBox(width: AppSizes.md),
                const _BulkStat(
                  label: 'Pickup Location',
                  value: 'Wuse, Abuja',
                ),
              ],
            ),

            const SizedBox(height: AppSizes.lg),

            // ── Delivery list ─────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Drop-off List', style: AppTextStyles.h3),
                Text(
                  '${_deliveries.length} locations added',
                  style: AppTextStyles.bodySmall,
                ),
              ],
            ),

            const SizedBox(height: AppSizes.md),

            Expanded(
              child: ListView.builder(
                itemCount: _deliveries.length,
                itemBuilder: (context, index) {
                  final delivery = _deliveries[index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: AppSizes.sm),
                    padding: const EdgeInsets.all(AppSizes.md),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: AppColors.lightBlue,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              '${index + 1}',
                              style: AppTextStyles.labelMedium.copyWith(
                                color: AppColors.primaryBlue,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSizes.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                delivery['name']!,
                                style: AppTextStyles.labelMedium,
                              ),
                              Text(
                                delivery['address']!,
                                style: AppTextStyles.caption,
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
                            color: AppColors.warningLight,
                            borderRadius: BorderRadius.circular(
                              AppSizes.radiusRound,
                            ),
                          ),
                          child: Text(
                            delivery['status']!,
                            style: AppTextStyles.caption.copyWith(
                              color: AppColors.warning,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            MhuButton(
              label: 'Continue',
              onPressed: () {},
            ),

            const SizedBox(height: AppSizes.md),
          ],
        ),
      ),
    );
  }
}

class _BulkStat extends StatelessWidget {
  final String label;
  final String value;

  const _BulkStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(AppSizes.md),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(AppSizes.radiusMd),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppTextStyles.caption),
            const SizedBox(height: 4),
            Text(value, style: AppTextStyles.labelLarge),
          ],
        ),
      ),
    );
  }
}
