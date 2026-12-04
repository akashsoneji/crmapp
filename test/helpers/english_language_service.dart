import 'dart:convert';
import 'dart:io';

import 'package:crm_app/services/language_service.dart';
import 'package:get/get.dart';

/// Language service backed by assets/translations/en.json, so widgets that
/// call TranslationUtils render their English text in tests.
class EnglishLanguageService extends LanguageService {
  static final Map<String, dynamic> _en =
      jsonDecode(File('assets/translations/en.json').readAsStringSync())
          as Map<String, dynamic>;

  static String translate(String key, [Map<String, String>? args]) {
    var text = _en[key]?.toString() ?? key;
    args?.forEach((name, value) => text = text.replaceAll('{$name}', value));
    return text;
  }

  // Skips loading translation assets from storage.
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  String tr(String key, [Map<String, String>? args]) => translate(key, args);
}

void putEnglishLanguageService() =>
    Get.put<LanguageService>(EnglishLanguageService());

void deleteLanguageService() => Get.delete<LanguageService>(force: true);
