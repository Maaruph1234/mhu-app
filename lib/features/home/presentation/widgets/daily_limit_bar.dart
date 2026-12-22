import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/services/supabase_providers.dart';

class DailyLimitStatus {
  final double limit;
  final double used;
  final double remaining;
  const DailyLimitStatus(this.limit, this.used, this.remaining);
}

/// Re-fetches whenever the transaction list changes (so it updates right after
/// a transfer).
final dailyLimitProvider = FutureProvider.autoDispose<DailyLimitStatus?>((ref) async {
  ref.watch(transactionsProvider);
  try {
    final res = await Supabase.instance.client.rpc('my_daily_transfer_status');
    final m = Map<String, dynamic>.from(res as Map);
    double n(dynamic v) => (v as num?)?.toDouble() ?? 0;
    return DailyLimitStatus(n(m['daily_limit']), n(m['used']), n(m['remaining']));
  } catch (_) {
    return null;
  }
});

/// "How much can I still send today" bar. Blue normally, amber when 30% or
/// less of the day's limit is left, red once it's reached.
class DailyLimitBar extends ConsumerWidget {
  const DailyLimitBar({super.key});

  String _naira(double v) {
    final s = v.round().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return '₦$b';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(dailyLimitProvider).value;
    if (s == null || s.limit <= 0) return const SizedBox.shrink();

    final pctLeft = s.remaining / s.limit * 100;
    final reached = s.remaining <= 0;
    final near = !reached && pctLeft <= 30;
    final color = reached ? AppColors.error : near ? AppColors.warning : AppColors.primaryBlue;
    final bg = reached ? AppColors.errorLight : near ? AppColors.warningLight : AppColors.white;
    final usedFrac = (1 - s.remaining / s.limit).clamp(0.0, 1.0);

    return GestureDetector(
      onTap: (reached || near) ? () => context.push(AppRoutes.profile) : null,
      child: Container(
        padding: const EdgeInsets.all(AppSizes.md),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppSizes.radiusLg),
          border: Border.all(color: reached || near ? color.withValues(alpha: 0.4) : AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Daily transfer limit', style: AppTextStyles.labelMedium),
                Text(
                  reached ? 'Limit reached' : '${_naira(s.remaining)} left of ${_naira(s.limit)}',
                  style: AppTextStyles.caption.copyWith(color: reached || near ? color : AppColors.greyText),
                ),
              ],
            ),
            const SizedBox(height: AppSizes.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: usedFrac,
                minHeight: 8,
                backgroundColor: AppColors.border,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
            if (reached || near) ...[
              const SizedBox(height: AppSizes.xs),
              Text(
                reached
                    ? "You've reached today's limit. It resets at midnight. Tap to raise your limit."
                    : "You're close to today's limit. Tap to raise your limit.",
                style: AppTextStyles.caption.copyWith(color: color),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
