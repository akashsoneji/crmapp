import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:get/get.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/routes/app_pages.dart';
import 'package:crm_app/controllers/more/more_controller.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/services/app_settings_service.dart';
import 'package:crm_app/widgets/mobile_verification_sheet.dart';

class KycIntroScreen extends StatelessWidget {
  final StageCompletion? stageCompletion;

  const KycIntroScreen({Key? key, this.stageCompletion}) : super(key: key);

  int _calculateCompletion() {
    if (stageCompletion == null) return 0;

    int completion = 0;

    // Step 1: Check mobile verification
    if (stageCompletion!.mobileVerified == true) {
      completion += 20;
    }

    // Step 2: Check email verification
    if (stageCompletion!.emailVerified == true) {
      completion += 20;
    }

    // Step 3: Check personal details
    if (stageCompletion!.personalDetails == true) {
      completion += 20;
    }

    // Step 4: Check identity verification
    if (stageCompletion!.identityVerified == true) {
      completion += 20;
    }

    // Step 5: Check address proof verification
    if (stageCompletion!.addressProofVerified == true) {
      completion += 20;
    }

    return completion;
  }

  @override
  Widget build(BuildContext context) {
    final languageService = Get.find<LanguageService>();
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      appBar: AppBar(
        centerTitle: true,
        shape: Border(bottom: BorderSide(color: AppColors.textGrey)),
        scrolledUnderElevation: 0.0,
        backgroundColor: AppColors.backgroundLight,
        leading: IconButton(
          color: AppColors.backgroundLight,
          onPressed: () => Get.back(closeOverlays: true),
          icon: SvgPicture.asset(
            "assets/svg/trade/arro_back.svg",
            colorFilter: ColorFilter.mode(AppColors.textPrimary, BlendMode.srcIn),
          ),
        ),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 24.w),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: 24.h),

                    // Header Section
                    Center(
                      child: Column(
                        children: [
                          Text(
                            TranslationUtils.tr('verify_your_account'),
                            style: AppTextStyles.black24600h1_42,
                          ),
                          SizedBox(height: 8.h),
                          Text(
                            TranslationUtils.tr('kyc_intro_screen_to_open_your_trading_account_we'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w400,
                              color: AppColors.icongrey,
                              height: 1.36,
                            ),
                          ),
                        ],
                      ),
                    ),

                    SizedBox(height: 24.h),

                    // Step 1 Card - Personal Details
                    _buildStepCard(
                      stepNumber: 1,
                      title: languageService.tr('kyc_intro_personal_details'),
                      status:
                          stageCompletion?.mobileVerified == true &&
                                  stageCompletion?.emailVerified == true &&
                                  stageCompletion?.personalDetails == true
                              ? TranslationUtils.tr('transaction_history_completed')
                              : TranslationUtils.tr('kyc_intro_screen_incomplete'),
                      backgroundColor:
                          stageCompletion?.mobileVerified == true &&
                                  stageCompletion?.emailVerified == true &&
                                  stageCompletion?.personalDetails == true
                              ? AppColors.successBg
                              : AppColors.primary.withOpacity(
                                0.1,
                              ), // Light purple
                      iconColor:
                          stageCompletion?.mobileVerified == true &&
                                  stageCompletion?.emailVerified == true &&
                                  stageCompletion?.personalDetails == true
                              ? AppColors.green
                              : AppColors.primary,
                      textColor:
                          stageCompletion?.mobileVerified == true &&
                                  stageCompletion?.emailVerified == true &&
                                  stageCompletion?.personalDetails == true
                              ? AppColors.green
                              : AppColors.primary,
                      features: [
                        TranslationUtils.tr('kyc_intro_screen_deposit_up_to_2000'),
                        TranslationUtils.tr('kyc_intro_screen_limited_deposit_methods'),
                        TranslationUtils.tr('kyc_intro_screen_live_demo_trading'),
                      ],
                      isActive:
                          stageCompletion?.mobileVerified == true &&
                                  stageCompletion?.emailVerified == true &&
                                  stageCompletion?.personalDetails == true
                              ? false
                              : true,
                    ),

                    SizedBox(height: 24.h),

                    // Step 2 Card - ID Verification
                    _buildStepCard(
                      stepNumber: 2,
                      title: languageService.tr('kyc_intro_id_verification'),
                      status:
                          stageCompletion?.identityVerified == true &&
                                  stageCompletion?.addressProofVerified == true
                              ? TranslationUtils.tr('transaction_history_completed')
                              : TranslationUtils.tr('kyc_intro_screen_incomplete'),
                      backgroundColor:
                          stageCompletion?.identityVerified == true &&
                                  stageCompletion?.addressProofVerified == true
                              ? AppColors.successBg
                              : (stageCompletion?.mobileVerified == true &&
                                  stageCompletion?.emailVerified == true &&
                                  stageCompletion?.personalDetails == true)
                              ? AppColors.primary.withAlpha(20)
                              : AppColors.whiteColor,
                      iconColor:
                          stageCompletion?.identityVerified == true &&
                                  stageCompletion?.addressProofVerified == true
                              ? AppColors.green
                              : AppColors.textGrey!,
                      textColor:
                          stageCompletion?.identityVerified == true &&
                                  stageCompletion?.addressProofVerified == true
                              ? AppColors.green
                              : (stageCompletion?.mobileVerified == true &&
                                  stageCompletion?.emailVerified == true &&
                                  stageCompletion?.personalDetails == true)
                              ? AppColors.primary.withAlpha(1000)
                              : AppColors.textGrey!,
                      features: [
                        TranslationUtils.tr('kyc_intro_screen_unlimited_deposits'),
                        TranslationUtils.tr('kyc_intro_screen_global_local_payments'),
                        TranslationUtils.tr('transaction_history_withdrawals'),
                      ],
                      isActive: stageCompletion?.identityVerified == true,
                    ),

