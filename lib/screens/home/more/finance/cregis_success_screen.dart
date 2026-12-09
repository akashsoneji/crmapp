import 'dart:async';
import 'package:crm_app/widgets/app_svg_back_button.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:crm_app/routes/app_pages.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/widgets/custom_toast.dart';
import 'package:crm_app/controllers/dashboard_controller.dart';
import 'package:crm_app/controllers/finance/deposit_instrction_controller.dart';
import 'package:crm_app/controllers/finance/transaction_history_controller.dart';
import 'package:crm_app/constants/api_const.dart';
import 'package:crm_app/services/api_service.dart';
import 'package:crm_app/services/secure_storage_service.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:crm_app/services/language_service.dart';
class CregisSuccessScreen extends StatefulWidget {
  final String referenceNumber;
  final String amount;
  final String checkoutUrl;
  final String tapTimeIso;
  /// Selected deposit method's display name, used as the screen title.
  final String gatewayName;

  const CregisSuccessScreen({
    super.key,
    required this.referenceNumber,
    required this.amount,
    required this.checkoutUrl,
    this.tapTimeIso = '',
    this.gatewayName = '',
  });

  @override
  State<CregisSuccessScreen> createState() => _CregisSuccessScreenState();
}

class _CregisSuccessScreenState extends State<CregisSuccessScreen> {
  // Wait up to 120s, polling Transaction History every 5s.
  static const int _pollIntervalSeconds = 5;
  static const int _maxWaitSeconds = 120;

  Timer? _pollingTimer;
  DateTime? _pollingStartedAt;
  bool _resolved = false; // set once success/timeout/cancel fires
  String _statusText = TranslationUtils.tr('cregis_success_screen_verifying_payment');
  bool _isPolling = true;
  int _pollAttempts = 0;

  // Visible debug strip
  String _debugLastCall = '(no poll yet)';
  String _debugLastResponse = '(no response yet)';
  DateTime? _debugLastAt;

