import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/svg.dart';
import 'package:get/get.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_state_manager/src/rx_flutter/rx_obx_widget.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/widgets/custom_toast.dart';
import 'package:http/http.dart' as http;

import '../../../../constants/color.dart';
import '../../../../controllers/finance/deposit_instrction_controller.dart';
import '../../../../services/api_service.dart';
import '../../../../services/language_service.dart';
import '../../../../services/secure_storage_service.dart';
import '../../../../widgets/common_loading_widget.dart';
import '../../../../routes/app_pages.dart';
import 'widgets/dynamic_gateway_deposit_form.dart';

class DepositInstructionScreen extends StatefulWidget {
  final Map<String, dynamic> object;
  final String amountString;
  /// USD amount (6 dp) sent to redirect gateways; falls back to [amountString].
  final String? receiveAmountString;
  final String selectedMT5AccountID;
  final String currency;
  final bool fromBonus;

  const DepositInstructionScreen({
    super.key,
    required this.object,
    required this.amountString,
    this.receiveAmountString,
    required this.selectedMT5AccountID,
    this.currency = 'USD',
    this.fromBonus = false,
  });

  @override
  State<DepositInstructionScreen> createState() =>
      _DepositInstructionScreenState();
}

class _DepositInstructionScreenState extends State<DepositInstructionScreen> {
  late final String titleString;

  final DepositInstructionController controller = Get.put(
    DepositInstructionController(),
  );
  final ApiService apiService = Get.put(ApiService());
  late final Map<String, dynamic>? bankDetail;
  late final LanguageService languageService;

  final TextEditingController transactionNumberController =
      TextEditingController();

  // Convert network key to pretty display name
  String _formatNetworkName(String key) {
    final names = {
      'trc20': 'TRC-20 (TRON)',
      'erc20': 'ERC-20 (Ethereum)',
      'bep20': 'BEP-20 (BSC)',
      'polygon': 'Polygon (MATIC)',
    };
    return names[key.toLowerCase()] ?? key.toUpperCase();
  }

  // Get currency label for network (for safety warning)
  String _getNetworkCurrency(String key) {
    final currencies = {
      'trc20': 'USDT-TRC20',
      'erc20': 'USDT-ERC20',
      'bep20': 'USDT-BEP20',
      'polygon': 'USDT-POLYGON',
    };
    return currencies[key.toLowerCase()] ?? 'USDT';
  }

  // Get QR code path from payment gateway
  String? get qrCodePath {
    try {
      return widget.object['payment_gateway']?['qr_path']?.toString();
    } catch (e) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    languageService = Get.find<LanguageService>();

    bankDetail = widget.object['payment_gateway'];
    // `is_redirect` decides the flow first: every redirect method (Cregis,
    // SafePay, ...) uses the Cregis/external flow regardless of `type`.
    if (_isRedirect) {
      titleString = widget.object['display_name']?.toString() ?? 'Cregis';
      controller.redirectGatewayName =
          widget.object['display_name']?.toString() ?? '';
      _initCregisNetworks();
    } else if (_dynamicGatewaySlug.isNotEmpty) {
      titleString = widget.object['display_name']?.toString() ??
          TranslationUtils.tr('general_deposit');
    } else if (widget.object['type'].toString().toLowerCase() == 'bank') {
      titleString = TranslationUtils.tr('deposit_instruction_screen_bank_transfer');
    } else if (widget.object['type'].toString().toLowerCase() == 'local') {
      titleString = TranslationUtils.tr('deposit_instruction_screen_local_transfer');
    } else if (widget.object['type'].toString().toLowerCase() == 'crypto') {
      titleString = widget.object['title']?.toString() ?? TranslationUtils.tr('instruments_crypto');
    } else {
      titleString = 'UPI';
    }
  }

  late final bool _isRedirect = _resolveIsRedirect();

  /// The API may send the flag as true, 1, "1" or "true".
  bool _resolveIsRedirect() {
    final value = widget.object['is_redirect'];
    if (value == true || value == 1) return true;
    final text = value?.toString().trim().toLowerCase();
    return text == 'true' || text == '1';
  }

  static const _builtInGatewayTypes = {
    'unipayment', 'local', 'bank', 'upi', 'crypto', '',
  };

  /// Admin-configured gateway slug (web `dynamicGatewaySlug`): the method's
  /// gateway type when it is not one of the built-in flows, else empty.
  late final String _dynamicGatewaySlug = _resolveDynamicGatewaySlug();

