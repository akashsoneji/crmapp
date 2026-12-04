import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:crm_app/constants/api_const.dart';
import 'package:crm_app/models/bank_withdralList_model.dart';
import 'package:crm_app/routes/app_pages.dart';
import 'package:crm_app/services/api_service.dart';
import 'package:crm_app/services/secure_storage_service.dart';
import 'package:crm_app/models/currency_list_model.dart';
import 'package:crm_app/screens/home/kyc/kyc_bank_camera_screen.dart';
import 'package:crm_app/controllers/app_notification_controller.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/controllers/finance/withdrawal_controller.dart'
    show WithdrawalMethod, WithdrawalMethodResponse;

class KycBankController extends GetxController {
  // Observable variables
  final RxBool isLoading = false.obs;
  final RxBool isOtpLoading = false.obs;
  final RxBool hasLoadedOnce = false.obs;

  /// Withdrawal method ids with a delete request in flight.
  final RxSet<int> deletingIds = <int>{}.obs;
  final RxString errorMessage = ''.obs;
  final RxString successMessage = ''.obs;

  // Account type selection (populated from withdrawal methods API)
  final RxString selectedAccountType = ''.obs;
  final RxString selectedRelationship = 'Self'.obs;
  final RxList<String> accountTypes = <String>[].obs;
  final RxList<WithdrawalMethod> withdrawalMethods = <WithdrawalMethod>[].obs;
  final RxBool isMethodsLoading = false.obs;
  final RxString methodsError = ''.obs;
  final Rxn<WithdrawalMethod> selectedMethod = Rxn<WithdrawalMethod>();
  final RxList<String> relationShips =
      ['Self', 'Other'].obs;
  final RxList<String> ifscIbanList = ['IFSC', 'IBAN'].obs;

  // Currency list
  final RxList<String> currencies = <String>[].obs;
  final RxList<WithdrawalMethods> bankWithdrawalList =
      <WithdrawalMethods>[].obs;
  final RxString selectedCurrency = 'USD'.obs;
  final RxString selectedIfscIban = 'IFSCs'.obs;

  // Form fields
  final RxString ifscIbanType = ''.obs;
  final RxString bankName = ''.obs;
  final RxString accountHolderName = ''.obs;
  final RxString bankAccountNumber = ''.obs;
  final RxString confirmBankAccountNumber = ''.obs;
  final RxString bankSwiftCode = ''.obs;
  final RxString cryptoAddress = ''.obs;
  final RxString selectedCryptoNetwork = ''.obs;
  final RxString upiAddress = ''.obs;
  final RxString optRadio = 'IFSC'.obs; // For IFSC/IBAN selection
  final RxString ifscIbanCode = ''.obs; // For IFSC/IBAN selection

  // OTP
  final RxString otp = ''.obs;
  final RxBool isOtpSent = false.obs;

  // OTP Countdown Timer
  final RxInt otpCountdownSeconds = 0.obs;
  final RxBool isOtpCountdownActive = false.obs;
  Timer? _otpCountdownTimer;

  // App lifecycle handling
  late AppLifecycleListener _appLifecycleListener;
  DateTime? _backgroundTime;

  // File upload
  final Rx<File?> proofFile = Rx<File?>(null);
  var isBankList = false.obs;

  // Per-method proof-image visibility from the API, e.g.
  // {bank: true, crypto: false, local: true, upi: true}.
  final RxMap<String, bool> requireProofImageByMethod = <String, bool>{}.obs;
  // False while the server has not sent require_proof_image_by_method.
  final RxBool hasProofImageMap = false.obs;
  // Broker switch (Financial Rules): shown upload is required vs optional.
  final RxBool proofDocumentRequired = true.obs;

  // Camera controller for taking pictures
  CameraController? cameraController;
  List<CameraDescription>? cameras;

  // Navigation callback
  Function()? onNavigationCallback;

  @override
  void onInit() {
    super.onInit();

    fetchCurrencyList();
    fetchWithdrawalMethods();
    // Initialize camera
    initializeCamera();

    // Initialize app lifecycle listener
    _appLifecycleListener = AppLifecycleListener(
      onDetach: () {
        print('📱 App detached - stopping timer');
        _otpCountdownTimer?.cancel();
        _otpCountdownTimer = null;
      },
      onHide: () {
        print('📱 App hidden - pausing timer');
        _backgroundTime = DateTime.now();
        _otpCountdownTimer?.cancel();
        _otpCountdownTimer = null;
      },
      onShow: () {
        print('📱 App shown - resuming timer');
        if (_backgroundTime != null && isOtpCountdownActive.value) {
          final backgroundDuration = DateTime.now().difference(
            _backgroundTime!,
          );
          final remainingSeconds =
              otpCountdownSeconds.value - backgroundDuration.inSeconds;

          if (remainingSeconds > 0) {
            otpCountdownSeconds.value = remainingSeconds;
            _startOtpCountdown();
          } else {
            isOtpCountdownActive.value = false;
            otpCountdownSeconds.value = 0;
          }
        }
        _backgroundTime = null;
      },
    );
  }

