import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';

class QuickActions extends StatelessWidget {
  final Function(String) onActionTap;

  const QuickActions({super.key, required this.onActionTap});

  @override
  Widget build(BuildContext context) {
    final actions = [
      _ActionItem(
        icon: Icons.swap_horiz_rounded,
        label: 'Transfer',
        color: const Color(0xFF3B82F6),
      ),
      _ActionItem(
        icon: Icons.phone_android_rounded,
        label: 'Airtime',
        color: const Color(0xFF8B5CF6),
      ),
      _ActionItem(
        icon: Icons.wifi_rounded,
        label: 'Data',
        color: const Color(0xFF06B6D4),
      ),
      _ActionItem(
        icon: Icons.flash_on_rounded,
        label: 'Electricity',
        color: const Color(0xFFF59E0B),
      ),
      _ActionItem(
        icon: Icons.tv_rounded,
        label: 'Cable TV',
        color: const Color(0xFFEF4444),
      ),
      _ActionItem(
        icon: Icons.grid_view_rounded,
        label: 'More',
        color: AppColors.greyText,
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        childAspectRatio: 0.85,
        crossAxisSpacing: AppSizes.sm,
        mainAxisSpacing: AppSizes.sm,
      ),
      itemCount: actions.length,
      itemBuilder: (context, index) {
        final action = actions[index];
        return GestureDetector(
          onTap: () => onActionTap(action.label),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: action.color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                ),
                child: Icon(
                  action.icon,
                  color: action.color,
                  size: AppSizes.iconMd,
                ),
              ),
              const SizedBox(height: AppSizes.xs),
              Text(
                action.label,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.darkText,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ActionItem {
  final IconData icon;
  final String label;
  final Color color;

  _ActionItem({
    required this.icon,
    required this.label,
    required this.color,
  });
}