  String _resolveDynamicGatewaySlug() {
    if (_isRedirect) return '';
    final paymentGateway = widget.object['payment_gateway'];
    final gatewayType = [
      widget.object['gateway_type'],
      widget.object['type'],
      paymentGateway is Map ? paymentGateway['type'] : null,
    ].map((v) => v?.toString().trim() ?? '').firstWhere(
          (v) => v.isNotEmpty && v != 'null',
          orElse: () => '',
        );
    final slug = gatewayType.toLowerCase();
    return _builtInGatewayTypes.contains(slug) ? '' : slug;
  }

  /// Only Cregis exposes a crypto network map; other redirect gateways
  /// (e.g. SafePay) skip the network step.
  late final bool _hasNetworkMap = _resolveHasNetworkMap();

  bool _resolveHasNetworkMap() {
    final paymentGateway = widget.object['payment_gateway'];
    final networkMap =
        paymentGateway is Map ? paymentGateway['cregis_network_map'] : null;
    return networkMap is Map && networkMap.isNotEmpty;
  }

  /// Amount sent to redirect gateways: the "You will receive" USD figure.
  String get _redirectAmount =>
      widget.receiveAmountString ?? widget.amountString;

  void _initCregisNetworks() {
    try {
      final networkMap = widget.object['payment_gateway']?['cregis_network_map'];
      if (networkMap != null && networkMap is Map) {
        controller.cregisNetworkMap = Map<String, dynamic>.from(networkMap);
        final keys = networkMap.keys.map((e) => e.toString()).toList();
        controller.cregisNetworks.assignAll(keys);

        // Set default network based on deposit_chain_id from API
        final defaultChainId = widget.object['payment_gateway']?['deposit_chain_id']?.toString();
        if (defaultChainId != null && defaultChainId.isNotEmpty) {
          // Find the network key that matches the default chain_id
          String? matchedNetwork;
          for (final entry in networkMap.entries) {
            final chainId = entry.value['chain_id']?.toString();
            if (chainId == defaultChainId) {
              matchedNetwork = entry.key.toString();
              break;
            }
          }
          controller.selectedCregisNetwork.value = matchedNetwork ?? (keys.isNotEmpty ? keys.first : '');
        } else if (keys.isNotEmpty) {
          controller.selectedCregisNetwork.value = keys.first;
        }
      }
    } catch (e) {
      print('Error initializing Cregis networks: $e');
    }
  }

  // Handle back navigation - go to Trading screen
  void _handleBackNavigation() {
    Get.offAllNamed(Routes.TRADING);
  }

