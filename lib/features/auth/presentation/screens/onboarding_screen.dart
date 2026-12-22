import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../widgets/onboarding_page.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<OnboardingPageData> _pages = const [
    OnboardingPageData(
      title: 'One App,\nMany Possibilities',
      subtitle: 'Send packages, pay bills,\nsend money and more.',
      imagePath: 'assets/images/onboarding-rider.jpg',
      plainImage: true,
      iconColor: AppColors.primaryBlue,
    ),
    OnboardingPageData(
      title: 'Fast & Secure\nDeliveries',
      subtitle:
          'Book a rider in seconds. Track your package live from pickup to delivery.',
      icon: Icons.delivery_dining_rounded,
      iconColor: AppColors.darkBlue,
    ),
    OnboardingPageData(
      title: 'Pay Bills &\nSend Money',
      subtitle:
          'Airtime, electricity, cable TV and instant money transfers — all in one place.',
      icon: Icons.account_balance_wallet_rounded,
      iconColor: AppColors.primaryBlue,
    ),
  ];

  void _onPageChanged(int index) {
    setState(() => _currentPage = index);
  }

  void _nextPage() {
    if (_currentPage < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    } else {
      context.go(AppRoutes.login);
    }
  }

  void _skip() => context.go(AppRoutes.login);

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLastPage = _currentPage == _pages.length - 1;
    // plainImage pages have a white background (not a dark full-bleed
    // photo), so they should use the same dark-text styling as icon pages,
    // not the white-text-on-dark-photo styling below.
    final isImagePage =
        _pages[_currentPage].imagePath != null && !_pages[_currentPage].plainImage;

    return Scaffold(
      backgroundColor: AppColors.white,
      body: Stack(
        children: [
          // ── Page content ───────────────────────────────────
          PageView.builder(
            controller: _pageController,
            onPageChanged: _onPageChanged,
            itemCount: _pages.length,
            itemBuilder: (context, index) {
              return OnboardingPageWidget(data: _pages[index]);
            },
          ),

          // ── Skip button top right ──────────────────────────
          Positioned(
            top: 50,
            right: AppSizes.md,
            child: SafeArea(
              child: TextButton(
                onPressed: _skip,
                child: Text(
                  'Skip',
                  style: AppTextStyles.labelMedium.copyWith(
                    color: isImagePage
                        ? AppColors.white
                        : AppColors.greyText,
                    shadows: isImagePage
                        ? [
                            Shadow(
                              color: Colors.black.withOpacity(0.5),
                              blurRadius: 4,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            ),
          ),

          // ── Bottom: dots + button ──────────────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                AppSizes.pagePadding,
                AppSizes.lg,
                AppSizes.pagePadding,
                AppSizes.xl,
              ),
              decoration: BoxDecoration(
                color: isImagePage
                    ? Colors.transparent
                    : AppColors.white,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Page indicator dots
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      _pages.length,
                      (index) => _PageDot(
                        isActive: index == _currentPage,
                        isOnImage: isImagePage,
                      ),
                    ),
                  ),

                  const SizedBox(height: AppSizes.lg),

                  // Next / Get Started button
                  MhuButton(
                    label: isLastPage ? AppStrings.getStarted : 'Next',
                    onPressed: _nextPage,
                  ),

                  const SizedBox(height: AppSizes.md),

                  // Already have account
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        AppStrings.alreadyHaveAccount,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: isImagePage
                              ? AppColors.white
                              : AppColors.greyText,
                        ),
                      ),
                      TextButton(
                        onPressed: _skip,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSizes.xs,
                          ),
                        ),
                        child: Text(
                          AppStrings.login,
                          style: AppTextStyles.labelMedium.copyWith(
                            color: isImagePage
                                ? AppColors.white
                                : AppColors.primaryBlue,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PageDot extends StatelessWidget {
  final bool isActive;
  final bool isOnImage;

  const _PageDot({required this.isActive, required this.isOnImage});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.symmetric(horizontal: 4),
      width: isActive ? 24 : 8,
      height: 8,
      decoration: BoxDecoration(
        color: isActive
            ? (isOnImage ? AppColors.white : AppColors.primaryBlue)
            : (isOnImage
                ? AppColors.white.withOpacity(0.5)
                : AppColors.border),
        borderRadius: BorderRadius.circular(AppSizes.radiusRound),
      ),
    );
  }
}
