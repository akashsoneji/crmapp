import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/utils/svg_color_helper.dart';
import 'package:crm_app/controllers/auth_controller.dart';
import 'package:crm_app/services/language_service.dart';
import '../../../flavor_config.dart';
import '../../../routes/app_pages.dart';

class AccountCreatedScreen extends StatelessWidget {
  AccountCreatedScreen({super.key});
  final AuthController authController = Get.find<AuthController>();
  final LanguageService languageService = Get.find<LanguageService>();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 24.w),
                child: Column(
                  children: [
                    SizedBox(height: 40.h),
                    _buildSuccessIcon(),
                    SizedBox(height: 24.h),
                    _buildWelcomeMessage(),
                    // SizedBox(height: 32.h),
                    // _buildAccountDetails(),
                    SizedBox(height: 32.h),
                    _buildCallToAction(context),
                    SizedBox(height: 24.h),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 16.h),
      child: Row(
        children: [
          // Back button container
          Container(height: 40.h, width: 40.w),

          SizedBox(width: 16.w),

          // Progress bar row
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _progressBar(active: true),
                SizedBox(width: 8.w),
                _progressBar(active: true),
                SizedBox(width: 8.w),
                _progressBar(active: true),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _progressBar({bool active = false}) {
    return Container(
      width: 60.w,
      height: 4.h,
      decoration: BoxDecoration(
        color: active ? AppColors.primary : AppColors.border,
        // borderRadius: BorderRadius.circular(2),
      ),
    );
  }

  Widget _buildSuccessIcon() {
    return FutureBuilder<Widget>(
      future: SvgColorHelper.loadSvgWithTwoColors(
        assetPath: 'assets/svg/welcom_withstr_icon.svg',
        targetColor1: AppColors.primary,
        targetColor2: AppColors.textPrimary,
        colorToReplace1: '#5F259E',
        colorToReplace2: '#3D126C',

        height: 130.h,
        width: 130.w,
      ),
      builder: (context, snapshot) {
        if (snapshot.hasData) return snapshot.data!;
        return SizedBox(height: 130.h, width: 130.w);
      },
    );

    // return Center(
    //   child: SvgPicture.asset(
    //     'assets/svg/welcom_withstr_icon.svg',
    //     height: 130.h,
    //     width: 130.w,
    //     semanticsLabel: 'app Logo',
    //     // color: AppColors.primary,
    //   ),
    // );
  }

  Widget _buildWelcomeMessage() {
    return Column(
      children: [
        Text(
          // "${languageService.tr("onboarding_welcome")} ${FlavorConfig.appNameDisplay}",
          TranslationUtils.trArgs('account_created_screen_welcome_to', {'app_name_display': '${FlavorConfig.appNameDisplay}'}),
          style: AppTextStyles.heading.copyWith(
            fontSize: 28.sp,
            fontWeight: FontWeight.w700,
          ),
          textAlign: TextAlign.center,
        ),
        SizedBox(height: 12.h),
        Text(
          languageService.tr("onboarding_slide3_subtitle"),

          style: TextStyle(
            fontSize: 16.sp,
            color: AppColors.textGrey,
            height: 1.4,
          ),
          textAlign: TextAlign.center,
        ),
        // SizedBox(height: 8.h),
        // Text(
        //   languageService.tr("onboarding_slide3_subtitle2"),

        //   style: TextStyle(
        //     fontSize: 16.sp,
        //     color: AppColors.textGrey,
        //     height: 1.4,
        //   ),
        //   textAlign: TextAlign.center,
        // ),
      ],
    );
  }

  Widget _buildCallToAction(BuildContext context) {
    return Column(
      children: [
        Text(
          languageService.tr("common_to_start_trading"),
          style: TextStyle(
            fontSize: 16.sp,
            color: AppColors.textGrey,
            fontWeight: FontWeight.w500,
          ),
        ),
        SizedBox(height: 20.h),
        SizedBox(
          height: 46.h,
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () {
              // Navigate to ChooseAccountScreen
              Get.toNamed(
                AppPages.CHOOSE_ACCOUNT,
                arguments: {'from': 'account_created'},
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              // padding: EdgeInsets.symmetric(vertical: 16.h),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
            ),
            child: Text(TranslationUtils.tr('account_created_screen_create_trading_account'), style: AppTextStyles.button),
          ),
        ),
        SizedBox(height: 12.h),
        SizedBox(
          height: 46.h,
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () {
              // Navigate to trading screen
              Navigator.pushNamedAndRemoveUntil(
                context,
                '/trading',
                (route) => false,
              );
            },
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: AppColors.primary),
              // padding: EdgeInsets.symmetric(vertical: 16.h),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              languageService.tr("common_skip_for_now"),
              style: AppTextStyles.button.copyWith(color: AppColors.primary),
            ),
          ),
        ),
      ],
    );
  }
}