  /// Maps API `method_name` to form field category (bank, crypto, upi).
  String get accountTypeCategory {
    switch (selectedAccountType.value.toLowerCase()) {
      case 'local':
      case 'bank':
        return 'bank';
      case 'crypto':
        return 'crypto';
      case 'upi':
        return 'upi';
      default:
        return selectedAccountType.value.toLowerCase();
    }
  }

  bool get requiresBankAccountValidation => accountTypeCategory == 'bank';

  /// Proof upload state for the selected method (hidden / optional / required).
  ProofUploadMode get proofUploadMode => resolveProofUploadMode(
    method: selectedAccountType.value,
    requireProofImageByMethod:
        hasProofImageMap.value
            ? Map<String, bool>.from(requireProofImageByMethod)
            : null,
    proofDocumentRequired: proofDocumentRequired.value,
  );

  bool get isProofShown => proofUploadMode != ProofUploadMode.hidden;

  bool get isProofRequired => proofUploadMode == ProofUploadMode.required;

  WithdrawalMethod? get selectedWithdrawalMethod {
    final picked = selectedMethod.value;
    final pickedMatchesType =
        picked != null &&
        (picked.methodName ?? '').toLowerCase() ==
            selectedAccountType.value.toLowerCase();
    if (pickedMatchesType) return picked;
    if (withdrawalMethods.isEmpty) return null;
    try {
      return withdrawalMethods.firstWhere(
        (m) =>
            (m.methodName ?? '').toLowerCase() ==
            selectedAccountType.value.toLowerCase(),
      );
    } catch (_) {
      return withdrawalMethods.first;
    }
  }

  List<AllowedCryptoNetwork> get availableCryptoNetworks =>
      selectedWithdrawalMethod?.allowedCryptoNetworks ?? [];

  String get selectedCryptoNetworkLabel {
    if (selectedCryptoNetwork.value.isEmpty) return '';
    for (final network in availableCryptoNetworks) {
      if (network.slug == selectedCryptoNetwork.value) {
        return network.label ?? selectedCryptoNetwork.value;
      }
    }
    return selectedCryptoNetwork.value;
  }

  // Fetch withdrawal methods for account type dropdown
  Future<void> fetchWithdrawalMethods() async {
    if (isMethodsLoading.value) return;
    isMethodsLoading.value = true;
    methodsError.value = '';
    try {
      final token = await SecureStorageService.getAuthToken();
      final response = await ApiService.get(
        endpoint: ApiConstants.withdrawalRequest,
        token: token,
      );

      if (!response.success || response.data == null) {
        methodsError.value =
            response.message ?? 'Failed to fetch withdrawal methods';
        return;
      }

      final withdrawalMethodResponse = WithdrawalMethodResponse.fromJson(
        response.data,
      );
      if (!withdrawalMethodResponse.status) {
        methodsError.value =
            withdrawalMethodResponse.message.isNotEmpty
                ? withdrawalMethodResponse.message
                : 'Failed to fetch withdrawal methods';
        return;
      }

      final activeMethods =
          withdrawalMethodResponse.data
              .where((m) => (m.status ?? '').toLowerCase() == 'active')
              .toList();
      withdrawalMethods.assignAll(activeMethods);
      accountTypes.assignAll(
        activeMethods
            .map((m) => m.methodName ?? '')
            .where((name) => name.isNotEmpty)
            .toList(),
      );
      _autoSelectWithdrawalMethod();
      print('✅ Loaded ${activeMethods.length} active withdrawal methods');
    } catch (e) {
      methodsError.value = TranslationUtils.trArgs('kyc_bank_controller_error_fetching_withdrawal_methods', {'e': '$e'});
      print('❌ Error fetching withdrawal methods: $e');
    } finally {
      isMethodsLoading.value = false;
    }
  }

  /// Keeps the current type if it is still offered, else prefers crypto
  /// (previous default), else the first method that is not locked.
  void _autoSelectWithdrawalMethod() {
    final unlocked = withdrawalMethods.where((m) => !m.isLocked);
    final current = selectedAccountType.value.toLowerCase();
    final match =
        unlocked
            .where((m) => (m.methodName ?? '').toLowerCase() == current)
            .firstOrNull ??
        unlocked
            .where((m) => (m.methodName ?? '').toLowerCase() == 'crypto')
            .firstOrNull ??
        unlocked.firstOrNull;
    if (match == null) {
      selectedMethod.value = null;
      return;
    }
    selectedMethod.value = match;
    selectedAccountType.value = match.methodName ?? '';
    _applyAccountTypeDefaults();
  }