  @override
  void initState() {
    super.initState();
    // Mirror pending state to the controller so the form-screen badge stays live.
    // Deferred to after this frame: the form screen's Obx listens to this Rx and
    // must not be marked dirty while this route is still being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final depositCtrl = _safeDepositCtrl();
      depositCtrl?.setPollingStatus('pending');
      depositCtrl?.setPollingAttemptCount(0);
    });

    _openExternalBrowser();
    _startStatusPolling();
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    // Reset form-screen badge on exit so the form screen doesn't show a
    // stale "polling" pill once the user navigates back from history.
    final depositCtrl = _safeDepositCtrl();
    if (depositCtrl != null && !_resolved) {
      // The tree is locked during dispose; notify the form screen's Obx later.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => depositCtrl.clearPollingState(),
      );
    }
    super.dispose();
  }

  DepositInstructionController? _safeDepositCtrl() {
    if (Get.isRegistered<DepositInstructionController>()) {
      return Get.find<DepositInstructionController>();
    }
    return null;
  }

  TransactionHistoryController _thCtrl() {
    if (!Get.isRegistered<TransactionHistoryController>()) {
      Get.put(TransactionHistoryController());
    }
    return Get.find<TransactionHistoryController>();
  }

  Future<void> _openExternalBrowser() async {
    try {
      final uri = Uri.parse(widget.checkoutUrl);
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      print('Error opening external browser: $e');
    }
  }

  void _startStatusPolling() {
    _pollingStartedAt = DateTime.now();
    _pollAttempts = 0;
    _pollingTimer = Timer.periodic(
      const Duration(seconds: _pollIntervalSeconds),
      (timer) async {
        if (!mounted || _resolved) {
          timer.cancel();
          return;
        }

        final elapsed =
            DateTime.now().difference(_pollingStartedAt!).inSeconds;
        if (elapsed >= _maxWaitSeconds) {
          timer.cancel();
          _onTimeout();
          return;
        }

        _pollAttempts++;
        _safeDepositCtrl()?.setPollingAttemptCount(_pollAttempts);

        if (mounted) {
          setState(() {
            final remaining = _maxWaitSeconds - elapsed;
            _statusText = TranslationUtils.trArgs(
              'cregis_success_screen_verifying_payment_progress',
              {'remaining': '$remaining', 'attempt': '$_pollAttempts'},
            );
          });
        }

        final ref = widget.referenceNumber;
        if (ref.trim().isEmpty) return;

        _debugLastCall =
            'GET deposit/by-reference @ ${DateTime.now().toIso8601String()} '
            '(attempt $_pollAttempts, ref=${ref.length > 10 ? '${ref.substring(0, 10)}…' : ref})';
        final status = await _fetchDepositStatus(ref);

        if (!mounted || _resolved) return;
        _debugLastResponse = 'status=${status ?? '(not found yet)'}';
        _debugLastAt = DateTime.now();
        setState(() {});
        if (status == null) return;
        if (_successStatuses.contains(status)) {
          _onSuccess();
        } else if (_failedStatuses.contains(status)) {
          _onFailed();
        }
      },
    );
  }

  static const _successStatuses = {'approved', 'success', 'completed'};
  static const _failedStatuses = {
    'rejected',
    'failed',
    'cancelled',
    'canceled',
    'declined',
    'expired',
  };

  /// `data.status` of GET deposit/by-reference, lowercased; null when the
  /// deposit is not found yet or the call failed (keep polling).
  Future<String?> _fetchDepositStatus(String reference) async {
    try {
      final token = await SecureStorageService.getAuthToken();
      final response = await ApiService.get(
        endpoint: ApiConstants.depositByReference,
        token: token,
        queryParameters: {'reference': reference},
      );
      final body = response.data;
      if (!response.success || body is! Map) return null;
      final data = body['data'];
      if (data is! Map) return null;
      return data['status']?.toString().trim().toLowerCase();
    } catch (_) {
      return null;
    }
  }

  void _onFailed() {
    if (_resolved) return;
    _resolved = true;
    _pollingTimer?.cancel();
    if (mounted) {
      setState(() {
        _isPolling = false;
        _statusText = TranslationUtils.tr('cregis_success_screen_deposit_failed');
      });
    }
    CustomToastService.showError(message: TranslationUtils.tr('cregis_success_screen_deposit_failed'));
    _safeDepositCtrl()?.clearPollingState();
  }

  void _onSuccess() {
    if (_resolved) return;
    _resolved = true;
    _pollingTimer?.cancel();
    if (mounted) {
      setState(() {
        _isPolling = false;
        _statusText = TranslationUtils.tr('cregis_success_screen_deposit_confirmed');
      });
    }
    CustomToastService.showSuccess(message: TranslationUtils.tr('deposit_deposit_successful'));
    try {
      Get.find<DashboardController>().markMT5AccountsAsStale();
    } catch (_) {}
    _safeDepositCtrl()?.clearPollingState();
    Get.offAllNamed(
      AppPages.TRANSACTION_HISTORY,
      arguments: {'from': 'finance'},
    );
  }

  void _onTimeout() {
    if (_resolved) return;
    _resolved = true;
    _pollingTimer?.cancel();
    if (mounted) {
      setState(() {
        _isPolling = false;
        _statusText = TranslationUtils.tr(
          'cregis_success_screen_transaction_processing_check_history',
        );
      });
    }
    CustomToastService.showWarning(
      message:
          TranslationUtils.tr('cregis_address_screen_transaction_is_processing_please_wait_in'),
      title: TranslationUtils.tr('cregis_address_screen_processing'),
    );
    _safeDepositCtrl()?.setPollingStatus('timeout');
    Get.offAllNamed(
      AppPages.TRANSACTION_HISTORY,
      arguments: {'from': 'finance'},
    );
  }

  /// Back arrow / device back / swipe within the wait window → confirm dialog.
  Future<void> _confirmCancel() async {
    if (_resolved) return;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title:  Text(TranslationUtils.tr('cregis_address_screen_cancel_payment')),
        content: Text(
          TranslationUtils.tr('cregis_success_screen_cancel_payment_confirm'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child:  Text(TranslationUtils.tr('cregis_address_screen_no_keep_waiting')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child:  Text(TranslationUtils.tr('cregis_address_screen_yes_cancel')),
          ),
        ],
      ),
    );
    if (confirmed != true || _resolved) return;
    _resolved = true;
    _pollingTimer?.cancel();
    CustomToastService.showError(message: TranslationUtils.tr('cregis_address_screen_transaction_cancelled'));
    _safeDepositCtrl()?.clearPollingState();
    Get.offAllNamed(Routes.TRADING);
  }

  /// Explicit "Go to Transaction History" tap — positive action, no cancel toast.
  void _goToHistory() {
    if (_resolved) return;
    _resolved = true;
    _pollingTimer?.cancel();
    _safeDepositCtrl()?.clearPollingState();
    Get.offAllNamed(
      AppPages.TRANSACTION_HISTORY,
      arguments: {'from': 'finance'},
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) _confirmCancel();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          scrolledUnderElevation: 0,
          backgroundColor: AppColors.background,
          elevation: 0,
          leading: AppSvgBackButton(
            onPressed: _confirmCancel,
            iconWidth: 30.w,
            iconHeight: 30.h,
          ),
          title: Text(
            widget.gatewayName.trim().isNotEmpty
                ? TranslationUtils.trArgs('cregis_success_screen_payment', {'gateway_name': '${widget.gatewayName.trim()}'})
                : TranslationUtils.tr('cregis_success_screen_payment_2'),
            style: TextStyle(color: AppColors.textPrimary, fontSize: 16.sp),
          ),
          centerTitle: true,
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Success icon
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_circle_outline,
                    size: 80,
                    color: AppColors.primary,
                  ),
                ),

                SizedBox(height: 32.h),

                Text(
                  TranslationUtils.tr('cregis_success_screen_payment_request_submitted'),
                  style: TextStyle(
                    fontSize: 22.sp,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),

                SizedBox(height: 12.h),

                Text(
                  TranslationUtils.trArgs('cregis_success_screen_amount_usd', {'amount': '${widget.amount}'}),
                  style: TextStyle(
                    fontSize: 16.sp,
                    color: AppColors.textGrey,
                  ),
                ),

                SizedBox(height: 8.h),

                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    TranslationUtils.trArgs('cregis_success_screen_ref', {'reference_number': '${widget.referenceNumber}'}),
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: AppColors.textGrey,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),

                SizedBox(height: 32.h),

                // Loading or status
                if (_isPolling)
                  Column(
                    children: [
                      SizedBox(
                        width: 32,
                        height: 32,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: AppColors.primary,
                        ),
                      ),
                      SizedBox(height: 16.h),
                      Text(
                        _statusText,
                        style: TextStyle(
                          fontSize: 14.sp,
                          color: AppColors.textGrey,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  )
                else
                  Column(
                    children: [
                      Icon(Icons.info_outline, size: 40, color: Colors.orange),
                      SizedBox(height: 12.h),
                      Text(
                        _statusText,
                        style: TextStyle(
                          fontSize: 14.sp,
                          color: Colors.orange.shade800,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),

                SizedBox(height: 32.h),

                // Open link button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _openExternalBrowser,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.whiteColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                      padding: EdgeInsets.symmetric(vertical: 14.h),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.open_in_browser, size: 20),
                        SizedBox(width: 8.w),
                        Text(
                          TranslationUtils.tr('cregis_success_screen_open_payment_link'),
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                SizedBox(height: 12.h),

                // Go to history button
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: _goToHistory,
                    child: Text(
                      TranslationUtils.tr('cregis_address_screen_go_to_transaction_history'),
                      style: TextStyle(
                        fontSize: 14.sp,
                        color: AppColors.textGrey,
                      ),
                    ),
                  ),
                ),

                SizedBox(height: 16.h),

                // ── Debug strip: shows last Transaction-History poll
                //    request/response so QA can see whether the Cregis
                //    reference_number matched. ──
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.black.withValues(alpha: 0.1),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        TranslationUtils.tr('cregis_address_screen_debug_last_poll'),
                        style: TextStyle(
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w700,
                          color: Colors.black54,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _debugLastCall,
                        style: TextStyle(
                          fontSize: 10.sp,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _debugLastResponse,
                        style: TextStyle(
                          fontSize: 10.sp,
                          color: Colors.black87,
                        ),
                      ),
                      if (_debugLastAt != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'at ${_debugLastAt!.toIso8601String()}',
                          style: TextStyle(
                            fontSize: 9.sp,
                            color: Colors.black45,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}