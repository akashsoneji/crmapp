import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:crm_app/screens/home/more/finance/payment_methods_screen.dart';
import 'package:crm_app/screens/finance_v2/finance_flow_switch.dart';
import '../constants/color.dart';
import '../controllers/app_notification_controller.dart';
import '../screens/home/more/finance/deposit_screen.dart';
import '../controllers/dashboard_controller.dart';
import '../services/account_websocket_service.dart';

import 'package:crm_app/services/language_service.dart';
/// Result of a promo bonus code sent with the create call (`bonus_code` block).
enum BonusCodeOutcome {
  /// `credited: true` — the bonus is already on the account.
  credited,

  /// `credited: false` with an amount — accepted, credit is under review.
  pending,

  /// `credited: false`, `amount: null` — could not be applied after create.
  notApplied;

  static BonusCodeOutcome fromBlock(Map bonus) {
    if (bonus['credited'] == true) return BonusCodeOutcome.credited;
    return bonus['amount'] == null
        ? BonusCodeOutcome.notApplied
        : BonusCodeOutcome.pending;
  }
}

class CongratulationsDialog extends StatelessWidget {
  final String accountNumber;
  final String serverName;
  final String? accountType;
  final String? leverage;

  /// Server text from `bonus_code.message`, shown as it is.
  final String? bonusMessage;
  final BonusCodeOutcome? bonusOutcome;

  const CongratulationsDialog({
    Key? key,
    required this.accountNumber,
    required this.serverName,
    this.accountType,
    this.leverage,
    this.bonusMessage,
    this.bonusOutcome,
  }) : super(key: key);

  bool get _hasBonusMessage => bonusMessage != null && bonusMessage!.isNotEmpty;