                    SizedBox(height: 24.h),

                    // Step 3 Card - Address Verification
                    _buildStepCard(
                      stepNumber: 3,
                      title: languageService.tr(
                        'kyc_intro_address_verification',
                      ),
                      status:
                          stageCompletion?.addressProofVerified == true
                              ? TranslationUtils.tr('transaction_history_completed')
                              : stageCompletion?.identityVerified == true
                              ? TranslationUtils.tr('ibm_available')
                              : TranslationUtils.tr('kyc_intro_screen_locked'),
                      textColor:
                          stageCompletion?.addressProofVerified == true
                              ? AppColors.green
                              : stageCompletion?.identityVerified == true
                              ? AppColors.primary
                              : AppColors.textGrey!,
                      backgroundColor:
                          stageCompletion?.addressProofVerified == true
                              ? AppColors.successBg
                              : stageCompletion?.identityVerified == true
                              ? AppColors.cardBackGround
                              : AppColors.whiteColor,
                      iconColor:
                          stageCompletion?.addressProofVerified == true
                              ? AppColors.green
                              : stageCompletion?.identityVerified == true
                              ? AppColors.primary
                              : AppColors.textGrey!,
                      features: [
                        TranslationUtils.tr('kyc_intro_screen_unlimited_deposits'),
                        TranslationUtils.tr('kyc_intro_screen_global_local_payments'),
                        TranslationUtils.tr('transaction_history_withdrawals'),
                      ],
                      isActive: stageCompletion?.identityVerified == true,
                    ),

                    SizedBox(height: 90.h),
                  ],
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(height: 80.h, color: AppColors.whiteColor),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 24.h),
                child: ElevatedButton(
                  onPressed: () {
                    if (stageCompletion?.mobileVerified != true ||
                        stageCompletion?.emailVerified != true ||
                        stageCompletion?.personalDetails == false) {
                      Get.toNamed(AppPages.KYC_DETAILS);
                    } else if (stageCompletion?.identityVerified == false ||
                        stageCompletion?.addressProofVerified == false) {
                      _openKycDocs();
                    } else {
                      Get.toNamed(
                        AppPages.KYC_BANK,
                        arguments: {
                          'screen_name': 'Add Withdrawal Method',
                          'isFromKYC': true,
                        },
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.whiteColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    padding: EdgeInsets.zero,
                    elevation: 0,
                  ),
                  child: Text(
                    TranslationUtils.tr('kyc_intro_screen_start_verification'),
                    style: TextStyle(
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w600,
                      color: AppColors.whiteColor,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// `otp_policy.kyc_require_mobile_verified`: documents are only accepted
  /// once the mobile number is verified.
  Future<void> _openKycDocs() async {
    final mustVerifyMobile = Get.isRegistered<AppSettingsService>() &&
        Get.find<AppSettingsService>().kycRequiresMobileVerified;
    if (mustVerifyMobile && !await ensureMobileVerified()) return;
    Get.toNamed(AppPages.KYC_DOCS);
  }

  Widget _buildStepCard({
    required int stepNumber,
    required String title,
    required String status,
    required Color backgroundColor,
    required Color iconColor,
    required Color textColor,
    required List<String> features,
    required bool isActive,
  }) {
    return GestureDetector(
      onTap: () {
        if (stageCompletion?.mobileVerified == null ||
            stageCompletion?.emailVerified == null ||
            stageCompletion?.personalDetails == false) {
          Get.toNamed(AppPages.KYC_DETAILS);
        } else if (stageCompletion?.identityVerified == false ||
            stageCompletion?.addressProofVerified == false) {
          _openKycDocs();
        } else {
          Get.toNamed(
            AppPages.KYC_BANK,
            arguments: {
              'screen_name': 'Add Withdrawal Method',
              'isFromKYC': true,
            },
          );
        }
      },
      child: Container(
        padding: EdgeInsets.all(20.w),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(16),
          border:
              isActive
                  ? Border.all(color: AppColors.primary, width: 1)
                  : Border.all(color: AppColors.border, width: 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SvgPicture.asset(
              stepNumber == 1
                  ? "assets/svg/kyc/profile-circle.svg"
                  : "assets/svg/kyc/personalcard.svg",
              height: 24.h,
              width: 24.w,
              color: AppColors.primary,
            ),
            SizedBox(width: 10.w),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header row with title + status on right
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Icon with white outline
                      // SizedBox(width: 16.w),
                      // Title
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              TranslationUtils.trArgs('kyc_intro_screen_step', {'step_number': '$stepNumber'}),
                              style: AppTextStyles.black16600,
                            ),
                            Text('$title', style: AppTextStyles.black16600),
                          ],
                        ),
                      ),
                      // Status on the right
                      Text(
                        status,
                        style: TextStyle(
                          fontSize: 14.sp,
                          color: textColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 20.h),
                  // Features list
                  ...features.map(
                    (feature) => Padding(
                      padding: EdgeInsets.only(bottom: 8.h),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SvgPicture.asset(
                            'assets/svg/kyc/tick-circle.svg',
                            height: 16.h,
                            width: 16.w,
                            color: AppColors.icongrey,
                          ),
                          SizedBox(width: 12.w),
                          Expanded(
                            child: Text(
                              feature,
                              style: AppTextStyles.black11400.copyWith(
                                height: 1.29,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
