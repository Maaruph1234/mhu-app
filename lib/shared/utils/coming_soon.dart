import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_sizes.dart';
import '../../core/theme/text_styles.dart';

/// Shown instead of opening a feature that's switched off for now (delivery /
/// dispatch / rider). Keeps the destination screens (maps, tracking) out of
/// reach until they're ready, without deleting any of their code.
Future<void> showComingSoon(BuildContext context, {String feature = 'Delivery'}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusLg)),
      title: Row(
        children: [
          const Icon(Icons.schedule_rounded, color: AppColors.primaryBlue),
          const SizedBox(width: AppSizes.sm),
          Text('Coming soon', style: AppTextStyles.h3),
        ],
      ),
      content: Text(
        '$feature is not available yet. We\'ll let you know as soon as it\'s live.',
        style: AppTextStyles.bodyMedium,
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
      ],
    ),
  );
}
