import 'dart:io';

import 'package:crm_app/widgets/app_svg_back_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/svg.dart';
import 'package:file_picker/file_picker.dart';
import 'package:get/get.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/controllers/kyc/kyc_bank_controller.dart';
import 'package:crm_app/controllers/finance/withdrawal_controller.dart'
    show WithdrawalMethod;
import 'package:crm_app/utils/trl_helper.dart';
import 'package:crm_app/widgets/common_loading_widget.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/services/api_service.dart';
import 'package:crm_app/controllers/app_notification_controller.dart';

import '../../../widgets/kyc_scaffold.dart';

/// Method logo from the API, with a wallet icon when missing or broken.
class _WithdrawalMethodIcon extends StatelessWidget {
  const _WithdrawalMethodIcon({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(
      Icons.account_balance_wallet_outlined,
      color: AppColors.primary,
      size: 28.w,
    );
    final iconUrl = url ?? '';
    if (iconUrl.isEmpty) return fallback;
    return SizedBox(
      width: 32.w,
      height: 32.w,
      child: Image.network(
        iconUrl,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => fallback,
      ),
    );
  }
}

class KycBankScreen extends StatefulWidget {
  const KycBankScreen({Key? key}) : super(key: key);

  @override
  State<KycBankScreen> createState() => _KycBankScreenState();
}

class _KycBankScreenState extends State<KycBankScreen> {
  late final KycBankController controller;
  final LanguageService languageService = Get.find<LanguageService>();
  final TextEditingController _accountHolderController =
      TextEditingController();
  final TextEditingController _beneficiaryBankController =
      TextEditingController();
  final TextEditingController _accountNumberController =
      TextEditingController();
  final TextEditingController _confirmAccountNumberController =
      TextEditingController();
  final TextEditingController _swiftCodeController = TextEditingController();
  final TextEditingController _cryptoAddressController =
      TextEditingController();
  final TextEditingController _upiAddressController = TextEditingController();
  final TextEditingController _ifscIbanCodeController = TextEditingController();

  // OTP Controllers and Focus Nodes
  final List<TextEditingController> _otpControllers = List.generate(
    6,
    (index) => TextEditingController(),
  );

  final List<FocusNode> _otpFocusNodes = List.generate(
    6,
    (index) => FocusNode(),
  );

  final List<String> _previousOtpValues = List.generate(6, (index) => '');

  final ScrollController _scrollController = ScrollController();
  final GlobalKey _otpSectionKey = GlobalKey();

  // Get screen name from arguments
  String? screenName;
  bool? isFromKYC;

  // Account number validation state
  final RxBool _accountNumbersMatch = false.obs;
  final RxBool _showValidationError = false.obs;

  // Static variables for show/hide functionality
  bool _showAccountNumber1 = true;
  bool _showAccountNumber2 = true;

  @override
  void initState() {
    super.initState();
    try {
      // Initialize the controller
      controller = Get.put(KycBankController());
      // Get screen name from Get.arguments
      screenName = Get.arguments?['screen_name'] as String?;
      isFromKYC = Get.arguments?['isFromKYC'] as bool?;
      print('Screen name from arguments: $screenName');
      controller.setIsBankList(screenName == 'Withdrawal Method');
      print('✅ KycBankController initialized successfully');

      // Initialize camera
      controller.initializeCamera();

      // Initialize IFSC/IBAN controller with current value
      _ifscIbanCodeController.text = controller.ifscIbanCode.value;

      // Listen for OTP sent to auto-scroll
      ever(controller.isOtpSent, (bool isSent) {
        if (isSent && mounted) {
          // Clear previous OTP entries
          for (var otpController in _otpControllers) {
            otpController.clear();
          }
          // Wait for the widget to rebuild and show OTP section
          Future.delayed(const Duration(milliseconds: 300), () {
            if (mounted && _otpSectionKey.currentContext != null) {
              // Scroll to OTP section
              Scrollable.ensureVisible(
                _otpSectionKey.currentContext!,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                alignment: 0.3, // Position OTP section at 30% from top
              );
              // Focus first OTP field after scroll animation
              Future.delayed(const Duration(milliseconds: 350), () {
                if (mounted) {
                  _otpFocusNodes[0].requestFocus();
                }
              });
            }
          });
        }
      });
    } catch (e) {
      print('❌ Error initializing KycBankController: $e');
      // Fallback initialization
      try {
        controller = Get.put(KycBankController());
        print('✅ Fallback KycBankController initialization successful');
      } catch (fallbackError) {
        print('❌ Fallback initialization also failed: $fallbackError');
        // Create a minimal controller
        controller = KycBankController();
        Get.put(controller);
      }
    }
  }

  @override
  void dispose() {
    _accountHolderController.dispose();
    _beneficiaryBankController.dispose();
    _accountNumberController.dispose();
    _confirmAccountNumberController.dispose();
    _swiftCodeController.dispose();
    _cryptoAddressController.dispose();
    _upiAddressController.dispose();
    _ifscIbanCodeController.dispose();
    for (var controller in _otpControllers) {
      controller.dispose();
    }
    for (var focusNode in _otpFocusNodes) {
      focusNode.dispose();
    }
    _scrollController.dispose();
    super.dispose();
  }

  // Handle back navigation - go back (refresh will be handled by bank_list_screen via .then() callback)
  void _handleBackNavigation() {
    // Navigate back - the bank_list_screen will refresh via .then() callback
    Get.back(closeOverlays: true);
  }

