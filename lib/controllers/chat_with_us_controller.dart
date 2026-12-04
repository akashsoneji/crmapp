import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/app_notification_controller.dart';

import 'package:crm_app/services/language_service.dart';
// Message Model
class ChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final String? sender;

  ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.sender,
  });
}

// Language Model
class Language {
  final String name;
  final String code;
  final int number;

  Language({
    required this.name,
    required this.code,
    required this.number,
  });
}

// Chat Controller
class ChatController extends GetxController {
  final TextEditingController messageController = TextEditingController();
  final ScrollController scrollController = ScrollController();
  final RxList<ChatMessage> messages = <ChatMessage>[].obs;
  final RxBool isTyping = false.obs;
  final RxBool showLanguageSelection = true.obs;

  final List<Language> languages = [
    Language(name: 'English', code: 'en', number: 1),
    Language(name: 'Hindi', code: 'hi', number: 2),
    Language(name: 'Bahasa Melayu', code: 'ms', number: 3),
    Language(name: 'Bahasa Indonesia', code: 'id', number: 4),
  ];

  @override
  void onInit() {
    super.onInit();
    _initializeChat();
  }

  void _initializeChat() {
    // Initial bot messages
    messages.addAll([
      ChatMessage(
        text: TranslationUtils.tr('chat_with_us_controller_hi_there'),
        isUser: false,
        timestamp: DateTime.now().subtract(const Duration(minutes: 2)),
        sender: "App Assistant",
      ),
      ChatMessage(
        text: TranslationUtils.tr('chat_with_us_controller_welcome_to_app_how_can_we'),
        isUser: false,
        timestamp: DateTime.now().subtract(const Duration(minutes: 2)),
        sender: "App Assistant",
      ),
    ]);

    // User's response
    Future.delayed(const Duration(milliseconds: 500), () {
      messages.add(ChatMessage(
        text: TranslationUtils.tr('chat_with_us_controller_hi_there_2'),
        isUser: true,
        timestamp: DateTime.now().subtract(const Duration(minutes: 1)),
      ));

      // Bot's follow-up
      Future.delayed(const Duration(milliseconds: 1000), () {
        messages.add(ChatMessage(
          text: TranslationUtils.tr('chat_with_us_controller_hello_brooklyn_thank_you_for_contacting'),
          isUser: false,
          timestamp: DateTime.now().subtract(const Duration(seconds: 30)),
          sender: "App Assistant",
        ));

        Future.delayed(const Duration(milliseconds: 1500), () {
          messages.add(ChatMessage(
            text: TranslationUtils.tr('chat_with_us_screen_please_select_the_department_where_you'),
            isUser: false,
            timestamp: DateTime.now(),
            sender: "App Assistant",
          ));
          _scrollToBottom();
        });
      });
    });
  }

  void selectLanguage(Language language) {
    showLanguageSelection.value = false;
    sendMessage("I'd like assistance in ${language.name}");

    // Bot response
    Future.delayed(const Duration(milliseconds: 800), () {
      _addBotMessage("Great! I'll assist you in ${language.name}. How can I help you today?");
    });
  }

  void sendMessage(String text) {
    if (text.trim().isEmpty) return;

    messages.add(ChatMessage(
      text: text.trim(),
      isUser: true,
      timestamp: DateTime.now(),
    ));

    messageController.clear();
    _scrollToBottom();

    // Simulate bot typing
    isTyping.value = true;

    // Bot auto-response after delay
    Future.delayed(const Duration(milliseconds: 1500), () {
      isTyping.value = false;
      _addBotMessage(_getBotResponse(text));
    });
  }

  void _addBotMessage(String text) {
    messages.add(ChatMessage(
      text: text,
      isUser: false,
      timestamp: DateTime.now(),
      sender: "App Assistant",
    ));
    _scrollToBottom();
  }

  String _getBotResponse(String userMessage) {
    // Simple bot responses
    final message = userMessage.toLowerCase();

    if (message.contains('help') || message.contains('assist')) {
      return TranslationUtils.tr('chat_with_us_controller_i_m_here_to_help_what');
    } else if (message.contains('account') || message.contains('balance')) {
      return TranslationUtils.tr('chat_with_us_controller_i_can_help_you_with_account');
    } else if (message.contains('deposit') || message.contains('withdraw')) {
      return TranslationUtils.tr('chat_with_us_controller_for_transaction_assistance_i_can_guide');
    } else if (message.contains('thank')) {
      return TranslationUtils.tr('chat_with_us_controller_you_re_welcome_is_there_anything');
    } else {
      return TranslationUtils.tr('chat_with_us_controller_thank_you_for_your_message_our');
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (scrollController.hasClients) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void openVoiceInput() {
    if (Get.isRegistered<AppNotificationController>()) {
      Get.find<AppNotificationController>().showInfo(
        message: TranslationUtils.tr('chat_with_us_controller_voice_input_feature_would_be_implemented'),
        title: TranslationUtils.tr('chat_with_us_controller_voice_input'),
      );
    }
  }

  void openAttachment() {
    if (Get.isRegistered<AppNotificationController>()) {
      Get.find<AppNotificationController>().showInfo(
        message: TranslationUtils.tr('chat_with_us_controller_file_attachment_feature_would_be_impleme'),
        title: TranslationUtils.tr('chat_with_us_controller_attachment'),
      );
    }
  }

  @override
  void onClose() {
    messageController.dispose();
    scrollController.dispose();
    super.onClose();
  }
}
