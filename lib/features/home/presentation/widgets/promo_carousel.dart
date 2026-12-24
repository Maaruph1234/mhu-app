import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';

/// Swipeable promo banners on the home screen (auto-advances every 4s).
/// [onTap] receives the banner index so the screen decides what each does.
class PromoCarousel extends StatefulWidget {
  final void Function(int index) onTap;
  const PromoCarousel({super.key, required this.onTap});

  static const banners = [
    'assets/images/promo_2.jpg',
    'assets/images/promo_3.jpg',
  ];

  @override
  State<PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends State<PromoCarousel> {
  final _controller = PageController(viewportFraction: 0.78);
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!_controller.hasClients) return;
      final next = (_page + 1) % PromoCarousel.banners.length;
      _controller.animateToPage(next, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, c) => SizedBox(
            // Each banner is ~78% of the width and keeps the 3:1 shape, so
            // the strip stays short and the next banner peeks in.
            height: c.maxWidth * 0.78 * 682 / 2048,
            child: PageView.builder(
              controller: _controller,
              padEnds: false,
              itemCount: PromoCarousel.banners.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => widget.onTap(i),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    child: Image.asset(PromoCarousel.banners[i], fit: BoxFit.cover, cacheWidth: 1000),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(PromoCarousel.banners.length, (i) {
            final active = i == _page;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: active ? 14 : 5,
              height: 5,
              decoration: BoxDecoration(
                color: active ? AppColors.primaryBlue : AppColors.border,
                borderRadius: BorderRadius.circular(3),
              ),
            );
          }),
        ),
      ],
    );
  }
}
