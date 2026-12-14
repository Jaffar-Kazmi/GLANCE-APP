import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/theme/app_colors.dart';

extension RiskUi on RiskLevel {
  String get label => switch (this) {
        RiskLevel.low => 'Low risk',
        RiskLevel.moderate => 'Moderate risk',
        RiskLevel.high => 'High risk',
      };

  Color get color => switch (this) {
        RiskLevel.low => AppColors.riskLow,
        RiskLevel.moderate => AppColors.riskModerate,
        RiskLevel.high => AppColors.riskHigh,
      };

  String get recommendation => switch (this) {
        RiskLevel.low => 'Standard routine monitoring recommended',
        RiskLevel.moderate => 'Secondary clinical review and follow-up evaluation suggested',
        RiskLevel.high => 'Immediate specialist referral and definitive diagnostic testing recommended',
      };
}
