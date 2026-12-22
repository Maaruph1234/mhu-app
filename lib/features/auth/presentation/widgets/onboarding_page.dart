import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';

class OnboardingPageData {
  final String title;
  final String subtitle;
  final IconData? icon;
  final Color iconColor;
  final String? imagePath;
  // When true, the image is shown uncropped (BoxFit.contain, no dark
  // gradient/title overlay) -- used for images that already carry their own
  // branding/text baked in, where cropping or an overlay would hide part of
  // it or duplicate the text.
  final bool plainImage;

  const OnboardingPageData({
    required this.title,
    required this.subtitle,
    this.icon,
    required this.iconColor,
    this.imagePath,
    this.plainImage = false,
  });
}

class OnboardingPageWidget extends StatelessWidget {
  final OnboardingPageData data;

  const OnboardingPageWidget({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    if (data.imagePath != null && data.plainImage) {
      // ── Full screen image, uncropped, no overlay ────────────
      // The image already carries its own text/branding, so nothing extra
      // is drawn on top -- fit: contain guarantees nothing gets cropped.
      return Container(
        color: AppColors.white,
        child: Center(
          child: Image.asset(
            data.imagePath!,
            fit: BoxFit.contain,
            width: size.width,
            height: size.height,
          ),
        ),
      );
    }

    if (data.imagePath != null) {
      // ── Full screen image page ─────────────────────────────
      return Stack(
        fit: StackFit.expand,
        children: [
          // Full screen image
          Image.asset(
            data.imagePath!,
            fit: BoxFit.cover,
            width: size.width,
            height: size.height,
          ),

          // Dark gradient overlay so text is readable
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withOpacity(0.10),
                  Colors.black.withOpacity(0.30),
                  Colors.black.withOpacity(0.75),
                ],
                stops: const [0.0, 0.5, 1.0],
              ),
            ),
          ),

          // Text at the bottom
          Positioned(
            bottom: 140,
            left: AppSizes.xl,
            right: AppSizes.xl,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  data.title,
                  style: AppTextStyles.h1.copyWith(
                    fontSize: 28,
                    height: 1.2,
                    color: AppColors.white,
                    shadows: [
                      Shadow(
                        color: Colors.black.withOpacity(0.5),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSizes.md),
                Text(
                  data.subtitle,
                  style: AppTextStyles.bodyLarge.copyWith(
                    color: AppColors.white.withOpacity(0.95),
                    height: 1.6,
                    shadows: [
                      Shadow(
                        color: Colors.black.withOpacity(0.5),
                        blurRadius: 6,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      );
    }

    // ── Regular icon page ────────────────────────────────────
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSizes.xl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 220,
            height: 220,
            decoration: BoxDecoration(
              color: AppColors.lightBlue,
              borderRadius: BorderRadius.circular(AppSizes.radiusXl),
            ),
            child: Icon(
              data.icon,
              size: 100,
              color: data.iconColor,
            ),
          ),
          const SizedBox(height: AppSizes.xxl),
          Text(
            data.title,
            style: AppTextStyles.h1.copyWith(
              fontSize: 28,
              height: 1.2,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSizes.md),
          Text(
            data.subtitle,
            style: AppTextStyles.bodyLarge.copyWith(
              color: AppColors.greyText,
              height: 1.6,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