  // Fetch currency list
  Future<void> fetchCurrencyList() async {
    try {
      isLoading.value = true;
      errorMessage.value = '';

      final token = await SecureStorageService.getAuthToken();
      final response = await ApiService.get(
        endpoint: ApiConstants.currencyList,
        token: token,
      );

      if (response.success) {
        print('✅ Currency list fetched successfully');
        final currencyListModel = CurrencyListModel.fromJson(response.data);
        currencies.value = currencyListModel.data?.currencies ?? [];
        print('💰 Found ${currencies.length} currencies');
      } else {
        errorMessage.value =
            response.message ?? 'Failed to fetch currency list';
        print('❌ Failed to fetch currency list: ${response.message}');
      }
    } catch (e) {
      errorMessage.value = TranslationUtils.trArgs('kyc_bank_controller_error_fetching_currency_list', {'e': '$e'});
      print('❌ Error fetching currency list: $e');
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> fetchWithdrawalList() async {
    try {
      isLoading.value = true;
      errorMessage.value = '';

      final token = await SecureStorageService.getAuthToken();
      final response = await ApiService.get(
        endpoint: ApiConstants.bankWithdrawalList,
        token: token,
      );

      if (response.success) {
        print('✅ Currency list fetched successfully');
        final currencyListModel = BankWithdrawleList.fromJson(response.data);
        bankWithdrawalList.value =
            currencyListModel.data?.withdrawalMethods ?? [];
        final proofMap = currencyListModel.data?.requireProofImageByMethod;
        requireProofImageByMethod.value = proofMap ?? {};
        hasProofImageMap.value = proofMap != null;
        proofDocumentRequired.value =
            currencyListModel.data?.proofDocumentRequired ?? true;
        print('💰 Found ${currencies.length} currencies');
      } else {
        errorMessage.value =
            response.message ?? 'Failed to fetch currency list';
        print('❌ Failed to fetch currency list: ${response.message}');
      }
    } catch (e) {
      errorMessage.value = TranslationUtils.trArgs('kyc_bank_controller_error_fetching_currency_list', {'e': '$e'});
      print('❌ Error fetching currency list: $e');
    } finally {
      isLoading.value = false;
      hasLoadedOnce.value = true; // Mark first load complete
    }
  }

  /// `DELETE withdrawal/delete/{id}`; drops the row locally on success.
  Future<bool> deleteWithdrawalMethod(int id) async {
    if (deletingIds.contains(id)) return false;
    deletingIds.add(id);
    try {
      final response = await ApiService.delete(
        endpoint: ApiConstants.withdrawalMethodDelete(id),
      );
      final serverMessage =
          response.message?.isNotEmpty == true ? response.message! : null;
      if (response.success) {
        bankWithdrawalList.removeWhere((m) => m.id == id);
        _notify(
          success: true,
          message: serverMessage ?? TranslationUtils.tr('bank_list_delete_success'),
        );
        return true;
      }
      _notify(
        success: false,
        message: serverMessage ?? TranslationUtils.tr('bank_list_delete_failed'),
      );
      return false;
    } catch (_) {
      _notify(
        success: false,
        message: TranslationUtils.tr('bank_list_delete_failed'),
      );
      return false;
    } finally {
      deletingIds.remove(id);
    }
  }

  void _notify({required bool success, required String message}) {
    if (!Get.isRegistered<AppNotificationController>()) return;
    final notifier = Get.find<AppNotificationController>();
    success
        ? notifier.showSuccess(message: message)
        : notifier.showError(message: message);
  }

  // Set account type
  void setAccountType(String accountType) {
    selectedAccountType.value = accountType;
    clearFormFields();
    // Reset OTP state when changing account type
    isOtpSent.value = false;
    otp.value = '';
    _applyAccountTypeDefaults();
  }

  /// Picks a method from the Account Type sheet. Locked methods are ignored.
  void selectWithdrawalMethod(WithdrawalMethod method) {
    if (method.isLocked) return;
    selectedMethod.value = method;
    setAccountType(method.methodName ?? '');
  }

  void _applyAccountTypeDefaults() {
    if (accountTypeCategory == 'crypto') {
      selectedCurrency.value = 'USDT';
      _applyDefaultCryptoNetwork();
    } else if (selectedCurrency.value == 'USDT') {
      selectedCurrency.value = 'USD';
    }
  }

  void _applyDefaultCryptoNetwork() {
    final networks = availableCryptoNetworks;
    if (networks.isNotEmpty) {
      selectedCryptoNetwork.value = networks.first.slug ?? '';
    } else {
      selectedCryptoNetwork.value = '';
    }
  }

  void setCryptoNetwork(String slug) {
    selectedCryptoNetwork.value = slug;
  }

  void setRelationShip(String relation) {
    selectedRelationship.value = relation;
    clearFormFields();
  }

  // Clear form fields
  void clearFormFields() {
    ifscIbanCode.value = '';
    bankName.value = '';
    accountHolderName.value = '';
    bankAccountNumber.value = '';
    confirmBankAccountNumber.value = '';
    bankSwiftCode.value = '';
    cryptoAddress.value = '';
    selectedCryptoNetwork.value = '';
    upiAddress.value = '';
    otp.value = '';
    isOtpSent.value = false;
    proofFile.value = null;
    accountHolderName.value = "";
  }

  final RxBool isVerifyingIfsc = false.obs;

  /// Branch line shown under the code field once `utility/ifsc-code` resolves
  /// the IFSC; cleared whenever the code is edited.
  final RxString ifscBranchInfo = ''.obs;

  /// `POST utility/ifsc-code`. Returns the bank name on success so the form
  /// can fill its bank-name field.
  Future<String?> verifyIfscCode() async {
    final code = ifscIbanCode.value.trim().toUpperCase();
    if (code.isEmpty || isVerifyingIfsc.value) return null;
    isVerifyingIfsc.value = true;
    ifscBranchInfo.value = '';
    try {
      final response = await ApiService.post(
        endpoint: ApiConstants.utilityIfscCode,
        data: {'ifscCode': code},
      );
      final body = response.data;
      final outer = body is Map ? body['data'] : null;
      final details = outer is Map ? outer['data'] : null;
      if (!response.success || details is! Map) {
        _notifyIfscError(
          response.message?.isNotEmpty == true ? response.message! : null,
        );
        return null;
      }
      final bank = details['BANK']?.toString() ?? '';
      ifscBranchInfo.value = [
        details['BRANCH'],
        details['CITY'],
      ].where((v) => v != null && '$v'.isNotEmpty).join(', ');
      if (bank.isNotEmpty) bankName.value = bank;
      return bank.isEmpty ? null : bank;
    } catch (_) {
      _notifyIfscError(null);
      return null;
    } finally {
      isVerifyingIfsc.value = false;
    }
  }

  void _notifyIfscError(String? message) {
    if (!Get.isRegistered<AppNotificationController>()) return;
    Get.find<AppNotificationController>().showError(
      message: message ?? TranslationUtils.tr('kyc_bank_ifsc_invalid'),
    );
  }

  // Send OTP
  Future<void> sendOtp() async {
    try {
      isOtpLoading.value = true;
      errorMessage.value = '';

      // Validate required fields based on account type
      if (!_validateRequiredFields()) {
        return;
      }

      final token = await SecureStorageService.getAuthToken();
      final response = await ApiService.get(
        endpoint: ApiConstants.withdrawalSendOTPRequest,
        token: token,
        // data: _buildOtpRequestParams(),
      );

      if (response.success) {
        print('✅ OTP sent successfully');
        isOtpSent.value = true;
        // Use API response message instead of static text
        successMessage.value = response.message ?? 'OTP sent successfully';

        // Start countdown timer (60 seconds = 1 minute)
        _startOtpCountdown();

        // Use AppNotificationController for consistent notifications
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showSuccess(
            message: response.message ?? TranslationUtils.tr('wallet_controller_otp_sent_successfully'),
          );
        }
      } else {
        errorMessage.value = response.message ?? 'Failed to send OTP';
        print('❌ Failed to send OTP: ${response.message}');
        // Use AppNotificationController for consistent notifications
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showError(
            message: response.message ?? TranslationUtils.tr('wallet_controller_failed_to_send_otp'),
          );
        }
      }
    } catch (e) {
      errorMessage.value = TranslationUtils.trArgs('kyc_bank_controller_error_sending_otp', {'e': '$e'});
      print('❌ Error sending OTP: $e');
      // Use AppNotificationController for consistent notifications
      if (Get.isRegistered<AppNotificationController>()) {
        Get.find<AppNotificationController>().showError(
          message: TranslationUtils.trArgs('kyc_bank_controller_error_sending_otp', {'e': '$e'}),
        );
      }
    } finally {
      isOtpLoading.value = false;
    }
  }

