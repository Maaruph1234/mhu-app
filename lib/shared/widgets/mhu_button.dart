import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_sizes.dart';
import '../../core/theme/text_styles.dart';

/// Button variants available in MHU
enum MhuButtonVariant { primary, secondary, outline, text }

/// MHU's reusable button component
/// WHY: Consistent button styling across all 20+ screens
/// without repeating ElevatedButton configuration everywhere
class MhuButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final MhuButtonVariant variant;
  final bool isLoading;
  final bool isFullWidth;
  final IconData? leadingIcon;
  final double? width;
  final double height;

  const MhuButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = MhuButtonVariant.primary,
    this.isLoading = false,
    this.isFullWidth = true,
    this.leadingIcon,
    this.width,
    this.height = AppSizes.buttonHeight,
  });

  @override
  Widget build(BuildContext context) {
    switch (variant) {
      case MhuButtonVariant.primary:
        return _buildPrimary();
      case MhuButtonVariant.secondary:
        return _buildSecondary();
      case MhuButtonVariant.outline:
        return _buildOutline();
      case MhuButtonVariant.text:
        return _buildText();
    }
  }

  Widget _buildPrimary() {
    return SizedBox(
      width: isFullWidth ? double.infinity : width,
      height: height,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryBlue,
          disabledBackgroundColor: AppColors.primaryBlue.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSizes.radiusMd),
          ),
          elevation: 0,
        ),
        child: _buildChild(AppColors.white),
      ),
    );
  }

  Widget _buildSecondary() {
    return SizedBox(
      width: isFullWidth ? double.infinity : width,
      height: height,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.lightBlue,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSizes.radiusMd),
          ),
          elevation: 0,
        ),
        child: _buildChild(AppColors.primaryBlue),
      ),
    );
  }

  Widget _buildOutline() {
    return SizedBox(
      width: isFullWidth ? double.infinity : width,
      height: height,
      child: OutlinedButton(
        onPressed: isLoading ? null : onPressed,
        style: OutlinedButton.styleFrom(
          side: const BorderSide(
            color: AppColors.primaryBlue,
            width: 1.5,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSizes.radiusMd),
          ),
        ),
        child: _buildChild(AppColors.primaryBlue),
      ),
    );
  }

  Widget _buildText() {
    return TextButton(
      onPressed: isLoading ? null : onPressed,
      child: _buildChild(AppColors.primaryBlue),
    );
  }

  /// Builds the inner content — handles loading spinner and icon
  Widget _buildChild(Color color) {
    if (isLoading) {
      return SizedBox(
        height: 20,
        width: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(color),
        ),
      );
    }

    if (leadingIcon != null) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(leadingIcon, color: color, size: AppSizes.iconSm),
          const SizedBox(width: AppSizes.sm),
          Text(
            label,
            style: AppTextStyles.buttonText.copyWith(color: color),
          ),
        ],
      );
    }

    return Text(
      label,
      style: AppTextStyles.buttonText.copyWith(color: color),
    );
  }
}