import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  static const Color primaryBlue = Color(0xFF0D6EFD);
  static const Color darkBlue = Color(0xFF0047AB);
  static const Color lightBlue = Color(0xFFEAF2FF);
  static const Color background = Color(0xFFF7F9FC);
  static const Color white = Color(0xFFFFFFFF);
  static const Color cardBackground = Color(0xFFFFFFFF);
  static const Color darkText = Color(0xFF1F2937);
  static const Color greyText = Color(0xFF6B7280);
  static const Color lightText = Color(0xFF9CA3AF);
  static const Color success = Color(0xFF10B981);
  static const Color successLight = Color(0xFFD1FAE5);
  static const Color warning = Color(0xFFF59E0B);
    static const Color warningLight = Color(0xFFFEF3C7);

  static const Color error = Color(0xFFB45309);
  static const Color errorLight = Color(0xFFFFF4E0);
  static const Color border = Color(0xFFE5E7EB);
  static const Color divider = Color(0xFFF3F4F6);

  // MHU logo colors (sampled from assets/images/logo.png: the red/blue/green
  // arcs wrapping the globe) -- used for the soft top-of-screen glow on the
  // 5 main tab screens (see MhuTopGlow).
  static const Color brandBlue = primaryBlue;
  static const Color brandGreen = Color(0xFF3FAF1F);
  static const Color brandRed = Color(0xFFE21B1B);

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primaryBlue, darkBlue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient walletCardGradient = LinearGradient(
    colors: [Color(0xFF0D6EFD), Color(0xFF0047AB)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}