  @override
  Widget build(BuildContext context) {
    try {
      return isFromKYC!
          ? KycScaffold(
            title: TranslationUtils.tr('bank_list_screen_add_withdrawal_method'),
            body: Container(
              color: AppColors.whiteColor, // theme-aware
              child: Stack(
                children: [
                  SafeArea(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24.w),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(height: 15.h),

                          Expanded(
                            child: SingleChildScrollView(
                              controller: _scrollController,
                              child: Obx(
                                () => Column(
                                  children: [
                                    SizedBox(height: 8.h),
                                    // Account Type field
                                    _buildAccountTypeField(),
                                    SizedBox(height: 8.h),
                                    _buildRelationShipTypeField(),
                                    if (controller.accountTypeCategory !=
                                        'crypto') ...[
                                      _buildCurrencyField(),
                                      _buildFormField(
                                        languageService.tr(
                                          'kyc_account_holder_name',
                                        ),
                                        _accountHolderController,
                                        onChanged:
                                            (value) =>
                                                controller
                                                    .accountHolderName
                                                    .value = value,
                                      ),
                                    ],

                                    // Dynamic fields based on account type
                                    ..._buildDynamicFields(),

                                    // SizedBox(height: 8.h),

                                    // Proof upload section
                                    _buildProofUploadSection(),

                                    // OTP section
                                    if (controller.isOtpSent.value) ...[
                                      SizedBox(height: 20.h),
                                      _buildOtpField(key: _otpSectionKey),
                                    ],

                                    SizedBox(height: 40.h),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // Proof upload section (required for all account types)
                          // _buildProofUploadSection(),

                          // Action buttons
                          _buildActionButtons(),
                          SizedBox(height: 24.h),
                        ],
                      ),
                    ),
                  ),
                  // Loading overlay
                  Obx(
                    () =>
                        controller.isLoading.value
                            ? CommonLoadingWidget(
                              message: '',
                              backgroundColor: AppColors.textPrimary.withValues(alpha: 0.5),
                              isFullScreen: true,
                            )
                            : SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          )
          : Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              backgroundColor: AppColors.background,
              scrolledUnderElevation: 0,
              elevation: 0,
              leading:  AppSvgBackButton(
          onPressed: () => _handleBackNavigation(),
          iconWidth: 30.w,
          iconHeight: 30.h,
        ),
              
              title: Text(
                TranslationUtils.tr('bank_list_screen_add_withdrawal_method'),
                style: AppTextStyles.heading.copyWith(
                  fontSize: 18.sp,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              centerTitle: true,
            ),
            body: Container(
              color: AppColors.background, // theme-aware
              child: Stack(
                children: [
                  SafeArea(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24.w),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(height: 15.h),

                          Expanded(
                            child: SingleChildScrollView(
                              controller: _scrollController,
                              child: Obx(
                                () => Column(
                                  children: [
                                    SizedBox(height: 8.h),
                                    // Account Type field
                                    _buildAccountTypeField(),
                                    SizedBox(height: 8.h),
                                    _buildRelationShipTypeField(),
                                    if (controller.accountTypeCategory !=
                                        'crypto') ...[
                                      _buildCurrencyField(),
                                      _buildFormField(
                                        languageService.tr(
                                          'kyc_account_holder_name',
                                        ),
                                        _accountHolderController,
                                        onChanged:
                                            (value) =>
                                                controller
                                                    .accountHolderName
                                                    .value = value,
                                      ),
                                    ],

                                    // Dynamic fields based on account type
                                    ..._buildDynamicFields(),

                                    // SizedBox(height: 8.h),

                                    // Proof upload section
                                    _buildProofUploadSection(),

                                    // OTP section
                                    if (controller.isOtpSent.value) ...[
                                      SizedBox(height: 20.h),
                                      _buildOtpField(key: _otpSectionKey),
                                    ],

                                    SizedBox(height: 40.h),
                                  ],
                                ),
                              ),
                            ),
                          ),

                          // Proof upload section (required for all account types)
                          // _buildProofUploadSection(),

                          // Action buttons
                          _buildActionButtons(),
                          SizedBox(height: 24.h),
                        ],
                      ),
                    ),
                  ),
                  // Loading overlay
                  Obx(
                    () =>
                        controller.isLoading.value
                            ? CommonLoadingWidget(
                              message: TranslationUtils.tr('kyc_bank_submitting'),
                              backgroundColor: AppColors.textPrimary.withValues(alpha: 0.5),
                              isFullScreen: true,
                            )
                            : SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          );
    } catch (e) {
      print('Error in KycBankScreen: $e');
      // Fallback UI in case of error
      return Scaffold(
        backgroundColor: AppColors.whiteColor,
        appBar: AppBar(
          backgroundColor: AppColors.whiteColor,
          title: Text(languageService.tr('kyc_withdrawal_title')),
          leading: IconButton(
            icon: Icon(Icons.arrow_back, color: AppColors.textPrimary),
            onPressed: () => Get.back(closeOverlays: true),
          ),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 64, color: AppColors.error),
              SizedBox(height: 16),
              Text(
                languageService.tr('kyc_error_loading'),
                style: TextStyle(fontSize: 16),
              ),
              SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => Get.back(closeOverlays: true),
                child: Text(languageService.tr('kyc_go_back')),
              ),
            ],
          ),
        ),
      );
    }
  }

  // Account Type dropdown field
  Widget _buildAccountTypeField() {
    try {
      return Obx(
        () => Padding(
          padding: EdgeInsets.only(bottom: 16.h),
          child: RTLHelper.rtlTextField(
            readOnly: true,
            onTap: _showAccountTypeOptions,
            controller: TextEditingController(text: _accountTypeFieldText()),
            labelText: '${languageService.tr('kyc_withdrawal_method_type')} *',
            suffixIcon: InkWell(
              onTap: _showAccountTypeOptions,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: RTLHelper.rtlIcon(
                  Icons.keyboard_arrow_down,
                  color: AppColors.icongrey,
                ),
              ),
            ),
            decoration: InputDecoration(
              labelText:
                  '${languageService.tr('kyc_withdrawal_method_type')} *',
              labelStyle: TextStyle(color: AppColors.textGrey),
              floatingLabelStyle: TextStyle(color: AppColors.primary),
            ),
          ),
        ),
      );
    } catch (e) {
      print('Error in _buildAccountTypeField: $e');
      return Container(
        height: 50.h,
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Text(
            TranslationUtils.tr('kyc_bank_screen_error_loading_account_type_field'),
            style: TextStyle(color: AppColors.error),
          ),
        ),
      );
    }
  }

