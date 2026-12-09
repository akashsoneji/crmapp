import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/svg.dart';
import 'package:get/get.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/flavor_config.dart';
import 'package:crm_app/controllers/account_controller.dart';
import 'package:crm_app/controllers/dashboard_controller.dart';
import 'package:crm_app/models/mt5_account.dart';
import 'package:crm_app/models/websocket_trading_response.dart';
import 'package:crm_app/utils/currency_format.dart';

import 'package:crm_app/services/language_service.dart';

class AccountHeaderWidget extends StatelessWidget {
  final VoidCallback? onMenuTap;
  final VoidCallback? onSearchTap;
  final bool showSearchIcon;
  final bool showMenuIcon;
  final Widget? rightWidget;
  final EdgeInsets? padding;
  final double? floatingProfit;

  const AccountHeaderWidget({
    super.key,
    this.onMenuTap,
    this.onSearchTap,
    this.showSearchIcon = true,
    this.showMenuIcon = true,
    this.rightWidget,
    this.padding,
    this.floatingProfit,
  });

  @override
  Widget build(BuildContext context) {
    // Logout deletes the controller while this screen is still animating out.
    if (!Get.isRegistered<AccountController>()) return const SizedBox.shrink();
    final AccountController accountController = Get.find<AccountController>();
    // Get DashboardController for primary account (like dashboard screen)
    final DashboardController? dashboardController =
        Get.isRegistered<DashboardController>()
        ? Get.find<DashboardController>()
        : null;

    return SafeArea(
      child: Container(
        padding:
            padding ?? EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
        child: Row(
          children: [
            if (showMenuIcon) ...[
              InkWell(
                onTap: onMenuTap,
                child: SvgPicture.asset(
                  "assets/svg/menu.svg",
                  height: 24.h,
                  width: 24.w,
                  colorFilter: ColorFilter.mode(
                    AppColors.textPrimary,
                    BlendMode.srcIn,
                  ),
                ),
              ),
              SizedBox(width: 6.w),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Obx(() {
                    // ✅ FIX: Observe active account from AccountController to react immediately to account switches
                    final activeAccount = accountController.activeMT5Account;

                    // ✅ FIX: Use primary account from DashboardController (like dashboard screen)
                    // But prefer activeAccount if available (more reactive to account switches)
                    final primaryAccount =
                        activeAccount ?? dashboardController?.primaryMT5Account;

                    // ✅ FIX: Directly observe accountInfoMap to react to WebSocket updates
                    // Access accountInfoMap directly to ensure GetX tracks changes to the RxMap
                    final accountInfoMap = dashboardController?.accountInfoMap;

                    // Check if WebSocket is connected
                    final isWebSocketConnected =
                        dashboardController?.isWebSocketConnected ?? false;

                    // Get account info from WebSocket (real-time) if available
                    AccountInfo? accountInfo;
                    if (primaryAccount != null && accountInfoMap != null) {
                      // Directly access the map to ensure reactivity - GetX will track this access
                      accountInfo =
                          accountInfoMap[primaryAccount.metaAccountNumber];
                    }

                    // Get equity from WebSocket AccountInfo (real-time) if available, otherwise from account's equity
                    final double? realTimeEquity = accountInfo?.equity;
                    final double? apiEquity = primaryAccount != null
                        ? double.tryParse(primaryAccount.equity)
                        : null;

                    // Use real-time equity if available, otherwise fallback to API equity
                    final double displayEquity =
                        realTimeEquity ?? (apiEquity ?? 0.0);

                    // ✅ FIX: While the very first getMT5Account API is still in
                    // flight (app just opened), primaryAccount is null. Show a
                    // full loading state (spinner only, no $0.00 / blank account
                    // number) instead of empty placeholders.
                    final bool isFetchingAccounts =
                        dashboardController?.isLoadingMT5Accounts.value ??
                        false;
                    final bool isWaitingForAccounts =
                        primaryAccount == null && isFetchingAccounts;

                    // Determine if we should show loading indicator
                    // Show loading if:
                    // 1. We have a primary account
                    // 2. But no WebSocket data yet (realTimeEquity is null)
                    // 3. AND WebSocket is not connected OR accountInfoMap doesn't have the account yet
                    final bool hasAccountInfo =
                        primaryAccount != null &&
                        accountInfoMap != null &&
                        accountInfoMap.containsKey(
                          primaryAccount.metaAccountNumber,
                        );
                    final bool showLoading =
                        primaryAccount != null &&
                        realTimeEquity == null &&
                        (!isWebSocketConnected || !hasAccountInfo) &&
                        displayEquity ==
                            0.0; // Only show loading if equity is 0 (not yet loaded)

                    // While accounts are still being fetched and there is no
                    // primary account yet, render only a spinner in place of the
                    // equity + account-number rows.
                    if (isWaitingForAccounts) {
                      return Row(
                        children: [
                          LoadingAnimationWidget.fourRotatingDots(
                            color: AppColors.primary,
                            size: 20.w,
                          ),
                          SizedBox(width: 8.w),
                          Text(
                            TranslationUtils.tr(
                              'account_header_widget_loading_account',
                            ),
                            style: AppTextStyles.subheading.copyWith(
                              fontSize: 12.sp,
                              color: AppColors.textGrey,
                            ),
                          ),
                        ],
                      );
                    }

                    // Ensure WebSocket is initialized when widget builds
                    // This is the ONLY place we call ensureWebSocketInitialized - only on first render
                    // Not on every rebuild - this is fine because it only initializes if not connected
                    if (primaryAccount != null && dashboardController != null) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        dashboardController.ensureWebSocketInitialized();
                      });
                    }

                    // If floatingProfit is provided, use it instead of equity
                    final bool useFloatingProfit = floatingProfit != null;
                    final double displayValue = useFloatingProfit
                        ? floatingProfit!
                        : displayEquity;
                    final bool isPositive = displayValue >= 0;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (showLoading && !useFloatingProfit) ...[
                              LoadingAnimationWidget.fourRotatingDots(
                                color: AppColors.primary,
                                size: 18.w,
                              ),
                              SizedBox(width: 8.w),
                            ],
                            Text(
                              useFloatingProfit
                                  ? CurrencyFormat.signedAmount(
                                      displayValue,
                                      primaryAccount,
                                    )
                                  : CurrencyFormat.amount(
                                      displayEquity,
                                      primaryAccount,
                                    ),
                              style: AppTextStyles.heading.copyWith(
                                fontSize: 18.sp,
                                fontWeight: FontWeight.w700,
                                color: useFloatingProfit
                                    ? (isPositive
                                          ? AppColors.success
                                          : AppColors.error)
                                    : null,
                              ),
                            ),
                            SizedBox(width: 8.w),
                            // Connection status indicator
                            //   if (instrumentsController != null)
                            //     Obx(() {
                            //       if (instrumentsController.isReconnecting.value) {
                            //         return SizedBox(
                            //           width: 12.w,
                            //           height: 12.h,
                            //           child: CircularProgressIndicator(
                            //             strokeWidth: 2,
                            //             valueColor: AlwaysStoppedAnimation<Color>(
                            //               AppColors.accent,
                            //             ),
                            //           ),
                            //         );
                            //       } else if (instrumentsController
                            //           .isConnected
                            //           .value) {
                            //         return Container(
                            //           width: 8.w,
                            //           height: 8.h,
                            //           decoration: BoxDecoration(
                            //             color: AppColors.green,
                            //             shape: BoxShape.circle,
                            //           ),
                            //         );
                            //       } else {
                            //         return GestureDetector(
                            //           onTap:
                            //               () =>
                            //                   instrumentsController
                            //                       .manualReconnect(),
                            //           child: Container(
                            //             width: 8.w,
                            //             height: 8.h,
                            //             decoration: BoxDecoration(
                            //               color: AppColors.error,
                            //               shape: BoxShape.circle,
                            //             ),
                            //           ),
                            //         );
                            //       }
                            //     }),
                          ],
                        ),
                        GestureDetector(
                          onTap: () {
                            accountController.resetToDefaultAccounts();
                            showAccountSelectionSheet(
                              context,
                              accountController,
                            );
                          },
                          child: Row(
                            children: [
                              Container(
                                alignment: Alignment.center,
                                width: 45.w,
                                height: 22.h,
                                decoration: BoxDecoration(
                                  color: _getAccountTypeBadgeBackground(
                                    primaryAccount,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  _getAccountTypeText(
                                    primaryAccount,
                                  ).toUpperCase(),
                                  style: TextStyle(
                                    color: _getAccountTypeTextColor(
                                      primaryAccount,
                                    ),
                                    fontSize: 10.sp,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              SizedBox(width: 4.w),
                              SizedBox(width: 4.w),
                              Text(
                                _getAccountNumber(primaryAccount),
                                style: AppTextStyles.subheading.copyWith(
                                  fontSize: 12.sp,
                                  color: AppColors.textGrey,
                                ),
                              ),
                              // SizedBox(width: 3.w), // 10px space as requested
                              Icon(
                                Icons.arrow_drop_down,
                                size: 20
                                    .h, // Increased size (approx 25% larger than 16.h)
                                color: AppColors.textGrey,
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }),
                ],
              ),
            ),
            if (rightWidget != null) ...[
              rightWidget!,
            ] else if (showSearchIcon) ...[
              GestureDetector(
                onTap: onSearchTap,
                child: Container(
                  width: 32.w,
                  height: 32.h,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.add, color: AppColors.primary, size: 20.h),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Color _getAccountTypeBadgeBackground(MT5Account? primaryAccount) {
    if (FlavorConfig.isGoldenwolffx()) {
      return AppColors.isDarkMode
          ? AppColors.primary.withValues(alpha: 0.1)
          : AppColors.primary;
    }

    final accountType = primaryAccount?.accountType.toLowerCase() ?? 'live';
    if (accountType == 'demo') {
      return AppColors.primary.withValues(
        alpha: AppColors.isDarkMode ? 0.28 : 0.2,
      );
    }

    // Live (non–goldenwolffx): light = brand fill; dark = white @ 0.1 alpha.
    if (AppColors.isDarkMode) {
      return AppColors.textPrimaryDark.withValues(alpha: 0.1);
    }
    return AppColors.primary;
  }

  String _getAccountTypeText(MT5Account? primaryAccount) {
    if (primaryAccount != null) {
      final accountType = primaryAccount.accountType;
      // Map account types to display text
      switch (accountType.toLowerCase()) {
        case 'live':
          return 'Live';
        case 'demo':
          return 'DEMO';
        default:
          return accountType.toUpperCase();
      }
    }
    return 'Live'; // Default fallback
  }

  Color _getAccountTypeTextColor(MT5Account? primaryAccount) {
    if (FlavorConfig.isGoldenwolffx()) {
      if (primaryAccount != null) {
        return primaryAccount.accountType.toLowerCase() == 'demo'
            ? AppColors.primary
            : AppColors.onColoredBackground;
      }
      return AppColors.onColoredBackground;
    }

    final accountType = primaryAccount?.accountType.toLowerCase() ?? 'live';
    if (accountType == 'demo') {
      return AppColors.primary;
    }

    // Live (non–goldenwolffx): white text in light and dark.
    return AppColors.textPrimaryDark;
  }

  String _getAccountNumber(MT5Account? primaryAccount) {
    // ✅ FIX: Use primary account number (like dashboard screen)
    if (primaryAccount != null) {
      return primaryAccount.metaAccountNumber;
    }
    return ''; // Keep blank while initial account data is loading.
  }

  static void showAccountSelectionSheet(
    BuildContext context,
    AccountController accountController,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return Obx(() {
          double dynamicHeight;
          if (accountController.accounts.length <= 2) {
            dynamicHeight = MediaQuery.of(context).size.height * 0.35;
          } else if (accountController.accounts.length <= 3) {
            dynamicHeight = MediaQuery.of(context).size.height * 0.45;
          } else if (accountController.accounts.length <= 4) {
            dynamicHeight = MediaQuery.of(context).size.height * 0.55;
          } else {
            dynamicHeight = MediaQuery.of(context).size.height * 0.65;
          }

          // Compute insets for iOS/Android
          final bottomInset = MediaQuery.of(context).viewInsets.bottom;

          return Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Container(
              height: dynamicHeight,
              decoration: BoxDecoration(
                color: AppColors.bottomSheetSurface,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(20.r),
                  topRight: Radius.circular(20.r),
                  // bottomLeft and bottomRight are not set, so only top corners are rounded
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    margin: EdgeInsets.only(top: 12.h),
                    width: 40.w,
                    height: 4.h,
                    decoration: BoxDecoration(
                      color: AppColors.sheetHandle,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20.w),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          TranslationUtils.tr('create_account_select_account'),
                          style: AppTextStyles.heading.copyWith(
                            fontSize: 18.sp,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: Icon(Icons.close, color: AppColors.textGrey),
                        ),
                      ],
                    ),
                  ),
                  accountController.isLoading
                      ? Expanded(
                          child: Container(
                            padding: EdgeInsets.all(20.w),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        )
                      : Expanded(
                          child: ListView.builder(
                            padding: EdgeInsets.only(
                              bottom: MediaQuery.of(context).padding.bottom,
                            ),
                            itemCount: accountController.mt5Accounts.length,
                            itemBuilder: (context, index) {
                              final account =
                                  accountController.mt5Accounts[index];
                              final isActive =
                                  accountController
                                      .activeMT5Account
                                      ?.metaAccountNumber ==
                                  account.metaAccountNumber;
                              final isDemo =
                                  account.accountType.toLowerCase() == 'demo';
                              final leadingBg =
                                  AppColors.accountSheetLeadingBackground(
                                    isDemo: isDemo,
                                  );
                              final leadingIconColor =
                                  AppColors.accountSheetLeadingIcon(
                                    isDemo: isDemo,
                                  );

                              return Container(
                                child: ListTile(
                                  leading: Container(
                                    padding: EdgeInsets.all(8.w),
                                    decoration: BoxDecoration(
                                      color: leadingBg,
                                      borderRadius: BorderRadius.circular(8.r),
                                    ),
                                    child: SvgPicture.asset(
                                      'assets/svg/empty-wallet.svg',
                                      height: 20.h,
                                      width: 20.h,
                                      colorFilter: ColorFilter.mode(
                                        leadingIconColor,
                                        BlendMode.srcIn,
                                      ),
                                    ),
                                  ),
                                  title: Row(
                                    children: [
                                      Text(
                                        account.accountType.capitalizeFirst ??
                                            '',
                                        style: AppTextStyles.label.copyWith(
                                          fontSize: 16.sp,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      if (isActive) ...[
                                        SizedBox(width: 8.w),
                                        Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 6.w,
                                            vertical: 2.h,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.success,
                                            borderRadius: BorderRadius.circular(
                                              8.r,
                                            ),
                                          ),
                                          child: Text(
                                            'ACTIVE',
                                            style: AppTextStyles.label.copyWith(
                                              fontSize: 8.sp,
                                              fontWeight: FontWeight.w600,
                                              color:
                                                  AppColors.onColoredBackground,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        TranslationUtils.trArgs(
                                          'account_header_widget_id',
                                          {
                                            'meta_account_number':
                                                '${account.metaAccountNumber}',
                                          },
                                        ),
                                        style: AppTextStyles.label.copyWith(
                                          fontSize: 12.sp,
                                          color: AppColors.textGrey,
                                        ),
                                      ),
                                      Text(
                                        '${CurrencyFormat.symbol(account)}${account.balance}',
                                        style: AppTextStyles.label.copyWith(
                                          fontSize: 14.sp,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  trailing: Radio<String>(
                                    value: account.metaAccountNumber,
                                    groupValue: accountController
                                        .activeMT5Account
                                        ?.metaAccountNumber,
                                    onChanged: accountController.isLoading
                                        ? null
                                        : (value) async {
                                            if (Navigator.of(
                                              context,
                                            ).canPop()) {
                                              Navigator.of(context).pop();
                                            }

                                            try {
                                              accountController
                                                  .setActiveMT5Account(value!);
                                            } catch (e) {
                                              if (kDebugMode) {
                                                print(
                                                  'Account switch failed: $e',
                                                );
                                              }
                                            }
                                          },
                                    fillColor:
                                        WidgetStateProperty.resolveWith<Color?>(
                                          (states) {
                                            if (states.contains(
                                              WidgetState.disabled,
                                            )) {
                                              return AppColors.textGreyLight
                                                  .withValues(alpha: 0.5);
                                            }
                                            if (states.contains(
                                              WidgetState.selected,
                                            )) {
                                              return AppColors.controlActive;
                                            }
                                            return AppColors.textGreyLight;
                                          },
                                        ),
                                  ),
                                  tileColor: isActive
                                      ? AppColors.accountSheetSelectedTile
                                      : null,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8.r),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                ],
              ),
            ),
          );
        });
      },
    );
  }
}
