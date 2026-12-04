import 'package:crm_app/widgets/app_svg_back_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/services/one_click_trading_service.dart';
import 'package:get/get.dart';

import 'package:crm_app/services/language_service.dart';
class OneClickTradingDisclaimerScreen extends StatefulWidget {
  const OneClickTradingDisclaimerScreen({super.key});

  @override
  State<OneClickTradingDisclaimerScreen> createState() =>
      _OneClickTradingDisclaimerScreenState();
}

class _OneClickTradingDisclaimerScreenState
    extends State<OneClickTradingDisclaimerScreen> {
  bool _isAccepted = false;
  final OneClickTradingService _oneClickService =
      OneClickTradingService.instance;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        leading: AppSvgBackButton(
          onPressed: () => Get.back(closeOverlays: true),
          iconWidth: 30.w,
          iconHeight: 30.h,
        ),
        title: Text(
          TranslationUtils.tr('more_screen_one_click_trading'),
          style: AppTextStyles.heading.copyWith(
            fontSize: 18.sp,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        centerTitle: false,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Disclaimer Title
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 16.h),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  TranslationUtils.tr('one_click_trading_disclaimer_screen_disclaimer'),
                  style: AppTextStyles.heading.copyWith(
                    fontSize: 20.sp,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ),
            // Disclaimer Content
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 20.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      TranslationUtils.tr('one_click_trading_disclaimer_screen_by_clicking_i_accept_these_t'),
                      style: AppTextStyles.label.copyWith(
                        fontSize: 14.sp,
                        color: AppColors.textPrimary,
                        height: 1.5,
                      ),
                    ),
                    SizedBox(height: 16.h),
                    Text(
                      TranslationUtils.tr('one_click_trading_disclaimer_screen_one_click_trading_can_be_act'),
                      style: AppTextStyles.label.copyWith(
                        fontSize: 14.sp,
                        color: AppColors.textPrimary,
                        height: 1.5,
                      ),
                    ),
                    SizedBox(height: 16.h),
                    Text(
                      TranslationUtils.tr('one_click_trading_disclaimer_screen_order_submission_is_a_one_st'),
                      style: AppTextStyles.label.copyWith(
                        fontSize: 14.sp,
                        color: AppColors.textPrimary,
                        height: 1.5,
                      ),
                    ),
                    SizedBox(height: 16.h),
                    Text(
                      TranslationUtils.tr('one_click_trading_disclaimer_screen_there_will_be_no_subsequent'),
                      style: AppTextStyles.label.copyWith(
                        fontSize: 14.sp,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                        height: 1.5,
                      ),
                    ),
                    SizedBox(height: 16.h),
                    Text(
                      TranslationUtils.tr('one_click_trading_disclaimer_screen_you_agree_to_accept_all_risk'),
                      style: AppTextStyles.label.copyWith(
                        fontSize: 14.sp,
                        color: AppColors.textPrimary,
                        height: 1.5,
                      ),
                    ),
                    SizedBox(height: 24.h),
                  ],
                ),
              ),
            ),
            // Accept Checkbox
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 16.h),
              child: Row(
                children: [
                  Checkbox(
                    value: _isAccepted,
                    onChanged: (value) {
                      setState(() {
                        _isAccepted = value ?? false;
                      });
                    },
                    activeColor: AppColors.primary,
                    fillColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.selected)) {
                        return AppColors.primary;
                      }
                      return Colors.transparent;
                    }),
                    checkColor: AppColors.whiteColor,
                    side: BorderSide(color: AppColors.textGrey, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4.r),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _isAccepted = !_isAccepted;
                        });
                      },
                      child: Text(
                        TranslationUtils.tr('one_click_trading_disclaimer_screen_i_accept_these_terms_and_con'),
                        style: AppTextStyles.label.copyWith(
                          fontSize: 14.sp,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Buttons
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 16.h),
              child: Row(
                children: [
                  // CANCEL Button
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.surface,
                        foregroundColor: AppColors.textPrimary,
                        padding: EdgeInsets.symmetric(vertical: 14.h),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8.r),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        'CANCEL',
                        style: AppTextStyles.label.copyWith(
                          fontSize: 16.sp,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 12.w),
                  // OK Button
                  Expanded(
                    child: ElevatedButton(
                      onPressed:
                          _isAccepted
                              ? () async {
                                // Save preference
                                await _oneClickService
                                    .setOneClickTradingEnabled(true);
                                // Navigate back
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              }
                              : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            _isAccepted
                                ? AppColors.primary
                                : AppColors.border,
                        foregroundColor:
                            _isAccepted ? AppColors.whiteColor : AppColors.textGrey,
                        padding: EdgeInsets.symmetric(vertical: 14.h),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8.r),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        'OK',
                        style: AppTextStyles.label.copyWith(
                          fontSize: 16.sp,
                          color:
                              _isAccepted
                                  ? AppColors.whiteColor
                                  : AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: MediaQuery.of(context).padding.bottom),
          ],
        ),
      ),
    );
  }
}
