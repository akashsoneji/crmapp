import 'package:crm_app/constants/color.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/chart_controller.dart';
import '../controllers/app_notification_controller.dart';

import 'package:crm_app/services/language_service.dart';
class SoundTestWidget extends StatelessWidget {
  const SoundTestWidget({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title:  Text(TranslationUtils.tr('sound_test_widget_sound_test')),
        backgroundColor: AppColors.blue,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
             Text(
              TranslationUtils.tr('sound_test_widget_test_audio_playback'),
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 30),

            // Test No Money Sound Button
            ElevatedButton(
              onPressed: () async {
                try {
                  final controller = Get.put(ChartController());
                  await controller.testNoMoneySound();

                  // Show success message
                  if (Get.isRegistered<AppNotificationController>()) {
                    Get.find<AppNotificationController>().showSuccess(
                      message: TranslationUtils.tr('sound_test_widget_no_money_sound_test_completed'),
                    );
                  }
                } catch (e) {
                  // Show error message
                  if (Get.isRegistered<AppNotificationController>()) {
                    Get.find<AppNotificationController>().showError(
                      message: TranslationUtils.trArgs('edit_subscription_sheet_error', {'e': '$e'}),
                    );
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                padding: const EdgeInsets.symmetric(
                  horizontal: 30,
                  vertical: 15,
                ),
              ),
              child:   Text(
                TranslationUtils.tr('sound_test_widget_test_no_money_sound'),
                style: TextStyle(fontSize: 18, color: AppColors.whiteColor),
              ),
            ),

            const SizedBox(height: 20),

            // Instructions
             Card(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      TranslationUtils.tr('sound_test_widget_instructions'),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(TranslationUtils.tr('sound_test_widget_1_make_sure_your_device_volume')),
                    Text(TranslationUtils.tr('sound_test_widget_2_click_the_button_above_to')),
                    Text(TranslationUtils.tr('sound_test_widget_3_check_the_console_logs_for')),
                    Text(
                      TranslationUtils.tr('sound_test_widget_4_the_sound_should_play_when'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