  // Submit withdrawal
  Future<void> submitWithdrawal() async {
    try {
      isLoading.value = true;
      errorMessage.value = '';

      // Validate OTP
      if (otp.value.isEmpty) {
        errorMessage.value = TranslationUtils.tr('kyc_bank_controller_please_enter_otp');
        // Use AppNotificationController for consistent notifications
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showError(
            message: TranslationUtils.tr('kyc_bank_controller_please_enter_otp'),
          );
        }
        return;
      }

      final token = await SecureStorageService.getAuthToken();

      // Use multipart upload for file submission
      ApiResponse response;
      final canSendProof =
          isProofShown && proofFieldNameFor(selectedAccountType.value) != null;
      if (proofFile.value != null && canSendProof) {
        response = await _uploadWithdrawalWithFile(token!);
      } else {
        // Fallback to regular POST if no file
        response = await ApiService.post(
          endpoint: ApiConstants.withdrawalRequest,
          token: token,
          data: _buildWithdrawalRequestParams(),
        );
      }

      if (response.success) {
        print('✅ Withdrawal submitted successfully');
        // Use API response message instead of static text
        successMessage.value =
            response.message ?? 'Withdrawal request submitted successfully';
        // Use AppNotificationController for consistent notifications
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showSuccess(
            message:
                response.message ?? TranslationUtils.tr('kyc_bank_controller_withdrawal_request_submitted_successfully'),
          );
        }
// Prefer 'crypto' as the default selected withdrawal method when available.
        // Reset form
        clearFormFields();
        if (accountTypes.isNotEmpty) {
          final cryptoIndex = accountTypes.indexWhere(
            (m) => m.toLowerCase() == 'crypto',
          );
          if (cryptoIndex != -1) {
            selectedAccountType.value = accountTypes[cryptoIndex];
          } else {
            selectedAccountType.value = accountTypes.first;
          }
        }
        selectedCurrency.value = 'USD';

        print('isBankList: ${isBankList.value}');
        if (isBankList.value) {
          // Add a small delay to ensure the success message is shown
          Future.delayed(Duration(milliseconds: 500), () {
            _safeNavigateToBankList();
          });
        } else {
          Get.toNamed(AppPages.KYC_SUCCESS);
        }

        // Navigate to Bank List screen on success
      } else {
        errorMessage.value = response.message ?? 'Failed to submit withdrawal';
        print('❌ Failed to submit withdrawal: ${response.message}');
        // Use AppNotificationController for consistent notifications
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showError(
            message: response.message ?? TranslationUtils.tr('kyc_bank_controller_failed_to_submit_withdrawal'),
          );
        }
      }
    } catch (e) {
      errorMessage.value = TranslationUtils.trArgs('kyc_bank_controller_error_submitting_withdrawal', {'e': '$e'});
      print('❌ Error submitting withdrawal: $e');
      // Use AppNotificationController for consistent notifications
      if (Get.isRegistered<AppNotificationController>()) {
        Get.find<AppNotificationController>().showError(
          message: TranslationUtils.trArgs('kyc_bank_controller_error_submitting_withdrawal', {'e': '$e'}),
        );
      }
    } finally {
      isLoading.value = false;
    }
  }

  // Validate required fields - Dynamic validation based on account type
  bool _validateRequiredFields() {
    // Common validation
    if (selectedAccountType.value.isEmpty) {
      errorMessage.value = TranslationUtils.tr('account_management_validation_type');
      if (Get.isRegistered<AppNotificationController>()) {
        Get.find<AppNotificationController>().showError(
          message: TranslationUtils.tr('account_management_validation_type'),
        );
      }
      return false;
    }

    if (selectedCurrency.value.isEmpty) {
      errorMessage.value = TranslationUtils.tr('account_management_validation_currency');
      if (Get.isRegistered<AppNotificationController>()) {
        Get.find<AppNotificationController>().showError(
          message: TranslationUtils.tr('account_management_validation_currency'),
        );
      }
      return false;
    }

    if (accountTypeCategory != 'crypto' && accountHolderName.value.isEmpty) {
      errorMessage.value = TranslationUtils.tr('kyc_bank_controller_please_enter_account_holder_name');
      if (Get.isRegistered<AppNotificationController>()) {
        Get.find<AppNotificationController>().showError(
          message: TranslationUtils.tr('kyc_bank_controller_please_enter_account_holder_name'),
        );
      }
      return false;
    }

    // Dynamic validation based on account type
    if (accountTypeCategory == "bank") {
      if (ifscIbanCode.value.isEmpty) {
        errorMessage.value = TranslationUtils.tr('kyc_bank_controller_please_enter_ifsc_iban_code');
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showError(
            message: TranslationUtils.tr('kyc_bank_controller_please_enter_ifsc_iban_code'),
          );
        }
        return false;
      }
      if (bankName.value.isEmpty) {
        errorMessage.value = TranslationUtils.tr('kyc_bank_controller_please_enter_bank_name');
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showError(
            message: TranslationUtils.tr('kyc_bank_controller_please_enter_bank_name'),
          );
        }
        return false;
      }
      if (bankAccountNumber.value.isEmpty) {
        errorMessage.value = TranslationUtils.tr('kyc_bank_controller_please_enter_bank_account_number');
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showError(
            message: TranslationUtils.tr('kyc_bank_controller_please_enter_bank_account_number'),
          );
        }
        return false;
      }
      if (confirmBankAccountNumber.value.isEmpty) {
        errorMessage.value = TranslationUtils.tr('kyc_bank_controller_please_confirm_bank_account_number');
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showError(
            message: TranslationUtils.tr('kyc_bank_controller_please_confirm_bank_account_number'),
          );
        }
        return false;
      }
      if (bankAccountNumber.value != confirmBankAccountNumber.value) {
        errorMessage.value = TranslationUtils.tr('kyc_bank_controller_bank_account_numbers_do_not_match');
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showError(
            message: TranslationUtils.tr('kyc_bank_controller_bank_account_numbers_do_not_match'),
          );
        }
        return false;
      }
    } else if (accountTypeCategory == "crypto") {
      if (selectedCryptoNetwork.value.isEmpty) {
        errorMessage.value = TranslationUtils.tr('kyc_bank_controller_please_select_network');
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showError(
            message: TranslationUtils.tr('kyc_bank_controller_please_select_network'),
          );
        }
        return false;
      }
      if (cryptoAddress.value.isEmpty) {
        errorMessage.value = TranslationUtils.tr('kyc_bank_controller_please_enter_crypto_address');
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showError(
            message: TranslationUtils.tr('kyc_bank_controller_please_enter_crypto_address'),
          );
        }
        return false;
      }
      if (accountHolderName.value.isNotEmpty &&
          !_isValidCryptoHolderName(accountHolderName.value)) {
        errorMessage.value =
            TranslationUtils.tr('kyc_bank_controller_crypto_holder_name_can_only_contain');
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showError(
            message:
                TranslationUtils.tr('kyc_bank_controller_crypto_holder_name_can_only_contain'),
          );
        }
        return false;
      }
    } else {
      // UPI case
      if (upiAddress.value.isEmpty) {
        errorMessage.value = TranslationUtils.tr('kyc_bank_controller_please_enter_upi_address');
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showError(
            message: TranslationUtils.tr('kyc_bank_controller_please_enter_upi_address'),
          );
        }
        return false;
      }
    }

    if (isProofRequired && proofFile.value == null) {
      errorMessage.value = TranslationUtils.tr('kyc_bank_controller_please_upload_proof_image');
      if (Get.isRegistered<AppNotificationController>()) {
        Get.find<AppNotificationController>().showError(
          message: TranslationUtils.tr('kyc_bank_controller_please_upload_proof_image'),
        );
      }
      return false;
    }

    return true;
  }

  bool _isValidCryptoHolderName(String value) {
    return RegExp(r"^[a-zA-Z\s\-'.]+$").hasMatch(value.trim());
  }

  // Build OTP request parameters - Dynamic based on account type
  Map<String, dynamic> _buildOtpRequestParams() {
    if (accountTypeCategory == 'crypto') {
      return {
        'withdrawal_method': 'crypto',
        'relationship': selectedRelationship.value.toLowerCase(),
        'crypto_holder_name': accountHolderName.value.trim(),
        'crypto_address': cryptoAddress.value.trim(),
        'crypto_network': selectedCryptoNetwork.value,
        'currency': selectedCurrency.value,
      };
    }

    final params = <String, dynamic>{};

    // Add conditional parameters based on account type
    if (accountTypeCategory == "bank") {
      params.addAll({
        "ifsc_iban": ifscIbanCode.value,
        "bank_name": bankName.value,
        "bank_holder_name": accountHolderName.value,
        "bank_account_no": bankAccountNumber.value,
        "confirm_bank_account_no": confirmBankAccountNumber.value,
        "swift_code": bankSwiftCode.value,
        "optradio": ifscIbanType.value,
      });
    } else if (accountTypeCategory == "crypto") {
      params.addAll({
        "crypto_holder_name": accountHolderName.value,
        "crypto_address": cryptoAddress.value,
      });
    } else {
      // UPI case
      params.addAll({
        "upi_holder_name": accountHolderName.value,
        "upi_address": upiAddress.value,
      });
    }

    // Add common parameters
    params.addAll({
      "withdrawal_method": selectedAccountType.value.toLowerCase(),
      "currency": selectedCurrency.value,
      "belogns_to": "",
      "relationship": selectedRelationship.value.toLowerCase(),
      "holder_name": accountHolderName.value,
    });

    return params;
  }

  // Build withdrawal request parameters
  Map<String, dynamic> _buildWithdrawalRequestParams() {
    final params = _buildOtpRequestParams();
    params.addAll({'otp': otp.value});

    return params;
  }

  // Upload withdrawal request with file using multipart
  Future<ApiResponse> _uploadWithdrawalWithFile(String token) async {
    try {
      final params = _buildWithdrawalRequestParams();
      final proofFieldName = proofFieldNameFor(selectedAccountType.value)!;

      final headers = {
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      };

      final uri = Uri.parse(
        '${ApiConstants.baseUrl}${ApiConstants.withdrawalRequest}',
      );
      final request = http.MultipartRequest('POST', uri);

      // Add headers
      request.headers.addAll(headers);

      // Add form data
      params.forEach((key, value) {
        request.fields[key] = value.toString();
      });

      // Add file with the correct field name
      request.files.add(
        await http.MultipartFile.fromPath(
          proofFieldName,
          proofFile.value!.path,
        ),
      );

      print('📤 Uploading withdrawal with file:');
      print('   Field name: $proofFieldName');
      print('   File path: ${proofFile.value!.path}');
      print('   Form data: $params');

      final streamedResponse = await request.send().timeout(
        Duration(seconds: 30),
      );
      final response = await http.Response.fromStream(streamedResponse);

      print('📥 Withdrawal upload response:');
      print('   Status: ${response.statusCode}');
      print('   Body: ${response.body}');

      final responseData = json.decode(response.body);

      return ApiResponse(
        success: response.statusCode >= 200 && response.statusCode < 300,
        message: responseData['message'] ?? TranslationUtils.tr('kyc_bank_controller_upload_completed'),
        data: responseData,
      );
    } catch (e) {
      print('❌ Error uploading withdrawal with file: $e');
      return ApiResponse(
        success: false,
        message: TranslationUtils.trArgs('kyc_bank_controller_upload_failed', {'e': '$e'}),
        data: null,
      );
    }
  }

  // Set currency
  void setCurrency(String currency) {
    selectedCurrency.value = currency;
  }

  // Set IFSC/IBAN code
  void setIfscIbanCode(String ifscIbanCode) {
    this.selectedIfscIban.value = ifscIbanCode;
  }

  // Set IFSC/IBAN radio selection
  void setOptRadio(String value) {
    optRadio.value = value;
  }

  // Set proof file
  void setProofFile(File? file) {
    proofFile.value = file;
  }

  void setIsBankList(bool value) {
    isBankList.value = value;
  }

  void setNavigationCallback(Function()? callback) {
    onNavigationCallback = callback;
  }