  // Build QR code image widget with authentication
  Widget _buildQRCodeImage() {
    final qrPath = qrCodePath;
    if (qrPath == null || qrPath.isEmpty) {
      return const SizedBox.shrink();
    }

    return FutureBuilder<Uint8List?>(
      future: _loadAuthenticatedImage(qrPath),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            height: 200,
            width: 200,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError || !snapshot.hasData) {
          return Container(
            height: 200,
            width: 200,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Icon(Icons.error_outline, color: AppColors.textGrey),
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.whiteColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border!),
          ),
          child: Image.memory(
            snapshot.data!,
            height: 200,
            width: 200,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return Container(
                height: 200,
                width: 200,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Icon(Icons.error_outline, color: AppColors.textGrey),
                ),
              );
            },
          ),
        );
      },
    );
  }

  // Load image with authentication token
  Future<Uint8List?> _loadAuthenticatedImage(String url) async {
    try {
      final token = await SecureStorageService.getAuthToken();
      final request = http.Request('GET', Uri.parse(url));
      final headers = {
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        'Accept': 'image/*',
      };
      request.headers.addAll(headers);

      // Log request
      final timestamp = DateTime.now().toIso8601String();
      print('═══════════════════════════════════════════════════════════');
      print('📤 DIRECT HTTP REQUEST [$timestamp]');
      print('═══════════════════════════════════════════════════════════');
      print('Method: GET');
      print('URL: $url');
      print('Headers: $headers');
      print('═══════════════════════════════════════════════════════════');

      final streamedResponse = await request.send();
      
      // Log response
      final statusEmoji = streamedResponse.statusCode >= 200 && streamedResponse.statusCode < 300 
          ? '✅' 
          : streamedResponse.statusCode >= 400 
              ? '❌' 
              : '⚠️';
      print('═══════════════════════════════════════════════════════════');
      print('$statusEmoji DIRECT HTTP RESPONSE [$timestamp]');
      print('═══════════════════════════════════════════════════════════');
      print('URL: $url');
      print('Status Code: ${streamedResponse.statusCode}');
      print('Headers: ${streamedResponse.headers}');
      print('═══════════════════════════════════════════════════════════');
      
      if (streamedResponse.statusCode == 200) {
        final bytes = await streamedResponse.stream.toBytes();
        print('Image loaded: ${bytes.length} bytes');
        return bytes;
      } else {
        print('Failed to load QR code image: ${streamedResponse.statusCode}');
        return null;
      }
    } catch (e, stackTrace) {
      final timestamp = DateTime.now().toIso8601String();
      print('═══════════════════════════════════════════════════════════');
      print('❌ DIRECT HTTP ERROR [$timestamp]');
      print('═══════════════════════════════════════════════════════════');
      print('URL: $url');
      print('Error Type: ${e.runtimeType}');
      print('Error Message: $e');
      print('Stack Trace: $stackTrace');
      print('═══════════════════════════════════════════════════════════');
      return null;
    }
  }

  void _showImagePicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (BuildContext ctx) {
        return SafeArea(
          child: Wrap(
            children: <Widget>[
              ListTile(
                leading: Icon(Icons.camera_alt, color: AppColors.textPrimary),
                title: Text(
                  languageService.tr('deposit_instruction_take_photo'),
                  style: TextStyle(color: AppColors.textPrimary),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  controller.startCamera();
                },
              ),
              ListTile(
                leading: Icon(Icons.photo_library, color: AppColors.textPrimary),
                title: Text(
                  languageService.tr('deposit_instruction_choose_from_gallery'),
                  style: TextStyle(color: AppColors.textPrimary),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  controller.pickImageFromGallery();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.object['type'].toString().toLowerCase();
    Widget body;
    if (_isRedirect) {
      body = _buildCregisUI();
    } else if (_dynamicGatewaySlug.isNotEmpty) {
      body = DynamicGatewayDepositForm(
        gatewaySlug: _dynamicGatewaySlug,
        gatewayMethodId: widget.object['deposit_slug']?.toString() ?? '',
        amount: widget.amountString,
        mt5AccountId: widget.selectedMT5AccountID,
      );
    } else if (type == 'bank') {
      body = _buildBankUI();
    } else if (type == 'crypto') {
      body = _buildCryptoUI();
    } else if (type == 'local') {
      body = _buildLocalUI();
    } else if (type == 'unipayment') {
      body = _buildUniPaymentUI();
    } else {
      body = _buildUPI();
    }

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) {
          _handleBackNavigation();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          scrolledUnderElevation: 0,
          backgroundColor: AppColors.backgroundLight,
          elevation: 0,
          leading: Padding(
            padding: EdgeInsets.only(left: 10.w),
            child: IconButton(
              icon: SvgPicture.asset("assets/svg/trade/arro_back.svg",color: AppColors.textPrimary),
              onPressed: _handleBackNavigation,
            ),
          ),
          title: Text(titleString, style: AppTextStyles.screenTitle),
          centerTitle: true,
        ),
        body: Stack(
          children: [
            body,
            // Loading overlay
            Obx(
              () =>
                  controller.isLoading.value
                      ? Positioned.fill(
                        child: Container(
                          color: AppColors.border.withValues(alpha: 0.15),
                          alignment: Alignment.center,
                          child: const CommonLoadingWidget(isFullScreen: true),
                        ),
                      )
                      : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBankUI() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Instruction Section
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: ExpansionTile(
              collapsedBackgroundColor: Colors.transparent,
              backgroundColor: Colors.transparent,
              collapsedShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
                side: BorderSide.none,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
                side: BorderSide.none,
              ),
              title:  Text(
                TranslationUtils.tr('deposit_instruction_screen_instruction'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              childrenPadding: const EdgeInsets.all(16),
              children: [
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_use_bank_details_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_take_screenshot_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_utr_visible_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_upload_screenshot_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_press_submit_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_credited_account_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(TranslationUtils.tr('deposit_instruction_screen_once_reflected_instruction')),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_transaction_limit_instruction'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Bank Name
          if (bankDetail?['bank_name'] != null &&
              bankDetail!['bank_name'].toString().isNotEmpty) ...[
            _buildBankDetailRow(TranslationUtils.tr('bank_list_screen_bank_name'), bankDetail!['bank_name']),
            const SizedBox(height: 16),
          ],

          // Bank Holder Name
          if (bankDetail?['holder_name'] != null &&
              bankDetail!['holder_name'].toString().isNotEmpty) ...[
            _buildBankDetailRow(
              TranslationUtils.tr('deposit_instruction_screen_bank_holder_name'),
              bankDetail!['holder_name'].toString(),
            ),
            const SizedBox(height: 16),
          ],

          // Account Number
          if (bankDetail?['bank_account_no'] != null &&
              bankDetail!['bank_account_no'].toString().isNotEmpty) ...[
            _buildBankDetailRow(
              TranslationUtils.tr('wallet_account_number'),
              bankDetail!['bank_account_no'].toString(),
            ),
            const SizedBox(height: 16),
          ],

          // IFSC Code
          if (bankDetail?['ifsc_iban'] != null &&
              bankDetail!['ifsc_iban'].toString().isNotEmpty) ...[
            _buildBankDetailRow(
              TranslationUtils.tr('deposit_instruction_screen_ifsc_code'),
              bankDetail!['ifsc_iban'].toString(),
            ),
            const SizedBox(height: 24),
          ],

          // Transaction Number TextField
          TextField(
            controller: transactionNumberController,
            decoration: InputDecoration(
              hintText: TranslationUtils.tr('deposit_instruction_screen_transaction_number'),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: AppColors.textGrey),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
          ),

          const SizedBox(height: 24),

          // File Upload Section
          // GestureDetector(
          //   onTap: () => _showImagePicker(context),
          //   child: Center(
          //     child: Container(
          //       width: double.infinity,
          //       padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
          //       decoration: BoxDecoration(
          //         color: AppColors.surface,
          //         borderRadius: BorderRadius.circular(8),
          //         border: Border.all(
          //           color: AppColors.textGrey,
          //           style: BorderStyle.solid,
          //         ),
          //       ),
          //       child: Obx(() {
          //         if (controller.selectedImage.value != null) {
          //           return Image.file(
          //             controller.selectedImage.value!,
          //             height: 120,
          //             fit: BoxFit.cover,
          //           );
          //         } else {
          //           return Column(
          //             children: [
          //               Icon(Icons.cloud_upload_outlined, size: 32, color: AppColors.textGrey),
          //               const SizedBox(height: 12),
          //               Text(
          //                 'Upload file',
          //                 style: TextStyle(fontSize: 16, color: AppColors.textGrey, fontWeight: FontWeight.w500),
          //               ),
          //             ],
          //           );
          //         }
          //       }),
          //     ),
          //   ),
          // ),
          GestureDetector(
            onTap: () => _showImagePicker(context),
            child: Center(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 24,
                ),
                decoration: BoxDecoration(
                  color: AppColors.whiteColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.border!,
                    style: BorderStyle.solid,
                  ),
                ),
                child: Obx(() {
                  if (controller.selectedImage.value != null) {
                    return Image.file(
                      controller.selectedImage.value!,
                      height: 120,
                      fit: BoxFit.cover,
                    );
                  } else {
                    return Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.cloud_upload_outlined,
                            size: 32,
                            color: AppColors.textGrey,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          TranslationUtils.tr('deposit_instruction_screen_upload_file'),
                          style: TextStyle(
                            fontSize: 16,
                            color: AppColors.textGrey,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    );
                  }
                }),
              ),
            ),
          ),
          const SizedBox(height: 32),

          // Submit Button
          _buildContinueButton(),
        ],
      ),
    );
  }

  // Helper for bank detail row
  Widget _buildBankDetailRow(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            color: AppColors.textGrey,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(child: Text(value, style: AppTextStyles.label)),
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
                // Get.snackbar('Copied', '$label copied to clipboard');
                CustomToastService.showSuccess(
                  message: TranslationUtils.trArgs('deposit_instruction_screen_label_copied_to_clipboard', {'label': '$label'}),
                  title: languageService.tr('deposit_instruction_copied'),
                );
              },
              child: Container(
                padding: const EdgeInsets.all(4),
                child: SvgPicture.asset(
                  "assets/svg/more/copy.svg",
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCryptoUI() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Instruction Card
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: ExpansionTile(
              iconColor: AppColors.primary,
              collapsedIconColor: AppColors.primary,
              collapsedBackgroundColor: Colors.transparent,
              backgroundColor: Colors.transparent,
              collapsedShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
                side: BorderSide.none,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
                side: BorderSide.none,
              ),
              title:  Text(
                TranslationUtils.tr('deposit_instruction_screen_instruction'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600,color: AppColors.textPrimary),
              ),
              childrenPadding: const EdgeInsets.all(16),
              children: [
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_upi_qr_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_upi_id_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_enter_amount_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_press_submit_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_credited_company_instruction'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // QR Code Section (if available)
          if (qrCodePath != null && qrCodePath!.isNotEmpty) ...[
            Text(
              TranslationUtils.tr('deposit_instruction_screen_qr_code'),
              style: TextStyle(
                fontSize: 14,
                color: AppColors.textGrey,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Center(child: _buildQRCodeImage()),
            const SizedBox(height: 24),
          ],

          // Address Section
          if (bankDetail?['crypto_address'] != null &&
              bankDetail!['crypto_address'].toString().isNotEmpty) ...[
            Text(
              TranslationUtils.tr('deposit_instruction_screen_deposit_address'),
              style: TextStyle(
                fontSize: 14,
                color: AppColors.textGrey,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.whiteColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border!),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      bankDetail!['crypto_address'].toString(),
                      style:  TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(
                        ClipboardData(
                          text: bankDetail!['crypto_address'].toString(),
                        ),
                      );
                      CustomToastService.showSuccess(
                        message: TranslationUtils.tr('cregis_address_screen_address_copied_to_clipboard'),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      child: SvgPicture.asset(
                        "assets/svg/more/copy.svg",
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],

          // File Upload Section
          GestureDetector(
            onTap: () => _showImagePicker(context),
            child: Center(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 24,
                ),
                decoration: BoxDecoration(
                  color: AppColors.whiteColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.border!,
                    style: BorderStyle.solid,
                  ),
                ),
                child: Obx(() {
                  if (controller.selectedImage.value != null) {
                    return Image.file(
                      controller.selectedImage.value!,
                      height: 120,
                      fit: BoxFit.cover,
                    );
                  } else {
                    return Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.cloud_upload_outlined,
                            size: 32,
                            color: AppColors.textGrey,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          TranslationUtils.tr('deposit_instruction_screen_upload_file'),
                          style: TextStyle(
                            fontSize: 16,
                            color: AppColors.textGrey,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    );
                  }
                }),
              ),
            ),
          ),

          const SizedBox(height: 32),

          // Submit Button
          _buildContinueButton(),
          //
          // Obx(
          //       () =>
          //   controller.isLoading.value
          //       ? Center(child: OverlayLoadingWidget())
          //       : SizedBox.shrink(),
          // ),
        ],
      ),
    );
  }

  Widget _buildUniPaymentUI() {
    return SingleChildScrollView(
      padding: EdgeInsets.all(16.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  languageService.tr('deposit_unipayment_amount'),
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 12.sp,
                    color: AppColors.textSecondary,
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  '\$${widget.amountString}',
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 20.sp,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 8.h),
                Text(
                  languageService.tr('deposit_unipayment_hint'),
                  style: AppTextStyles.bodyText.copyWith(
                    fontSize: 12.sp,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 20.h),
          Obx(() {
            final busy = controller.isLoading.value;
            return SizedBox(
              height: 48.h,
              child: ElevatedButton(
                onPressed: busy
                    ? null
                    : () => controller.submitUniPaymentDeposit(
                          gatewayMethodId:
                              widget.object['deposit_slug']?.toString() ?? '',
                          mt5AccountId: widget.selectedMT5AccountID,
                          amount: widget.amountString,
                        ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.whiteColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: busy
                    ? SizedBox(
                        width: 18.w,
                        height: 18.w,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.whiteColor,
                        ),
                      )
                    : Text(languageService.tr('deposit_unipayment_pay')),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildUPI() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Instruction Card
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: ExpansionTile(
              iconColor: AppColors.primary,
              collapsedIconColor: AppColors.primary,
              collapsedBackgroundColor: Colors.transparent,
              backgroundColor: Colors.transparent,
              collapsedShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
                side: BorderSide.none,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
                side: BorderSide.none,
              ),
              title:  Text(
                TranslationUtils.tr('deposit_instruction_screen_instruction'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600,color: AppColors.textPrimary),
              ),
              childrenPadding: const EdgeInsets.all(16),
              children: [
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_upi_qr_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_upi_id_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_enter_amount_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_press_submit_instruction'),
                ),
                const SizedBox(height: 8),
                _buildInstructionItem(
                  TranslationUtils.tr('deposit_instruction_screen_credited_company_instruction'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // QR Code Section (if available)
          if (qrCodePath != null && qrCodePath!.isNotEmpty) ...[
            Text(
              TranslationUtils.tr('deposit_instruction_screen_qr_code'),
              style: TextStyle(
                fontSize: 14,
                color: AppColors.textGrey,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Center(child: _buildQRCodeImage()),
            const SizedBox(height: 24),
          ],

          // UPI ID Section
          if (bankDetail?['upi_address'] != null &&
              bankDetail!['upi_address'].toString().isNotEmpty) ...[
            _buildBankDetailRow(
              TranslationUtils.tr('deposit_instruction_screen_scan_upi'),
              bankDetail!['upi_address'].toString(),
            ),
            const SizedBox(height: 16),
          ],

          const SizedBox(height: 24),

          // File Upload Section
          GestureDetector(
            onTap: () => _showImagePicker(context),
            child: Center(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 24,
                ),
                decoration: BoxDecoration(
                  color: AppColors.whiteColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.border!,
                    style: BorderStyle.solid,
                  ),
                ),
                child: Obx(() {
                  if (controller.selectedImage.value != null) {
                    return Image.file(
                      controller.selectedImage.value!,
                      height: 120,
                      fit: BoxFit.cover,
                    );
                  } else {
                    return Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.cloud_upload_outlined,
                            size: 32,
                            color: AppColors.textGrey,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          TranslationUtils.tr('deposit_instruction_screen_upload_file'),
                          style: TextStyle(
                            fontSize: 16,
                            color: AppColors.textGrey,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    );
                  }
                }),
              ),
            ),
          ),
          const SizedBox(height: 32),

          // Submit Button
          _buildContinueButton(),
        ],
      ),
    );
  }

  Widget _buildLocalUI() {
    // For now, use same as _buildCryptoUI
    return _buildCryptoUI();
  }

  Widget _buildCregisUI() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Instruction Card
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: ExpansionTile(
              iconColor: AppColors.primary,
              collapsedIconColor: AppColors.primary,
              collapsedBackgroundColor: Colors.transparent,
              backgroundColor: Colors.transparent,
              collapsedShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
                side: BorderSide.none,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
                side: BorderSide.none,
              ),
              title: Text(
                TranslationUtils.tr('deposit_instruction_screen_crypto_deposit'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              childrenPadding: const EdgeInsets.all(16),
              children: [
                if (_hasNetworkMap) ...[
                  _buildInstructionItem(
                    TranslationUtils.tr('deposit_instruction_screen_choose_network_instruction'),
                  ),
                  const SizedBox(height: 8),
                  _buildInstructionItem(
                    TranslationUtils.tr('deposit_instruction_screen_unique_address_instruction'),
                  ),
                ] else
                  _buildInstructionItem(
                    TranslationUtils.tr('deposit_instruction_screen_redirect_instruction'),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Network Selector
          if (_hasNetworkMap) ...[
          Text(
            TranslationUtils.tr('ibm_nav_network'),
            style: TextStyle(
              fontSize: 14,
              color: AppColors.textGrey,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Obx(() {
            final networks = controller.cregisNetworks;
            if (networks.isEmpty) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.whiteColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border!),
                ),
                child: Text(
                  TranslationUtils.tr('deposit_instruction_screen_loading_networks'),
                  style: TextStyle(color: AppColors.textGrey),
                ),
              );
            }
            return GestureDetector(
              onTap: () => _showCregisNetworkDropdown(context),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.whiteColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border!),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        controller.selectedCregisNetwork.value.isEmpty
                            ? TranslationUtils.tr('deposit_instruction_screen_select_network')
                            : _formatNetworkName(controller.selectedCregisNetwork.value),
                        style: TextStyle(
                          fontSize: 16,
                          color: controller.selectedCregisNetwork.value.isEmpty
                              ? AppColors.textGrey
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                    Icon(Icons.arrow_drop_down, color: AppColors.textGrey),
                  ],
                ),
              ),
            );
          }),
          ],

          const SizedBox(height: 24),

          // Safety Warning
          Obx(() {
            if (controller.cregisDepositAddress.value.isEmpty) {
              return const SizedBox.shrink();
            }
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 24),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Colors.red, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      TranslationUtils.trArgs('deposit_instruction_screen_only_send_on_sending_other_assets', {'selected_cregis_network': '${_getNetworkCurrency(controller.selectedCregisNetwork.value)}', 'selected_cregis_network2': '${_formatNetworkName(controller.selectedCregisNetwork.value)}'}),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.red.shade700,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),

          // Address Section
          Obx(() {
            if (controller.cregisCheckoutUrl.value.isNotEmpty) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.primary),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          TranslationUtils.tr('deposit_instruction_screen_payment_page_ready'),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          TranslationUtils.tr('deposit_instruction_screen_tap_confirm_to_open_the_payment'),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textGrey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              );
            }

            if (controller.cregisDepositAddress.value.isEmpty) {
              return const SizedBox.shrink();
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // QR Code if available
                if (controller.cregisQrPath.value.isNotEmpty) ...[
                  Center(
                    child: _buildQRCodeImage(),
                  ),
                  const SizedBox(height: 24),
                ],

                Text(
                  TranslationUtils.tr('deposit_instruction_screen_deposit_address'),
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textGrey,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.whiteColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border!),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          controller.cregisDepositAddress.value,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () {
                          Clipboard.setData(
                            ClipboardData(text: controller.cregisDepositAddress.value),
                          );
                          CustomToastService.showSuccess(
                            message: TranslationUtils.tr('cregis_address_screen_address_copied_to_clipboard'),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          child: SvgPicture.asset(
                            "assets/svg/more/copy.svg",
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
            );
          }),

          // Polling Status Indicator
          Obx(() {
            final status = controller.cregisPollingStatus.value;
            if (status.isEmpty) return const SizedBox.shrink();
            if (status == 'timeout') {
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange),
                ),
                child: Row(
                  children: [
                    Icon(Icons.timer, color: Colors.orange, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        TranslationUtils.tr('deposit_instruction_screen_polling_ended_check_transaction_histo'),
                        style: TextStyle(fontSize: 13, color: Colors.orange.shade800),
                      ),
                    ),
                  ],
                ),
              );
            }
            if (status == 'pending') {
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.blue),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        TranslationUtils.trArgs('deposit_instruction_screen_waiting_for_payment_polling_20', {'cregis_polling_attempt_count': '${controller.cregisPollingAttemptCount}'}),
                        style: TextStyle(fontSize: 13, color: Colors.blue.shade800),
                      ),
                    ),
                  ],
                ),
              );
            }
            return const SizedBox.shrink();
          }),

          const SizedBox(height: 32),

          // Submit Button
          _buildCregisContinueButton(),
        ],
      ),
    );
  }

  void _showCregisNetworkDropdown(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.whiteColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return Obx(() {
          final networks = controller.cregisNetworks;
          return ListView.separated(
            shrinkWrap: true,
            itemCount: networks.length,
            separatorBuilder: (_, __) => Divider(height: 1, color: AppColors.border),
            itemBuilder: (context, index) {
              final network = networks[index];
              final isSelected = controller.selectedCregisNetwork.value == network;
              return InkWell(
                onTap: () {
                  controller.selectedCregisNetwork.value = network;
                  // Clear previous address when network changes
                  controller.cregisDepositAddress.value = '';
                  controller.cregisQrPath.value = '';
                  controller.cregisCheckoutUrl.value = '';
                  Navigator.pop(ctx);
                },
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 16.w,
                    vertical: 12.h,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _formatNetworkName(network),
                          style: TextStyle(
                            fontSize: 15.sp,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (isSelected)
                        Icon(Icons.check, color: AppColors.primary, size: 20),
                    ],
                  ),
                ),
              );
            },
          );
        });
      },
    );
  }

  Widget _buildCregisContinueButton() {
    return Obx(() {
      final hasAddress = controller.cregisDepositAddress.value.isNotEmpty;
      final hasCheckoutUrl = controller.cregisCheckoutUrl.value.isNotEmpty;
      final isGenerating = controller.isAddressLoading.value;
      final isSubmitting = controller.isLoading.value;

      return SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: isGenerating || isSubmitting
              ? null
              : () {
                  if (hasAddress || hasCheckoutUrl) {
                    controller.submitCregisDeposit(
                      gatewayMethodId: widget.object['deposit_slug'],
                      amount: _redirectAmount,
                      mt5AccountId: widget.selectedMT5AccountID,
                    );
                  } else {
                    controller.createCregisDepositAddress(
                      gatewayMethodId: widget.object['deposit_slug'],
                      amount: _redirectAmount,
                      mt5AccountId: widget.selectedMT5AccountID,
                      requireNetwork: _hasNetworkMap,
                      depositApi:
                          widget.object['deposit_api']?.toString() ?? '',
                    );
                  }
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.whiteColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: 0,
            padding: EdgeInsets.zero,
          ),
          child: isGenerating
              ? ButtonLoadingWidget(size: 20.0, color: AppColors.whiteColor)
              : isSubmitting
                  ? ButtonLoadingWidget(size: 20.0, color: AppColors.whiteColor)
                  : Text(
                      hasCheckoutUrl
                          ? TranslationUtils.tr('deposit_instruction_screen_open_link_to_payment')
                          : hasAddress
                              ? languageService.tr("deposit_confirm_deposit")
                              : _hasNetworkMap
                                  ? TranslationUtils.tr('deposit_instruction_screen_generate_address')
                                  : languageService.tr("deposit_confirm_deposit"),
                      style: TextStyle(
                        fontSize: 14.sp,
                        height: 1.71,
                        fontWeight: FontWeight.w600,
                        color: AppColors.whiteColor,
                      ),
                    ),
        ),
      );
    });
  }

  Widget _buildContinueButton() {
    return Obx(
      () => SafeArea(
        child: ElevatedButton(
          onPressed:
              controller.isLoading.value
                  ? null
                  : () {
                    print(widget.object);
                    if (widget.object['type'].toString().toLowerCase() ==
                        'bank') {
                      if (transactionNumberController.text.isEmpty) {
                        CustomToastService.showError(
                          message: TranslationUtils.tr('deposit_instruction_screen_please_enter_transaction_number'),
                        );
                      } else {
                        controller.submitDepositInstruction({
                          "gateway_method_id": widget.object['deposit_slug'],
                          "amount": widget.amountString,
                          "mt5_account_id": widget.selectedMT5AccountID,
                          "currency": widget.currency,
                          "utr_referce": transactionNumberController.text,
                          if (widget.fromBonus) "is_bonus": 1,
                        });
                      }
                    } else if (widget.object['type'].toString().toLowerCase() ==
                        'local') {
                      controller.submitDepositInstruction({
                        "gateway_method_id": widget.object['deposit_slug'],
                        "amount": widget.amountString,
                        "mt5_account_id": widget.selectedMT5AccountID,
                        "currency": widget.currency,
                        "utr_referce": transactionNumberController.text,
                        if (widget.fromBonus) "is_bonus": 1,
                      });
                    } else if (widget.object['type'].toString().toLowerCase() ==
                        'crypto') {
                      controller.submitDepositInstruction({
                        "gateway_method_id": widget.object['deposit_slug'],
                        "amount": widget.amountString,
                        "mt5_account_id": widget.selectedMT5AccountID,
                        "currency": widget.currency,
                        "utr_referce": transactionNumberController.text,
                        if (widget.fromBonus) "is_bonus": 1,
                      });
                    } else {
                      // UPI
                      if (widget.object['type'].toString().toLowerCase() ==
                          'upi') {
                        controller.submitDepositInstruction({
                          "gateway_method_id": widget.object['deposit_slug'],
                          "amount": widget.amountString,
                          "mt5_account_id": widget.selectedMT5AccountID,
                          "currency": widget.currency,
                          "utr_referce": transactionNumberController.text,
                          if (widget.fromBonus) "is_bonus": 1,
                        });
                      }
                    }
                  },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.whiteColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: 0,
            padding: EdgeInsets.zero,
          ),
          child:
              controller.isLoading.value
                  ? ButtonLoadingWidget(size: 20.0, color: AppColors.whiteColor)
                  : Text(
                    languageService.tr("deposit_confirm_deposit"),
                    style: TextStyle(
                      fontSize: 14.sp,
                      height: 1.71,
                      fontWeight: FontWeight.w600,
                      color: AppColors.whiteColor,
                    ),
                  ),
        ),
      ),
    );
  }

  Widget _buildInstructionItem(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 8, right: 8),
          width: 4,
          height: 4,
          decoration: BoxDecoration(
            color: AppColors.textGrey,
            shape: BoxShape.circle,
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
