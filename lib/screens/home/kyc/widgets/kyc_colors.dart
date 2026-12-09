import 'package:crm_app/constants/color.dart';
import 'package:flutter/material.dart';

/// KYC colours, taken from the flavor's [AppColors]. Status colours
/// (green/yellow/red) are read from [AppColors] directly.
class KycColors {
  // The context is kept so the wizard code matches white_label's API.
  KycColors.of(BuildContext context);

  Color get primary => AppColors.primary;

  Color get onPrimary =>
      primary.computeLuminance() > 0.5
          ? AppColors.pureBlack
          : AppColors.pureWhite;

  Color get textPrimary => AppColors.textPrimary;

  Color get textSecondary => AppColors.textSecondary;

  Color get textGrey => AppColors.textGrey;

  Color get icongrey => AppColors.icongrey;

  Color get border => AppColors.border;

  Color get card => AppColors.card;

  Color get scaffold => AppColors.background;

  Color get surface => AppColors.surface;

  Color get textFieldBg => AppColors.textFieldBg;

  Color get shadow => AppColors.shadow;
}