  void _showAccountTypeOptions() {
    if (controller.withdrawalMethods.isEmpty &&
        !controller.isMethodsLoading.value) {
      controller.fetchWithdrawalMethods();
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.background,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40.w,
                  height: 4.h,
                  margin: EdgeInsets.only(top: 12.h),
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(16.w),
                  child: Text(
                    languageService.tr('kyc_withdrawal_method_type'),
                    style: TextStyle(
                      fontSize: 18.sp,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Flexible(
                  child: Obx(() => _buildAccountTypeSheetBody(sheetContext)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAccountTypeSheetBody(BuildContext sheetContext) {
    final methods = controller.withdrawalMethods;
    if (methods.isEmpty && controller.isMethodsLoading.value) {
      return Padding(
        padding: EdgeInsets.all(24.w),
        child: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }
    if (methods.isEmpty && controller.methodsError.value.isNotEmpty) {
      return Padding(
        padding: EdgeInsets.all(24.w),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              controller.methodsError.value,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 14.sp),
            ),
            SizedBox(height: 12.h),
            TextButton(
              onPressed: controller.fetchWithdrawalMethods,
              child: Text(
                languageService.tr('common_retry'),
                style: TextStyle(color: AppColors.primary),
              ),
            ),
          ],
        ),
      );
    }
    if (methods.isEmpty) {
      return Padding(
        padding: EdgeInsets.all(24.w),
        child: Text(
          languageService.tr('common_no_data'),
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textSecondary, fontSize: 14.sp),
        ),
      );
    }

    // Read here so Obx tracks them; itemBuilder runs outside the Obx build.
    final selected = controller.selectedMethod.value;
    final selectedType = controller.selectedAccountType.value.toLowerCase();
    return ListView.builder(
      shrinkWrap: true,
      itemCount: methods.length,
      itemBuilder: (context, index) {
        final method = methods[index];
        final isSelected = _isMethodSelected(method, selected, selectedType);
        final subtitle = _methodSubtitle(method);
        return ListTile(
          enabled: !method.isLocked,
          leading: _WithdrawalMethodIcon(url: method.icon),
          title: Text(
            _methodTitle(method),
            style: TextStyle(
              color:
                  method.isLocked ? AppColors.textGrey : AppColors.textPrimary,
            ),
          ),
          subtitle:
              subtitle == null
                  ? null
                  : Text(
                    subtitle,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.sp,
                    ),
                  ),
          trailing:
              method.isLocked
                  ? Icon(Icons.lock_outline, color: AppColors.textGrey)
                  : isSelected
                  ? Icon(Icons.check, color: AppColors.primary)
                  : null,
          onTap: () {
            controller.selectWithdrawalMethod(method);
            _accountHolderController.clear();
            _cryptoAddressController.clear();
            Navigator.pop(sheetContext);
          },
        );
      },
    );
  }

  /// Matches by `method_slug` when the picked method is still the current
  /// type, otherwise by `method_name` against the selected account type.
  bool _isMethodSelected(
    WithdrawalMethod method,
    WithdrawalMethod? selected,
    String selectedType,
  ) {
    final selectedSlug = selected?.methodSlug ?? '';
    final selectedIsCurrent =
        (selected?.methodName ?? '').toLowerCase() == selectedType;
    if (selectedIsCurrent && selectedSlug.isNotEmpty) {
      return method.methodSlug == selectedSlug;
    }
    return (method.methodName ?? '').toLowerCase() == selectedType;
  }

  String _methodTitle(WithdrawalMethod method) {
    final displayName = method.displayName ?? '';
    if (displayName.isNotEmpty) return displayName;
    return _getMethodTypeLabel(method.methodName ?? '');
  }

  String? _methodSubtitle(WithdrawalMethod method) {
    if (method.isLocked) {
      final reason = method.lockReason ?? '';
      return reason.isEmpty ? null : reason;
    }
    final min = method.minLimit ?? '';
    final max = method.maxLimit ?? '';
    final average = method.averageLabel ?? '';
    final parts = [
      if (min.isNotEmpty && max.isNotEmpty) '$min – $max',
      if (average.isNotEmpty) average,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  String _accountTypeFieldText() {
    final type = controller.selectedAccountType.value;
    if (type.isEmpty) return '';
    final method = controller.selectedMethod.value;
    final methodIsCurrent =
        (method?.methodName ?? '').toLowerCase() == type.toLowerCase();
    final displayName = method?.displayName ?? '';
    if (methodIsCurrent && displayName.isNotEmpty) return displayName;
    return _getMethodTypeLabel(type);
  }

  String _getMethodTypeLabel(String type) {
    switch (type.toLowerCase()) {
      case 'crypto':
        return 'Crypto Currency';
      case 'local':
        return 'Local Transfer';
      case 'bank':
        return 'Bank Transfer';
      case 'upi':
        return 'UPI';
      default:
        if (type.isEmpty) return type;
        return type[0].toUpperCase() + type.substring(1);
    }
  }

  // Currency field
  Widget _buildCurrencyField() {
    try {
      return Padding(
        padding: EdgeInsets.only(bottom: 16.h),
        child: RTLHelper.rtlTextField(
          readOnly: true,
          controller: TextEditingController(
            text: 'USD',
          ),
          labelText: TranslationUtils.tr('kyc_bank_screen_currency'),
          // suffixIcon: Padding(
          //   padding: const EdgeInsets.symmetric(horizontal: 14),
          //   child: RTLHelper.rtlIcon(
          //     Icons.lock,
          //     color: AppColors.textGrey,
          //     size: 18,
          //   ),
          // ),
          decoration: InputDecoration(
            labelText: TranslationUtils.tr('kyc_bank_screen_currency'),
            labelStyle: TextStyle(color: AppColors.textGrey),
            floatingLabelStyle: TextStyle(color: AppColors.primary),
          ),
        ),
      );
    } catch (e) {
      print('Error in _buildCurrencyField: $e');
      return Container(
        height: 50.h,
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Text(
            TranslationUtils.tr('kyc_bank_screen_error_loading_currency_field'),
            style: TextStyle(color: AppColors.error),
          ),
        ),
      );
    }
  }

  // Dynamic fields based on account type
  List<Widget> _buildDynamicFields() {
    try {
      return [
        // Animated container for smooth transitions
        AnimatedContainer(
          duration: Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          child: Column(children: _getFieldsForAccountType()),
        ),
      ];
    } catch (e) {
      print('Error in _buildDynamicFields: $e');
      return [
        Container(
          padding: EdgeInsets.all(20.w),
          child: Text(
            TranslationUtils.tr('kyc_bank_screen_error_loading_form_fields'),
            style: TextStyle(
              fontSize: 14.sp,
              color: AppColors.error,
              fontStyle: FontStyle.italic,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ];
    }
  }

  // Get fields based on selected account type (API method_name)
  List<Widget> _getFieldsForAccountType() {
    switch (controller.accountTypeCategory) {
      case 'bank':
        return _buildBankFields();
      case 'crypto':
        return _buildCryptoFields();
      case 'upi':
        return _buildUpiFields();
      default:
        return [
          Container(
            padding: EdgeInsets.all(20.w),
            child: Text(
              TranslationUtils.tr('kyc_bank_screen_please_select_an_account_type_to'),
              style: TextStyle(
                fontSize: 14.sp,
                color: AppColors.textSecondary,
                fontStyle: FontStyle.italic,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ];
    }
  }

  // Bank fields
  List<Widget> _buildBankFields() {
    return [
      // Bank section header
      // _buildSectionHeader("Bank Details", Icons.account_balance),
      _buildFormField(
        languageService.tr('kyc_bank_name'),
        _beneficiaryBankController,
        onChanged: (value) => controller.bankName.value = value,
        // icon: Icons.account_balance,
      ),
      // IFSC/IBAN Radio Selection
      // _buildIfscIbanRadioSelection(),
      // SizedBox(height: 16.h),
      _buildIfscIbanField(),
      _buildAccountNumberField(
        languageService.tr('kyc_bank_account_number'),
        _accountNumberController,
        onChanged: (value) => controller.bankAccountNumber.value = value,
        isFirstField: true,
      ),
      _buildAccountNumberField(
        languageService.tr('kyc_confirm_bank_account_number'),
        _confirmAccountNumberController,
        onChanged: (value) => controller.confirmBankAccountNumber.value = value,
        isFirstField: false,
      ),
      _buildFormField(
        languageService.tr('kyc_bank_swift_code'),
        _swiftCodeController,
        onChanged: (value) => controller.bankSwiftCode.value = value,
        // icon: Icons.code,
      ),
    ];
  }

  // Crypto fields
  List<Widget> _buildCryptoFields() {
    return [
      _buildCryptoHolderNameField(),
      _buildCryptoNetworkField(),
      _buildFormField(
        languageService.tr('kyc_crypto_address'),
        _cryptoAddressController,
        onChanged: (value) => controller.cryptoAddress.value = value,
        keyboardType: TextInputType.text,
        hintText: TranslationUtils.tr('kyc_bank_screen_enter_crypto_wallet_address'),
      ),
    ];
  }

  Widget _buildCryptoHolderNameField() {
    return Padding(
      padding: EdgeInsets.only(bottom: 16.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RTLHelper.rtlTextField(
            controller: _accountHolderController,
            onChanged: (value) => controller.accountHolderName.value = value,
            labelText: languageService.tr('kyc_crypto_holder_name'),
            hintText: languageService.tr('kyc_crypto_holder_name_hint'),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r"[a-zA-Z\s\-'.]")),
            ],
            decoration: InputDecoration(
              labelText: languageService.tr('kyc_crypto_holder_name'),
              hintText: languageService.tr('kyc_crypto_holder_name_hint'),
              labelStyle: TextStyle(color: AppColors.textGrey),
              floatingLabelStyle: TextStyle(color: AppColors.primary),
              hintStyle: TextStyle(color: AppColors.textGrey),
            ),
          ),
          SizedBox(height: 6.h),
          Text(
            languageService.tr('kyc_crypto_holder_name_helper'),
            style: TextStyle(fontSize: 12.sp, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildCryptoNetworkField() {
    return Padding(
      padding: EdgeInsets.only(bottom: 16.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Obx(
            () => RTLHelper.rtlTextField(
              readOnly: true,
              onTap: _showCryptoNetworkOptions,
              controller: TextEditingController(
                text:
                    controller.selectedCryptoNetworkLabel.isEmpty
                        ? languageService.tr('kyc_select_network')
                        : controller.selectedCryptoNetworkLabel,
              ),
              labelText: languageService.tr('kyc_crypto_network'),
              suffixIcon: InkWell(
                onTap: _showCryptoNetworkOptions,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: RTLHelper.rtlIcon(
                    Icons.keyboard_arrow_down,
                    color: AppColors.icongrey,
                  ),
                ),
              ),
              decoration: InputDecoration(
                labelText: languageService.tr('kyc_crypto_network'),
                labelStyle: TextStyle(color: AppColors.textGrey),
                floatingLabelStyle: TextStyle(color: AppColors.primary),
              ),
            ),
          ),
          SizedBox(height: 6.h),
          Text(
            languageService.tr('kyc_crypto_network_helper'),
            style: TextStyle(fontSize: 12.sp, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  void _showCryptoNetworkOptions() {
    final networks = controller.availableCryptoNetworks;
    if (networks.isEmpty) {
      if (Get.isRegistered<AppNotificationController>()) {
        Get.find<AppNotificationController>().showError(
          message: TranslationUtils.tr('kyc_bank_screen_no_crypto_networks_available_for_this'),
        );
      }
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40.w,
                height: 4.h,
                margin: EdgeInsets.only(top: 12.h),
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(16.w),
                child: Text(
                  languageService.tr('kyc_select_network'),
                  style: TextStyle(
                    fontSize: 18.sp,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              ...networks.map((network) {
                final slug = network.slug ?? '';
                final label = network.label ?? slug;
                return ListTile(
                  title: Text(label, style: TextStyle(color: AppColors.textPrimary)),
                  trailing:
                      controller.selectedCryptoNetwork.value == slug
                          ? Icon(Icons.check, color: AppColors.primary)
                          : null,
                  onTap: () {
                    controller.setCryptoNetwork(slug);
                    Navigator.pop(context);
                  },
                );
              }),
              SizedBox(height: 8.h),
            ],
          ),
        );
      },
    );
  }

  // UPI fields
  List<Widget> _buildUpiFields() {
    return [
      // UPI section header
      _buildFormField(
        languageService.tr('kyc_upi_address'),
        _upiAddressController,
        onChanged: (value) => controller.upiAddress.value = value,
        // icon: Icons.payment,
        keyboardType: TextInputType.text,
      ),
    ];
  }

  // Proof upload section
  Widget _buildProofUploadSection() {
    return Obx(() {
      // Hidden / optional / required comes from the broker's proof settings.
      if (!controller.isProofShown) return const SizedBox.shrink();
      final isCrypto = controller.accountTypeCategory == 'crypto';
      final String label;
      if (!controller.isProofRequired) {
        label = languageService.tr('kyc_add_proof_optional');
      } else if (isCrypto) {
        label = languageService.tr('kyc_crypto_proof');
      } else {
        label = languageService.tr('kyc_add_proof');
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 14.sp,
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
          ),
          SizedBox(height: 8.h),
          GestureDetector(
            onTap: _showProofOptions,
            child: Container(
              height: 120.h,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.05),
                border: Border.all(
                  color: AppColors.primary,
                  style: BorderStyle.solid,
                ),
                borderRadius: BorderRadius.circular(12.r),
              ),
              child:
                  controller.proofFile.value == null
                      ? Center(
                        child: Icon(
                          Icons.add,
                          size: 32.sp,
                          color: AppColors.primary,
                        ),
                      )
                      : ClipRRect(
                        borderRadius: BorderRadius.circular(12.r),
                        child: Image.file(
                          controller.proofFile.value!,
                          fit: BoxFit.cover,
                          width: double.infinity,
                        ),
                      ),
            ),
          ),
        ],
      );
    });
  }

  // OTP field
  Widget _buildOtpField({Key? key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(languageService.tr('kyc_enter_otp'), style: AppTextStyles.heading),
        SizedBox(height: 16.h),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(6, (index) {
            return SizedBox(
              width: 50.w,
              height: 56.h,
              child:
                  Platform.isAndroid
                      ? _buildOtpBoxAndroid(index)
                      : _buildOtpBox(index),
            );
          }),
        ),
        SizedBox(height: 16.h),
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(16.w),
          margin: EdgeInsets.only(bottom: 16.h),
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(
              color: AppColors.primary.withOpacity(0.3),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.email_outlined, color: AppColors.primary, size: 20.w),
              SizedBox(width: 12.w),
              Expanded(
                child: Text(
                  languageService.tr('kyc_otp_sent_message'),
                  style: TextStyle(
                    fontSize: 14.sp,
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Resend OTP Button
        SizedBox(height: 12.h),
        Align(
          alignment: Alignment.centerRight,
          child: Obx(
            () => TextButton(
              onPressed:
                  controller.canResendOtp
                      ? () {
                        // Resend OTP functionality
                        controller.sendOtp();
                      }
                      : null,
              child: Text(
                controller.isOtpLoading.value
                    ? TranslationUtils.tr('kyc_bank_screen_sending')
                    : controller.isOtpCountdownActive.value
                    ? TranslationUtils.trArgs('kyc_bank_screen_resend_otp_in', {'value': '${controller.getFormattedCountdown()}'})
                    : TranslationUtils.tr('trader_transfer_resend_otp'),
                style: TextStyle(
                  fontSize: 14.sp,
                  color:
                      controller.canResendOtp
                          ? AppColors.primary
                          : AppColors.textGrey,
                  fontWeight: FontWeight.w600,
                  decoration:
                      controller.canResendOtp
                          ? TextDecoration.underline
                          : TextDecoration.none,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // Build OTP box for iOS
  Widget _buildOtpBox(int index) {
    return TextField(
      controller: _otpControllers[index],
      focusNode: _otpFocusNodes[index],
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      maxLength: index == 0 ? 6 : 1,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(index == 0 ? 6 : 1),
      ],
      style: TextStyle(
        fontSize: 20.sp,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
        height: 1.2,
      ),
      decoration: InputDecoration(
        counterText: '',
        contentPadding: EdgeInsets.symmetric(vertical: 16.h),
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.primary, width: 2),
        ),
      ),
      onChanged: (value) {
        if (value.length > 1 && value.length <= 6) {
          // Handle paste - distribute digits across fields
          final otp = value.padRight(6, '');
          for (int i = 0; i < 6; i++) {
            _otpControllers[i].text = i < otp.length ? otp[i] : '';
            _previousOtpValues[i] = i < otp.length ? otp[i] : '';
          }
          if (otp.length == 6) {
            _otpFocusNodes[5].requestFocus();
          } else if (otp.length >
              _otpControllers.indexWhere((c) => c.text.isEmpty)) {
            _otpFocusNodes[otp.length - 1].requestFocus();
          }
          _updateOtpValue();
        } else if (value.length == 1 && index < 5) {
          // Move to next box when a digit is entered
          _previousOtpValues[index] = value;
          _otpFocusNodes[index + 1].requestFocus();
          _updateOtpValue();
        } else if (value.isEmpty && index > 0) {
          // Move to previous box when backspace clears the current box
          _previousOtpValues[index] = '';
          _otpFocusNodes[index - 1].requestFocus();
          _updateOtpValue();
        } else if (value.isEmpty && index == 0) {
          // Clear all fields and reset focus to first box if first box is cleared
          for (int i = 0; i < 6; i++) {
            _otpControllers[i].clear();
            _previousOtpValues[i] = '';
          }
          _otpFocusNodes[0].requestFocus();
          _updateOtpValue();
        } else if (value.length == 1 && index == 5) {
          _previousOtpValues[index] = value;
          _updateOtpValue();
        }
      },
      onTap: () {
        // When user taps on a box, select all text for easy replacement
        if (_otpControllers[index].text.isNotEmpty) {
          _otpControllers[index].selection = TextSelection(
            baseOffset: 0,
            extentOffset: _otpControllers[index].text.length,
          );
        }
      },
    );
  }

  // Build OTP box for Android with RawKeyboardListener for backspace handling
  Widget _buildOtpBoxAndroid(int index) {
    final keyboardFocusNode = FocusNode();

    return index == 0
        ? TextField(
          controller: _otpControllers[index],
          focusNode: _otpFocusNodes[index],
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 6, // Allow paste of full OTP in first field
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          style: TextStyle(
            fontSize: 20.sp,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
            height: 1.2,
          ),
          decoration: InputDecoration(
            counterText: '',
            contentPadding: EdgeInsets.symmetric(vertical: 16.h),
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: AppColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: AppColors.primary, width: 2),
            ),
          ),
          onChanged: (value) {
            if (value.length > 1 && value.length <= 6) {
              // Handle paste - distribute digits across fields
              final otp = value.padRight(6, '');
              for (int i = 0; i < 6; i++) {
                _otpControllers[i].text = i < otp.length ? otp[i] : '';
                _previousOtpValues[i] = i < otp.length ? otp[i] : '';
              }
              if (otp.length == 6) {
                _otpFocusNodes[5].requestFocus();
              } else if (otp.length >
                  _otpControllers.indexWhere((c) => c.text.isEmpty)) {
                _otpFocusNodes[otp.length - 1].requestFocus();
              }
              _updateOtpValue();
            } else if (value.length == 1 && index < 5) {
              _previousOtpValues[index] = value;
              _otpFocusNodes[index + 1].requestFocus();
              _updateOtpValue();
            }
          },
          onTap: () {
            if (_otpControllers[index].text.isNotEmpty) {
              _otpControllers[index].selection = TextSelection(
                baseOffset: 0,
                extentOffset: _otpControllers[index].text.length,
              );
            }
          },
        )
        : RawKeyboardListener(
          focusNode: keyboardFocusNode,
          onKey: (event) {
            if (event is RawKeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.backspace &&
                _otpControllers[index].text.isEmpty &&
                index > 0) {
              // Handle backspace on empty field - move to previous field
              _otpFocusNodes[index - 1].requestFocus();
            }
          },
          child: TextField(
            controller: _otpControllers[index],
            focusNode: _otpFocusNodes[index],
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 1,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(1),
            ],
            style: TextStyle(
              fontSize: 20.sp,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
              height: 1.2,
            ),
            decoration: InputDecoration(
              counterText: '',
              contentPadding: EdgeInsets.symmetric(vertical: 16.h),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: AppColors.primary, width: 2),
              ),
            ),
            onChanged: (value) {
              if (value.isNotEmpty && index < 5) {
                _previousOtpValues[index] = value;
                _otpFocusNodes[index + 1].requestFocus();
                _updateOtpValue();
              } else if (value.isEmpty && index > 0) {
                // Move to previous box when backspace clears the current box
                _previousOtpValues[index] = '';
                _otpFocusNodes[index - 1].requestFocus();
                _updateOtpValue();
              } else if (value.isNotEmpty && index == 5) {
                _previousOtpValues[index] = value;
                _updateOtpValue();
              }
            },
            onTap: () {
              if (_otpControllers[index].text.isNotEmpty) {
                _otpControllers[index].selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: _otpControllers[index].text.length,
                );
              }
            },
          ),
        );
  }

  void _updateOtpValue() {
    // Join all OTP digits and update controller
    final otp = _otpControllers.map((controller) => controller.text).join();
    controller.otp.value = otp;
  }

  // Action buttons
  Widget _buildActionButtons() {
    return Obx(
      () => ElevatedButton(
        onPressed:
            controller.isOtpLoading.value || controller.isLoading.value
                ? null
                : () {
                  // Dismiss keyboard when submit button is tapped
                  FocusScope.of(context).unfocus();

                  if (controller.isOtpSent.value) {
                    controller.submitWithdrawal();
                  } else {
                    // Validate account numbers before sending OTP
                    if (controller.requiresBankAccountValidation) {
                      if (_validateAccountNumbers()) {
                        controller.sendOtp();
                      } else {
                        // Show error message using AppNotificationController
                        if (Get.isRegistered<AppNotificationController>()) {
                          Get.find<AppNotificationController>().showError(
                            message: TranslationUtils.tr('kyc_bank_controller_bank_account_numbers_do_not_match'),
                            title: TranslationUtils.tr('kyc_bank_screen_validation_error'),
                          );
                        }
                      }
                    } else {
                      controller.sendOtp();
                    }
                  }
                },
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12.r),
          ),
          padding: EdgeInsets.zero,
        ),
        child:
            controller.isOtpLoading.value || controller.isLoading.value
                ? ButtonLoadingWidget(size: 20.0, color: AppColors.whiteColor)
                : Text(
                  controller.isOtpSent.value ? TranslationUtils.tr('common_submit') : TranslationUtils.tr('forgot_password_send_otp'),
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w600,
                    color: AppColors.whiteColor,
                  ),
                ),
      ),
    );
  }

  Widget _buildRelationShipTypeField() {
    try {
      return Padding(
        padding: EdgeInsets.only(bottom: 16.h),
        child: RTLHelper.rtlTextField(
          readOnly: true,
          onTap: _showRelationShipBottomSheet,
          controller: TextEditingController(
            text: controller.selectedRelationship.value,
          ),
          labelText: TranslationUtils.tr('kyc_bank_screen_relationship'),
          suffixIcon: InkWell(
            onTap: _showRelationShipBottomSheet,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: RTLHelper.rtlIcon(
                Icons.keyboard_arrow_down,
                color: AppColors.icongrey,
              ),
            ),
          ),
          decoration: InputDecoration(
            labelText: TranslationUtils.tr('kyc_bank_screen_relationship'),
            labelStyle: TextStyle(color: AppColors.textGrey),
            floatingLabelStyle: TextStyle(color: AppColors.primary),
          ),
        ),
      );
    } catch (e) {
      print('Error in _buildAccountTypeField: $e');
      return Container(
        height: 50.h,
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Text(
            TranslationUtils.tr('kyc_bank_screen_error_loading_fields'),
            style: TextStyle(color: AppColors.error),
          ),
        ),
      );
    }
  }

  void _showRelationShipBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.background,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.5,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40.w,
                  height: 4.h,
                  margin: EdgeInsets.only(top: 12.h),
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(16.w),
                  child: Text(
                    TranslationUtils.tr('kyc_bank_screen_select_relationship'),
                    style: TextStyle(
                      fontSize: 18.sp,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: controller.relationShips.length,
                    itemBuilder: (context, index) {
                      final type = controller.relationShips[index];
                      return ListTile(
                        title: Text(type, style: TextStyle(color: AppColors.textPrimary)),
                        trailing:
                            controller.selectedRelationship.value == type
                                ? Icon(Icons.check, color: AppColors.primary)
                                : null,
                        onTap: () {
                          controller.setRelationShip(type);
                          Navigator.pop(context);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Helper for IFSC/IBAN type selection only
  void _showIfscIbanTypeSelection() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.background,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.4,
            ),
            child: Padding(
              padding: EdgeInsets.all(16.w),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40.w,
                    height: 4.h,
                    margin: EdgeInsets.only(bottom: 16.h),
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Text(
                    TranslationUtils.tr('kyc_bank_screen_select_code_type'),
                    style: TextStyle(
                      fontSize: 18.sp,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 20.h),

                  // IBAN Option
                  ListTile(
                    title: Text(
                      'IBAN',
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),

                    onTap: () {
                      controller.setOptRadio('IBAN');
                      Navigator.pop(context);
                    },
                  ),

                  // IFSC Option
                  ListTile(
                    title: Text(
                      'IFSC',
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),

                    onTap: () {
                      controller.setOptRadio('IFSC');
                      Navigator.pop(context);
                    },
                  ),

                  SizedBox(height: 10.h),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // Pick image from gallery
  Future<void> _pickImageFromGallery() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        allowCompression: true,
      );

      if (result != null && result.files.single.path != null) {
        File imageFile = File(result.files.single.path!);
        // Compress image if needed (max 1.5 MB)
        imageFile = await FileCompressionHelper.compressIfNeeded(imageFile);
        controller.setProofFile(imageFile);
      }
    } catch (e) {
      print('Error picking image from gallery: $e');
      // Show error message using AppNotificationController
      if (Get.isRegistered<AppNotificationController>()) {
        Get.find<AppNotificationController>().showError(
          message: TranslationUtils.tr('kyc_bank_screen_failed_to_pick_image_from_gallery'),
          title: TranslationUtils.tr('create_account_error'),
        );
      }
    }
  }

  void _showProofOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Wrap(
            children: [
              Container(
                width: 40.w,
                height: 4.h,
                margin: EdgeInsets.only(top: 12.h, left: (MediaQuery.of(context).size.width - 40) / 2),
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              SizedBox(height: 16.h),
              ListTile(
                leading: Icon(Icons.camera_alt, color: AppColors.textPrimary),
                title: Text(languageService.tr('kyc_take_photo'), style: TextStyle(color: AppColors.textPrimary)),
                onTap: () async {
                  Navigator.pop(context);
                  await controller.startCamera();
                },
              ),
              ListTile(
                leading: Icon(Icons.photo_library, color: AppColors.textPrimary),
                title: Text(languageService.tr('kyc_select_from_gallery'), style: TextStyle(color: AppColors.textPrimary)),
                onTap: () async {
                  Navigator.pop(context);
                  await _pickImageFromGallery();
                },
              ),
              ListTile(
                leading: Icon(Icons.attach_file, color: AppColors.textPrimary ),
                title: Text(languageService.tr('kyc_attach_from_documents'), style: TextStyle(color: AppColors.textPrimary)),
                onTap: () async {
                  final result = await FilePicker.platform.pickFiles(
                    type: FileType.any,
                  );
                  if (result != null && result.files.single.path != null) {
                    File imageFile = File(result.files.single.path!);
                    imageFile = await FileCompressionHelper.compressIfNeeded(
                      imageFile,
                    );
                    controller.setProofFile(imageFile);
                  }
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  // IFSC/IBAN Field with two separate fields
  Widget _buildIfscIbanField() {
    return Padding(
      padding: EdgeInsets.only(bottom: 16.h),
      child: Column(
        children: [
          // Left field - IBAN/IFSC selection
          Obx(
            () => RTLHelper.rtlTextField(
              readOnly: true,
              onTap: _showIfscIbanTypeSelection,
              controller: TextEditingController(
                text: controller.optRadio.value,
              ),
              labelText: 'IBAN/IFSC',
              suffixIcon: InkWell(
                onTap: _showIfscIbanTypeSelection,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: RTLHelper.rtlIcon(
                    Icons.keyboard_arrow_down,
                    color: AppColors.icongrey,
                  ),
                ),
              ),
              decoration: InputDecoration(
                labelText: 'IBAN/IFSC',
                labelStyle: TextStyle(color: AppColors.textGrey),
                floatingLabelStyle: TextStyle(color: AppColors.primary),
              ),
            ),
          ),
          SizedBox(height: 16.h),
          // Right field - Code input. IFSC codes can be verified through
          // `utility/ifsc-code`, which also fills in the bank name.
          Obx(() {
            final isIfsc = controller.optRadio.value == 'IFSC';
            final verifying = controller.isVerifyingIfsc.value;
            return Directionality(
              textDirection: TextDirection.ltr,
              child: RTLHelper.rtlTextField(
                controller: _ifscIbanCodeController,
                onChanged: (value) {
                  controller.ifscIbanCode.value = value;
                  controller.ifscBranchInfo.value = '';
                },
                labelText: TranslationUtils.tr('kyc_bank_screen_code'),
                hintText: isIfsc ? TranslationUtils.tr('kyc_bank_screen_enter_ifsc_code') : TranslationUtils.tr('kyc_bank_screen_enter_iban_code'),
                suffixIcon: !isIfsc
                    ? null
                    : TextButton(
                        onPressed: verifying ? null : _verifyIfsc,
                        child: verifying
                            ? SizedBox(
                                width: 14.w,
                                height: 14.w,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.primary,
                                ),
                              )
                            : Text(languageService.tr('kyc_bank_ifsc_verify')),
                      ),
                decoration: InputDecoration(
                  labelText: TranslationUtils.tr('kyc_bank_screen_code'),
                  labelStyle: TextStyle(color: AppColors.textGrey),
                  floatingLabelStyle: TextStyle(color: AppColors.primary),
                  hintStyle: TextStyle(color: AppColors.textGrey),
                ),
              ),
            );
          }),
          Obx(() {
            final info = controller.ifscBranchInfo.value;
            if (info.isEmpty || controller.optRadio.value != 'IFSC') {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: EdgeInsets.only(top: 6.h),
              child: Row(
                children: [
                  Icon(Icons.check_circle, size: 14.sp, color: AppColors.success),
                  SizedBox(width: 6.w),
                  Expanded(
                    child: Text(
                      info,
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Future<void> _verifyIfsc() async {
    FocusScope.of(context).unfocus();
    final bank = await controller.verifyIfscCode();
    if (bank == null || !mounted) return;
    _beneficiaryBankController.text = bank;
  }

  Widget _buildFormField(
    String label,
    TextEditingController controller, {
    Function(String)? onChanged,
    TextInputType? keyboardType,
    IconData? icon,
    bool obscureText = false,
    String? hintText,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: 16.h),
      child: RTLHelper.rtlTextField(
        controller: controller,
        onChanged: onChanged,
        keyboardType: keyboardType,
        labelText: label,
        hintText: hintText,
        obscureText: obscureText,
        inputFormatters: inputFormatters,
        prefixIcon:
            icon != null
                ? RTLHelper.rtlIcon(
                  icon,
                  color: AppColors.primary.withOpacity(0.7),
                  size: 20,
                )
                : null,
        decoration: InputDecoration(
          labelText: label,
          hintText: hintText,
          labelStyle: TextStyle(color: AppColors.textGrey),
          floatingLabelStyle: TextStyle(color: AppColors.primary),
          hintStyle: hintText != null ? TextStyle(color: AppColors.textGrey) : null,
        ),
      ),
    );
  }

  // Custom account number field with validation
  Widget _buildAccountNumberField(
    String label,
    TextEditingController controller, {
    Function(String)? onChanged,
    bool isFirstField = true,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: 16.h),
      child: Obx(
        () => RTLHelper.rtlTextField(
          controller: controller,
          onChanged: (value) {
            onChanged?.call(value);
            _validateAccountNumbers();
          },
          keyboardType: TextInputType.number,
          labelText: label,
          obscureText: isFirstField ? _showAccountNumber1 : _showAccountNumber2,
          suffixIcon: IconButton(
            onPressed: () {
              setState(() {
                if (isFirstField) {
                  _showAccountNumber1 = !_showAccountNumber1;
                } else {
                  _showAccountNumber2 = !_showAccountNumber2;
                }
              });
            },
            icon: Icon(
              (isFirstField ? _showAccountNumber1 : _showAccountNumber2)
                  ? Icons.visibility
                  : Icons.visibility_off,
              color: AppColors.primary.withOpacity(0.7),
            ),
          ),
          decoration: InputDecoration(
            labelText: label,
            labelStyle: TextStyle(color: AppColors.textGrey),
            floatingLabelStyle: TextStyle(
              color:
                  _showValidationError.value ? AppColors.error : AppColors.primary,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color:
                    _showValidationError.value ? AppColors.error : AppColors.border,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color:
                    _showValidationError.value ? AppColors.error : AppColors.border,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color:
                    _showValidationError.value ? AppColors.error : AppColors.primary,
                width: 2,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppColors.error),
            ),
          ),
        ),
      ),
    );
  }

  // Validate account numbers when Send OTP is clicked
  bool _validateAccountNumbers() {
    final accountNumber = _accountNumberController.text.trim();
    final confirmAccountNumber = _confirmAccountNumberController.text.trim();

    if (accountNumber.isEmpty || confirmAccountNumber.isEmpty) {
      _showValidationError.value = true;
      _accountNumbersMatch.value = false;
      return false;
    }

    if (accountNumber == confirmAccountNumber) {
      _showValidationError.value = false;
      _accountNumbersMatch.value = true;
      return true;
    } else {
      _showValidationError.value = true;
      _accountNumbersMatch.value = false;
      return false;
    }
  }
}

class _CurrencySelectionBottomSheet extends StatefulWidget {
  final KycBankController controller;

  const _CurrencySelectionBottomSheet({required this.controller});

  @override
  State<_CurrencySelectionBottomSheet> createState() =>
      _CurrencySelectionBottomSheetState();
}

class _CurrencySelectionBottomSheetState
    extends State<_CurrencySelectionBottomSheet> {
  late TextEditingController searchController;
  late List<String> filteredCurrencies;

  @override
  void initState() {
    super.initState();
    searchController = TextEditingController();
    filteredCurrencies = List.from(widget.controller.currencies);
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  void _filterCurrencies(String value) {
    setState(() {
      if (value.length < 2) {
        filteredCurrencies = List.from(widget.controller.currencies);
      } else {
        filteredCurrencies =
            widget.controller.currencies
                .where(
                  (currency) =>
                      currency.toUpperCase().contains(value.toUpperCase()),
                )
                .toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final keyboardHeight = mediaQuery.viewInsets.bottom;
    final screenHeight = mediaQuery.size.height;
    final safeAreaTop = mediaQuery.padding.top;
    final safeAreaBottom = mediaQuery.padding.bottom;

    final availableHeight =
        screenHeight - safeAreaTop - safeAreaBottom - keyboardHeight;

    final heightPercentage = keyboardHeight > 0 ? 0.75 : 0.65;
    final maxHeight = (availableHeight * heightPercentage).clamp(
      300.0,
      availableHeight - 20,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardHeight),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight, minHeight: 300.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              width: 40.w,
              height: 4.h,
              margin: EdgeInsets.only(top: 12.h),
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(16.w),
              child: Text(
                TranslationUtils.tr('kyc_bank_screen_select_currency'),
                style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
              ),
            ),
            // Search field
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w),
              child: TextField(
                controller: searchController,
                style: TextStyle(color: AppColors.textPrimary),
                onChanged: _filterCurrencies,
                decoration: InputDecoration(
                  hintText: TranslationUtils.tr('kyc_bank_screen_search_currency'),
                  hintStyle: TextStyle(color: AppColors.textGrey),
                  prefixIcon: Icon(Icons.search, color: AppColors.textGrey),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: AppColors.primary, width: 2),
                  ),
                  fillColor: AppColors.surface,
                  filled: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 16.w,
                    vertical: 12.h,
                  ),
                ),
              ),
            ),
            SizedBox(height: 8.h),
            // Currency list
            Flexible(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final headerSpace = (16.w * 2) + (18.sp * 1.2) + 60.h + 8.h;
                  final listHeight = (constraints.maxHeight - headerSpace)
                      .clamp(150.0, constraints.maxHeight);

                  return SizedBox(
                    height: listHeight > 0 ? listHeight : 200.0,
                    child: ListView.builder(
                      shrinkWrap: false,
                      physics: AlwaysScrollableScrollPhysics(),
                      itemCount: filteredCurrencies.length,
                      itemBuilder: (context, index) {
                        final currency = filteredCurrencies[index];
                        return ListTile(
                          title: Text(currency, style: TextStyle(color: AppColors.textPrimary)),
                          trailing:
                              widget.controller.selectedCurrency.value ==
                                      currency
                                  ? Icon(Icons.check, color: AppColors.primary)
                                  : null,
                          onTap: () {
                            widget.controller.setCurrency(currency);
                            Navigator.pop(context);
                          },
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
