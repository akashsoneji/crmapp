import 'package:crm_app/constants/api_const.dart';
import 'package:crm_app/models/google_otp_models.dart';
import 'package:crm_app/models/login_response_model.dart';
import 'package:crm_app/services/api_service.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:get/get.dart';

class GoogleOtpService extends GetxService {
  Map<String, dynamic>? _innerData(dynamic raw) {
    if (raw is! Map<String, dynamic>) return null;
    final data = raw['data'];
    if (data is Map<String, dynamic>) return data;
    return null;
  }

  String _message(ApiResponse response, String fallback) {
    if (response.message?.isNotEmpty == true) return response.message!;
    if (response.data is Map<String, dynamic>) {
      final msg = (response.data as Map<String, dynamic>)['message'];
      if (msg is String && msg.isNotEmpty) return msg;
    }
    return fallback;
  }

  /// Server-side 2FA state; the cached login user can be stale after the user
  /// enables/disables 2FA from the web portal. Returns null when unknown.
  Future<bool?> fetchEnabledStatus() async {
    try {
      final response = await ApiService.get(
        endpoint: ApiConstants.googleOtpStatus,
      );
      if (!response.success) return null;
      final enabled = _innerData(response.data)?['google_otp_enabled'];
      if (enabled is bool) return enabled;
      if (enabled == null) return null;
      return enabled.toString() == '1' || enabled.toString() == 'true';
    } catch (_) {
      return null;
    }
  }

  Future<ApiResponse<GoogleOtpGenerateData>> generate() async {
    try {
      final response = await ApiService.post(
        endpoint: ApiConstants.googleOtpGenerate,
        data: {},
      );
      if (!response.success) {
        return ApiResponse.error(
          _message(response, TranslationUtils.tr('two_factor_generate_failed')),
        );
      }
      final data = _innerData(response.data);
      if (data == null) {
        return ApiResponse.error(TranslationUtils.tr('google_otp_service_invalid_response_from_server'));
      }
      return ApiResponse.success(GoogleOtpGenerateData.fromJson(data));
    } catch (e) {
      return ApiResponse.error(TranslationUtils.trArgs('google_otp_service_failed_to_generate_qr_code_error', {'error': '$e'}));
    }
  }

  Future<ApiResponse<GoogleOtpVerifyData>> verifySetup(String otpCode) async {
    try {
      final response = await ApiService.post(
        endpoint: ApiConstants.googleOtpVerify,
        data: {'otp_code': otpCode},
      );
      if (!response.success) {
        return ApiResponse.error(
          _message(response, TranslationUtils.tr('two_factor_verify_failed')),
        );
      }
      final data = _innerData(response.data);
      if (data == null) {
        return ApiResponse.error(TranslationUtils.tr('google_otp_service_invalid_response_from_server'));
      }
      return ApiResponse.success(GoogleOtpVerifyData.fromJson(data));
    } catch (e) {
      return ApiResponse.error(TranslationUtils.trArgs('google_otp_service_failed_to_verify_otp_error', {'error': '$e'}));
    }
  }

  Future<ApiResponse<GoogleOtpVerifyData>> disable(String otpCode) async {
    try {
      final response = await ApiService.post(
        endpoint: ApiConstants.googleOtpDisable,
        data: {'otp_code': otpCode},
      );
      if (!response.success) {
        return ApiResponse.error(
          _message(response, TranslationUtils.tr('google_otp_service_failed_to_disable_otp')),
        );
      }
      final data = _innerData(response.data);
      if (data == null) {
        return ApiResponse.error(TranslationUtils.tr('google_otp_service_invalid_response_from_server'));
      }
      return ApiResponse.success(GoogleOtpVerifyData.fromJson(data));
    } catch (e) {
      return ApiResponse.error(TranslationUtils.trArgs('google_otp_service_failed_to_disable_otp_error', {'error': '$e'}));
    }
  }

  Future<ApiResponse<LoginResponseModel>> verifyLoginOtp({
    required String email,
    required String otpCode,
  }) async {
    try {
      final response = await ApiService.post(
        endpoint: ApiConstants.googleOtpVerifyLogin,
        data: {'email': email, 'otp_code': otpCode},
        token: '',
      );
      if (!response.success) {
        return ApiResponse.error(
          _message(response, TranslationUtils.tr('google_otp_service_failed_to_verify_login_otp')),
        );
      }
      if (response.data != null && response.data is Map<String, dynamic>) {
        final loginResponse = LoginResponseModel.fromJson(
          response.data as Map<String, dynamic>,
        );
        if (loginResponse.status == false) {
          return ApiResponse.error(
            loginResponse.message.isNotEmpty
                ? loginResponse.message
                : TranslationUtils.tr('auth_service_otp_verification_failed'),
          );
        }
        if (loginResponse.data.token.isEmpty) {
          return ApiResponse.error(TranslationUtils.tr('google_otp_service_invalid_login_response'));
        }
        return ApiResponse.success(loginResponse);
      }
      return ApiResponse.error(TranslationUtils.tr('google_otp_service_invalid_response_from_server'));
    } catch (e) {
      return ApiResponse.error(TranslationUtils.trArgs('google_otp_service_failed_to_verify_login_otp_error', {'error': '$e'}));
    }
  }
}