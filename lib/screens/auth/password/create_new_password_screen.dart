import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/utils/trl_helper.dart';
import '../../../controllers/auth_controller.dart';
import '../../../widgets/common_loading_widget.dart';
import '../../../services/language_service.dart';

class CreateNewPasswordScreen extends StatefulWidget {
  const CreateNewPasswordScreen({super.key});

  @override
  State<CreateNewPasswordScreen> createState() =>
      _CreateNewPasswordScreenState();
}

class _CreateNewPasswordScreenState extends State<CreateNewPasswordScreen> {
  final AuthController authController = Get.find<AuthController>();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  String email = '';
  String otp = '';
  bool obscurePassword = true;
  bool obscureConfirmPassword = true;

  @override
  void initState() {
    super.initState();
    // Get data from arguments
    final args = Get.arguments as Map<String, dynamic>? ?? {};
    email = args['email'] ?? '';
    otp = args['otp'] ?? '';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: AppColors.backgroundLight,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 40.h,
                  width: 40.w,
                  decoration: BoxDecoration(
                    color: AppColors.whiteColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.arrow_back_ios, color: AppColors.textPrimary),
                    iconSize: 17.h,
                    padding: EdgeInsets.only(left: 5.w),
                  ),
                ),
                SizedBox(height: 24.h),
                 Text(
                  TranslationUtils.tr('create_password_title'),
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                 Text(
                  TranslationUtils.tr('create_new_password_screen_your_new_password_must_be_different'),
                  style: TextStyle(fontSize: 16),
                  textAlign: TextAlign.start,
                ),
                const SizedBox(height: 40),
                RTLHelper.rtlTextField(
                  controller: passwordController,
                  labelText: TranslationUtils.tr('create_password_new'),
                  hintText: TranslationUtils.tr('dashboard_screen_enter_new_password'),
                  obscureText: obscurePassword,
                  suffixIcon: IconButton(
                    icon: Icon(
                      obscurePassword ? Icons.visibility : Icons.visibility_off,
                    ),
                    onPressed: () {
                      setState(() {
                        obscurePassword = !obscurePassword;
                      });
                    },
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return TranslationUtils.tr('validation_password_required');
                    }
                    if (value.length < 8) {
                      return TranslationUtils.tr('create_new_password_screen_password_must_be_at_least_8');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                RTLHelper.rtlTextField(
                  controller: confirmPasswordController,
                  labelText: TranslationUtils.tr('register_confirm_password'),
                  hintText: TranslationUtils.tr('dashboard_screen_confirm_new_password'),
                  obscureText: obscureConfirmPassword,
                  suffixIcon: IconButton(
                    icon: Icon(
                      obscureConfirmPassword
                          ? Icons.visibility
                          : Icons.visibility_off,
                    ),
                    onPressed: () {
                      setState(() {
                        obscureConfirmPassword = !obscureConfirmPassword;
                      });
                    },
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return TranslationUtils.tr('change_password_screen_please_confirm_your_password');
                    }
                    if (value != passwordController.text) {
                      return TranslationUtils.tr('validation_password_mismatch');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 40),
                Obx(() {
                  final isLoading = authController.isLoading;
                  return SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isLoading ? null : _handleResetPassword,
                      child:
                          isLoading
                              ? ButtonLoadingWidget(
                                size: 20.0,
                                color: AppColors.whiteColor,
                              )
                              : Text(
                                Get.find<LanguageService>().tr(
                                  'create_password_reset_password',
                                ),
                              ),
                    ),
                  );
                }),
                SizedBox(height: 24.h),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _handleResetPassword() {
    if (_formKey.currentState!.validate()) {
      authController.resetPasswordWithOTP(
        email: email,
        otp: otp,
        password: passwordController.text.trim(),
        passwordConfirmation: confirmPasswordController.text.trim(),
      );
    }
  }
}
