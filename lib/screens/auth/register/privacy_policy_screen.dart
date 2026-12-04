import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/services/language_service.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.whiteColor,
      appBar: AppBar(
        title: Text(Get.find<LanguageService>().tr('privacy_policy_title')),
        backgroundColor: AppColors.whiteColor,
      ),
      body:  Padding(
        padding: EdgeInsets.all(24.0),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                TranslationUtils.tr('privacy_policy_title'),
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 16),
              Text(
                TranslationUtils.tr('privacy_policy_screen_this_is_a_placeholder_for_the'),
                style: TextStyle(fontSize: 16),
              ),
              // Add more privacy policy content here
            ],
          ),
        ),
      ),
    );
  }
}
