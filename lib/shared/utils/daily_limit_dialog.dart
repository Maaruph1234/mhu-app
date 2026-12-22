import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/routes/app_routes.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_sizes.dart';
import '../../core/theme/text_styles.dart';
import 'error_display.dart';

/// True when a transfer failed because the daily transfer limit was exceeded
/// (the server's message mentions "daily transfer limit").
bool isDailyLimitError(Object e) {
  final text = '$e ${describeError(e)}'.toLowerCase();
  return text.contains('daily transfer limit');
}

/// "OOPS!" popup shown when a transfer is blocked by the daily limit, with an
/// "Update now" button that opens Profile (where the tier upgrade lives).
Future<void> showDailyLimitDialog(BuildContext context) async {
  var tier = 1;
  try {
    final res = await Supabase.instance.client.rpc('my_daily_transfer_status');
    tier = ((res as Map)['tier'] as num?)?.toInt() ?? 1;
  } catch (_) {}
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusLg)),
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: () => Navigator.pop(ctx),
                child: const Icon(Icons.close_rounded, color: AppColors.greyText),
              ),
            ),
            Text('OOPS!', style: AppTextStyles.h3),
            const SizedBox(height: AppSizes.sm),
            Text(
              tier >= 3
                  ? "You've reached today's daily transaction limit. It resets at midnight."
                  : 'Exceeded the Tier $tier Daily Transaction Limit today. Upgrade your account tier to increase your daily limit.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium,
            ),
            const SizedBox(height: AppSizes.lg),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  if (tier < 3) context.push(AppRoutes.profile);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
                ),
                child: Text(tier >= 3 ? 'OK' : 'Update now', style: AppTextStyles.buttonText),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