  // Helper method to refresh accounts when navigating back to dashboard
  void _refreshAccountsAndNavigateBack() {
    // Close dialog first
    Get.back(closeOverlays: true);

    // ✅ FIX: Navigate to trading screen with dashboard tab index (3) as argument
    // This will open directly to the dashboard tab showing account list
    Get.offAllNamed('/trading', arguments: 3); // Dashboard is at index 3

    // Explicitly refresh accounts after navigation
    // Use a small delay to ensure navigation completes
    Future.delayed(Duration(milliseconds: 200), () {
      try {
        // Get dashboard controller and force refresh accounts
        if (Get.isRegistered<DashboardController>()) {
          final dashboardController = Get.find<DashboardController>();
          print(
            'CongratulationsDialog: Refreshing accounts after account creation',
          );
          dashboardController.refreshMT5Accounts(force: true);
          // Also ensure WebSocket is initialized
          dashboardController.ensureWebSocketInitialized();

          // Request account data from WebSocket
          if (Get.isRegistered<AccountWebSocketService>()) {
            final accountWS = Get.find<AccountWebSocketService>();
            accountWS.requestAccountData();
          }
        }
      } catch (e) {
        print('CongratulationsDialog: Error refreshing accounts: $e');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.all(20),
      child: Container(
        width: double.infinity,
        constraints: BoxConstraints(
          // Extra room for the bonus code note so the details don't overflow.
          maxHeight:
              MediaQuery.sizeOf(context).height * (_hasBonusMessage ? 0.62 : 0.5),
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15.r),
          color: AppColors.whiteColor,
        ),
        child: Column(
          children: [
            // Main Content - Centered
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Congratulations Header
                    Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              TranslationUtils.tr('congratulations_dialog_congratulations'),
                              style: TextStyle(
                                fontSize: 16.sp,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textPrimary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(
                              width: MediaQuery.of(context).size.width * 0.2,
                            ),
                            Align(
                              alignment: Alignment.topLeft,
                              child: GestureDetector(
                                onTap: () {
                                  // Close dialog and navigate to Dashboard with account refresh
                                  _refreshAccountsAndNavigateBack();
                                },
                                child: Container(
                                  width: 23,
                                  height: 23,
                                  decoration: BoxDecoration(
                                    color: AppColors.textGrey,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.close,
                                    color: AppColors.whiteColor,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 12),
                        Text(
                          TranslationUtils.tr('congratulations_dialog_you_have_successfully_created_trading_acc'),
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.icongrey,
                            fontWeight: FontWeight.w400,
                          ),
                          textAlign: TextAlign.start,
                        ),
                      ],
                    ),

                    if (_hasBonusMessage) ...[
                      SizedBox(height: 12.h),
                      _BonusCodeNote(
                        message: bonusMessage!,
                        outcome: bonusOutcome ?? BonusCodeOutcome.notApplied,
                      ),
                    ],

                    SizedBox(height: 16),

                    // Account Information
                    Padding(
                      padding: EdgeInsets.only(left: 10.w),
                      child: Row(
                        children: [
                          // Account Number
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  TranslationUtils.tr('wallet_account_number'),
                                  style: TextStyle(
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.w400,
                                    color: AppColors.primary,
                                  ),
                                ),
                                SizedBox(height: 6.h),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        accountNumber,
                                        style: TextStyle(
                                          fontSize: 16.sp,
                                          fontWeight: FontWeight.w500,
                                          color: AppColors.textPrimary,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    SizedBox(width: 4),
                                    GestureDetector(
                                      onTap: () {
                                        Clipboard.setData(
                                          ClipboardData(text: accountNumber),
                                        );
                                        if (Get.isRegistered<
                                          AppNotificationController
                                        >()) {
                                          Get.find<AppNotificationController>()
                                              .showSuccess(
                                                message:
                                                    TranslationUtils.tr('congratulations_dialog_account_number_copied_to_clipboard'),
                                                title: TranslationUtils.tr('congratulations_dialog_copied'),
                                              );
                                        }
                                      },
                                      child: Icon(
                                        Icons.copy,
                                        color: AppColors.textGrey,
                                        size: 24,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          SizedBox(width: 12.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  TranslationUtils.tr('congratulations_dialog_server_name'),
                                  style: TextStyle(
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.w400,
                                    color: AppColors.primary,
                                  ),
                                ),
                                SizedBox(height: 6.h),
                                Row(
                                  children: [
                                    Text(
                                      serverName,
                                      style: TextStyle(
                                        fontSize: 16.sp,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Additional Account Details
                    SizedBox(height: 10.h),

                    // Make Deposit Button
                    SizedBox(
                      width: double.infinity,
                      height: 44.h,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary.withValues(
                            alpha: 0.3,
                          ),
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8.r),
                          ),
                        ),
                        onPressed: () {
                          // ✅ FIX: Navigate directly to Trading screen first, then to deposit
                          // Using Get.until was going back to login screen during registration flow
                          // because the first route was GetStartedLoginOptionScreen, not dashboard

                          // Close dialog first
                          Get.back(closeOverlays: true);

                          // Navigate to Trading screen, clearing all previous routes
                          // This ensures we're on the main app, not login flow
                          Get.offAllNamed('/trading');

                          // Refresh accounts after navigation
                          Future.delayed(Duration(milliseconds: 200), () {
                            try {
                              if (Get.isRegistered<DashboardController>()) {
                                final dashboardController =
                                    Get.find<DashboardController>();
                                print(
                                  'CongratulationsDialog: Refreshing accounts before deposit navigation',
                                );
                                dashboardController.refreshMT5Accounts(
                                  force: true,
                                );
                                dashboardController
                                    .ensureWebSocketInitialized();

                                if (Get.isRegistered<
                                  AccountWebSocketService
                                >()) {
                                  final accountWS =
                                      Get.find<AccountWebSocketService>();
                                  accountWS.requestAccountData();
                                }
                              }
                            } catch (e) {
                              print(
                                'CongratulationsDialog: Error refreshing accounts: $e',
                              );
                            }
                          });

                          // Navigate to PaymentMethodsScreen after accounts refresh
                          Future.delayed(Duration(milliseconds: 500), () {
                            print(
                              'accountNumber when we make deposit: $accountNumber',
                            );
                            // Check if account is demo, navigate to DepositScreen
                            // Otherwise navigate to PaymentMethodsScreen
                            if (accountType?.toLowerCase() == 'demo') {
                              Get.to(
                                () =>
                                    DepositScreen(accountNumber: accountNumber),
                              );
                            } else {
                              Get.to(
                                () => FinanceFlowSwitch.deposit(
                                  accountNumber: accountNumber,
                                  legacy: () => PaymentMethodsScreen(
                                    accountNumber: accountNumber,
                                  ),
                                ),
                              );
                            }
                          });
                        },
                        child: Text(TranslationUtils.tr('congratulations_dialog_make_deposit')),
                      ),
                    ),

                    SizedBox(height: 14.h),

                    // Information Text
                    Text(
                      TranslationUtils.tr('congratulations_dialog_please_remember_your_password_and_also'),
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.icongrey,
                        fontWeight: FontWeight.w400,
                      ),
                      textAlign: TextAlign.center,
                    ),

                    SizedBox(height: 16),

                    // See Account List Link
                    GestureDetector(
                      onTap: () {
                        // Navigate to Dashboard (account list) with account refresh
                        _refreshAccountsAndNavigateBack();
                      },
                      child: Text(
                        TranslationUtils.tr('congratulations_dialog_see_account_list'),
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w500,
                          color: AppColors.primary,
                        ),
                      ),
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

class _BonusCodeNote extends StatelessWidget {
  const _BonusCodeNote({required this.message, required this.outcome});

  final String message;
  final BonusCodeOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (outcome) {
      BonusCodeOutcome.credited => (AppColors.success, Icons.card_giftcard_rounded),
      BonusCodeOutcome.pending => (AppColors.primary, Icons.info_outline_rounded),
      BonusCodeOutcome.notApplied => (AppColors.warning, Icons.warning_amber_rounded),
    };
    return Container(
      key: const Key('congratulations_bonus_code_note'),
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              message,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.sp,
                color: AppColors.textPrimary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