// Prefer 'crypto' as the default selected withdrawal method when available.
  // Clear all data
  void clearAllData() {
    clearFormFields();
    if (accountTypes.isNotEmpty) {
      final cryptoIndex = accountTypes.indexWhere(
        (m) => m.toLowerCase() == 'crypto',
      );
      if (cryptoIndex != -1) {
        selectedAccountType.value = accountTypes[cryptoIndex];
      } else {
        selectedAccountType.value = accountTypes.first;
      }
    }
    selectedCurrency.value = 'USD';
    currencies.clear();
    errorMessage.value = '';
    successMessage.value = '';

    // Clear timer and reset countdown
    _otpCountdownTimer?.cancel();
    _otpCountdownTimer = null;
    isOtpCountdownActive.value = false;
    otpCountdownSeconds.value = 0;
  }

  // OTP Countdown Timer Methods
  void _startOtpCountdown() {
    // Cancel any existing timer
    _otpCountdownTimer?.cancel();

    otpCountdownSeconds.value = 60; // 1 minute = 60 seconds
    isOtpCountdownActive.value = true;

    // Start countdown timer using Timer.periodic
    _otpCountdownTimer = Timer.periodic(Duration(seconds: 1), (timer) {
      try {
        if (otpCountdownSeconds.value > 0) {
          otpCountdownSeconds.value--;
        } else {
          // Countdown finished
          timer.cancel();
          isOtpCountdownActive.value = false;
          _otpCountdownTimer = null;
          print('⏰ OTP countdown finished - Resend button enabled');
        }
      } catch (e) {
        print('❌ Error in countdown timer: $e');
        timer.cancel();
        _otpCountdownTimer = null;
        isOtpCountdownActive.value = false;
      }
    });
  }

  // Format countdown time as MM:SS
  String getFormattedCountdown() {
    try {
      final minutes = otpCountdownSeconds.value ~/ 60;
      final seconds = otpCountdownSeconds.value % 60;
      return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    } catch (e) {
      print('❌ Error formatting countdown: $e');
      return '00:00';
    }
  }

  // Check if resend button should be enabled
  bool get canResendOtp {
    try {
      return !isOtpCountdownActive.value && !isOtpLoading.value;
    } catch (e) {
      print('❌ Error checking canResendOtp: $e');
      return false;
    }
  }

  /// Safely navigate to bank list screen without snackbar conflicts
  void _safeNavigateToBankList() {
    try {
      // Close any active snackbars first
      try {
        Get.closeCurrentSnackbar();
      } catch (e) {
        print('⚠️ Could not close snackbar: $e');
      }

      // Small delay to ensure snackbar is closed
      Future.delayed(Duration(milliseconds: 100), () {
        try {
          print('🔄 Popping until bank list screen');
          // Try to pop until we reach the existing bank list screen
          // Get.until() will pop routes until the condition is true
          // If bank list is in stack, it will stop there
          // If not found, it will pop all routes and we'll handle it
          try {
            Get.until((route) {
              final routeName = route.settings.name;
              return routeName == AppPages.BANK_LIST;
            });

            // If we reach here, we either found bank list or popped everything
            // Check if current route is now bank list
            Future.delayed(Duration(milliseconds: 100), () {
              if (Get.currentRoute == AppPages.BANK_LIST) {
                print('✅ Found existing bank list screen, popped to it');
                // Refresh the list after popping to existing screen
                Future.delayed(Duration(milliseconds: 200), () {
                  fetchWithdrawalList();
                });
              } else {
                // Bank list not in stack, navigate to it
                print('⚠️ Bank list not in stack, navigating to it');
                Get.offNamed(AppPages.BANK_LIST);
              }
            });
          } catch (untilError) {
            // Get.until() might throw if no routes match, navigate to bank list
            print('⚠️ Could not pop to bank list: $untilError');
            Get.offNamed(AppPages.BANK_LIST);
          }
        } catch (e) {
          print('❌ Error navigating to bank list: $e');
          // Fallback: use offNamed
          try {
            Get.offNamed(AppPages.BANK_LIST);
          } catch (fallbackError) {
            print('❌ Fallback navigation also failed: $fallbackError');
          }
        }
      });
    } catch (e, t) {
      print('❌ Error in safe navigation: $e');
      print('❌ Stack trace: $t');
    }
  }

  // Initialize camera
  Future<void> initializeCamera() async {
    try {
      cameras = await availableCameras();
    } catch (e) {
      print('Error initializing cameras: $e');
    }
  }

  // Request camera permission
  Future<void> requestCameraPermission() async {
    var status = await Permission.camera.status;
    if (!status.isGranted) {
      await Permission.camera.request();
    }
  }

  // Start camera for taking proof photo
  Future<void> startCamera() async {
    await requestCameraPermission();

    if (cameras == null || cameras!.isEmpty) {
      await initializeCamera();
      if (cameras == null || cameras!.isEmpty) {
        if (Get.isRegistered<AppNotificationController>()) {
          Get.find<AppNotificationController>().showError(
            message: TranslationUtils.tr('kyc_bank_controller_no_camera_available_on_this_device'),
          );
        }
        return;
      }
    }

    // Dispose existing controller if any and wait for cleanup
    await _disposeCamera();
    await Future.delayed(const Duration(milliseconds: 300)); // Wait for cleanup

    try {
      cameraController = CameraController(
        cameras![0],
        ResolutionPreset
            .medium, // Use medium instead of high for better memory management
      );

      await cameraController!.initialize();
      // Small delay to ensure camera is fully ready
      await Future.delayed(const Duration(milliseconds: 300));

      // Double check camera is still valid before navigating
      if (cameraController != null && cameraController!.value.isInitialized) {
        // Navigate to camera screen
        Get.to(() => KycBankCameraScreen());
      } else {
        throw Exception('Camera initialization incomplete');
      }
    } catch (e) {
      print('Error starting camera: $e');
      if (Get.isRegistered<AppNotificationController>()) {
        Get.find<AppNotificationController>().showError(
          message: TranslationUtils.tr('kyc_bank_controller_failed_to_start_camera_please_try'),
        );
      }
      await _disposeCamera();
      // Try to navigate back if camera failed
      if (Get.isDialogOpen == true || Get.isBottomSheetOpen == true) {
        Get.back(closeOverlays: true);
      }
    }
  }

  // Capture image from camera (called from camera screen)
  Future<void> captureImage() async {
    if (cameraController == null || !cameraController!.value.isInitialized) {
      if (Get.isRegistered<AppNotificationController>()) {
        Get.find<AppNotificationController>().showError(
          message: TranslationUtils.tr('kyc_bank_controller_camera_is_not_ready_please_wait'),
        );
      }
      return;
    }

    try {
      isLoading.value = true;

      // Store reference before disposing
      final camController = cameraController;
      final image = await camController!.takePicture();

      final File imageFile = File(image.path);

      // Compress image if needed (max 1.5 MB)
      final compressedFile = await FileCompressionHelper.compressIfNeeded(
        imageFile,
      );

      // Clear reference first, then dispose
      cameraController = null;
      update(); // Notify GetBuilder to rebuild

      // Dispose after a small delay to ensure UI has updated
      await Future.delayed(const Duration(milliseconds: 100));
      await camController.dispose();

      Get.back(closeOverlays: true); // Close camera screen

      // Set proof file
      setProofFile(compressedFile);

      if (Get.isRegistered<AppNotificationController>()) {
        Get.find<AppNotificationController>().showSuccess(
          message: TranslationUtils.tr('kyc_bank_controller_image_captured_successfully'),
        );
      }
    } catch (e) {
      print('❌ Error capturing image: $e');
      if (Get.isRegistered<AppNotificationController>()) {
        Get.find<AppNotificationController>().showError(
          message: TranslationUtils.trArgs('kyc_bank_controller_failed_to_capture_image', {'e': '${e.toString()}'}),
        );
      }

      // Clean up on error
      try {
        final camController = cameraController;
        cameraController = null;
        update();
        await camController?.dispose();
      } catch (disposeError) {
        print('Error disposing camera: $disposeError');
      }
    } finally {
      isLoading.value = false;
    }
  }

  // Dispose camera controller safely
  Future<void> _disposeCamera() async {
    if (cameraController != null) {
      try {
        final camController = cameraController;
        cameraController = null; // Clear reference first
        if (camController!.value.isInitialized) {
          await camController.dispose();
        } else {
          // If not initialized, just dispose
          await camController.dispose();
        }
      } catch (e) {
        print('Error disposing camera: $e');
        // Try to dispose anyway
        try {
          await cameraController?.dispose();
        } catch (e2) {
          print('Error in final camera disposal: $e2');
        }
        cameraController = null;
      }
    }
  }

  @override
  void onClose() {
    // Cancel timer when controller is disposed
    _otpCountdownTimer?.cancel();
    _otpCountdownTimer = null;

    // Dispose app lifecycle listener
    _appLifecycleListener.dispose();

    // Dispose camera
    _disposeCamera();

    super.onClose();
  }
}
