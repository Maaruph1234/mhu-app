import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

/// Soft, brand-colored ambient glow across the very top of a screen --
/// three overlapping radial blobs (blue/green/red, MHU's logo colors) that
/// fade to transparent, sitting behind the status bar. Same idea as the
/// pastel gradient wash at the top of apps like Canva, but recolored to
/// match the MHU logo instead of a generic purple/blue.
///
/// Usage: put this as the FIRST child of a Stack, with the screen's normal
/// content (SafeArea/CustomScrollView/etc.) as later children on top of it.
/// It paints on transparent, so it blends into whatever `backgroundColor`
/// the Scaffold already has -- no other screen changes needed besides
/// wrapping `body` in a Stack.
class MhuTopGlow extends StatelessWidget {
  final double height;

  const MhuTopGlow({super.key, this.height = 240});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: ClipRect(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              _blob(alignment: const Alignment(-1.3, -1.3), color: AppColors.brandBlue, size: 300),
              _blob(alignment: const Alignment(0.05, -1.5), color: AppColors.brandGreen, size: 260),
              _blob(alignment: const Alignment(1.3, -1.2), color: AppColors.brandRed, size: 300),
            ],
          ),
        ),
      ),
    );
  }

  Widget _blob({required Alignment alignment, required Color color, required double size}) {
    return Align(
      alignment: alignment,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withOpacity(0.38), color.withOpacity(0.0)],
            stops: const [0.0, 1.0],
          ),
        ),
      ),
    );
  }
}
