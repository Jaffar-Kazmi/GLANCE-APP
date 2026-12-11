import 'package:flutter/material.dart';

/// Brand colors taken from the GLANCE logo (slate blue).
class AppColors {
  AppColors._();

  // Brand
  static const Color primary = Color(0xFF445D71); // exact logo color
  static const Color primaryMid = Color(0xFF2D4660);
  static const Color primaryDeep = Color(0xFF1E3248);

  // Backgrounds
  static const Color mist = Color(0xFFF3F7FA);
  static const Color fieldFill = Color(0xFFF7FAFC);
  static const Color surface = Colors.white;

  // Text
  static const Color textPrimary = Color(0xFF1B2B3C);
  static const Color textSecondary = Color(0xFF66788A);
  static const Color textHint = Color(0xFF9AA9B7);

  // Lines
  static const Color border = Color(0xFFD9E3EB);
  static const Color borderStrong = Color(0xFFB3C2CF);

  // Status
  static const Color error = Color(0xFFC8453F);

  // Risk levels (used later on the results screen)
  static const Color riskLow = Color(0xFF2E9E6B);
  static const Color riskModerate = Color(0xFFE0A100);
  static const Color riskHigh = Color(0xFFC8453F);

  static const LinearGradient headerGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [primaryDeep, primaryMid],
  );

  static const LinearGradient buttonGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF4F6A80), primaryMid],
  );
}
