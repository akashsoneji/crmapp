import 'package:crm_app/widgets/active_notices_banner.dart';
import 'package:crm_app/widgets/brand_logo.dart';
import 'package:crm_app/widgets/dashboard/dashboard_new_widgets.dart';
import 'package:crm_app/widgets/account_enrollment_badge.dart';
import 'package:crm_app/widgets/home/gradient_app_bar.dart';
import 'package:crm_app/widgets/rename_account_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/svg.dart';
import 'package:get/get.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/flavor_config.dart';
import 'package:crm_app/models/mt5_account.dart';
import 'package:crm_app/models/websocket_trading_response.dart';
import 'package:crm_app/routes/app_pages.dart';
import 'package:crm_app/utils/currency_format.dart';
import 'package:crm_app/utils/precision_helper.dart';
import 'package:crm_app/services/language_service.dart';
import '../../controllers/dashboard_controller.dart';
import '../../controllers/account_controller.dart';
import '../../widgets/common_loading_widget.dart';
import '../../services/auth_service.dart';
import '../../services/account_websocket_service.dart';
import '../../widgets/custom_toast.dart';
import '../../utils/trl_helper.dart';
import '../../controllers/app_notification_controller.dart';
import 'package:crm_app/utils/svg_color_helper.dart';
import 'change_leverage_screen.dart';
import 'more/finance/internal_transfer_screen.dart';
import 'more/finance/transaction_history_screen.dart';

class DashboardScreen extends StatelessWidget {
  final Function(int)? onNavigateToTab;

  DashboardScreen({this.onNavigateToTab});

  late final DashboardController controller = Get.put(DashboardController());

  @override
  Widget build(BuildContext context) {
    final languageService = Get.find<LanguageService>();
    // ✅ FIX: Ensure WebSocket is initialized when Dashboard appears AND make
    // sure MT5 accounts are loaded. maybeRefreshOnAppear() only triggers an API
    // call when there is no data yet (or data is stale >2s), so it does NOT
    // cause redundant calls on every tab visit — but it guarantees the dashboard
    // auto-loads on first open instead of requiring a manual pull-to-refresh.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      controller.ensureWebSocketInitialized();
      controller.maybeRefreshOnAppear();
    });

    // Set the navigation callback in the controller
    if (onNavigateToTab != null) {
      controller.setNavigationCallback(onNavigateToTab!);
    }

    // White icons on the gradient bar; null keeps the SVGs' own colours.
    List<Widget> appBarActions(ColorFilter? iconTint) => [
      Container(
        margin: EdgeInsets.only(right: 0),
        child: IconButton(
          icon: SvgPicture.asset(
            "assets/svg/deshboard/empty-wallet-add.svg",
            colorFilter: iconTint,
          ),
          onPressed: () {
            Get.toNamed(AppPages.WALLET);
          },
        ),
      ),
      Container(
        margin: EdgeInsets.only(right: 8),
        child: IconButton(
          icon: SvgPicture.asset(
            "assets/svg/deshboard/add-square.svg",
            colorFilter: iconTint,
          ),
          onPressed: controller.showOpenAccountSheet,
        ),
      ),
    ];

    return Scaffold(
      // backgroundColor: Color(0xFFF5F5F5),
      backgroundColor: AppColors.tradeBackgroundCenterColor,
      appBar:
          FlavorConfig.usesNewHomeDesign
              ? GradientAppBar(
                title: languageService.tr('dashboard_title'),
                actions: appBarActions(
                  ColorFilter.mode(
                    AppColors.onColoredBackground,
                    BlendMode.srcIn,
                  ),
                ),
              )
              : AppBar(
                scrolledUnderElevation: 0,
                backgroundColor: AppColors.tradeBackgroundCenterColor,
                elevation: 0,
                title: Text(
                  languageService.tr('dashboard_title'),
                  style: AppTextStyles.screenTitle,
                ),
                centerTitle: true,
                actions: appBarActions(null),
              ),
      body: _withNotices(
        Obx(
        () => RefreshIndicator(
          onRefresh: () async {
            // Call account get API when refresh is triggered
            await controller.refreshMT5Accounts(force: true);
            // Also request account data from WebSocket
            try {
              if (Get.isRegistered<AccountWebSocketService>()) {
                final accountWS = Get.find<AccountWebSocketService>();
                // Request account data refresh
                accountWS.requestAccountData();
              }
            } catch (e) {
              // Error requesting account data
            }
          },
          child: Container(
            color: AppColors.tradeBackgroundCenterColor,
            child: Stack(
              children: [
                // Main Content
                (controller.mt5Accounts.isEmpty)
                    ? FlavorConfig.usesNewHomeDesign
                        ? _buildEmptyStateNew()
                        : LayoutBuilder(
                      builder: (context, constraints) {
                        return SingleChildScrollView(
                          physics: AlwaysScrollableScrollPhysics(),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight,
                            ),
                            child: IntrinsicHeight(
                              child: Container(
                                alignment: Alignment.center,
                                padding: EdgeInsets.symmetric(
                                  horizontal: 22.w,
                                  vertical: 16.h,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: FutureBuilder<Widget>(
                                        future: SvgColorHelper.loadSvgWithColor(
                                          assetPath:
                                              'assets/svg/deshboard/no_account.svg',
                                          targetColor: AppColors.primary,
                                          colorToReplace:
                                              '#5F259E', // Replace this color in the SVG
                                          height: 100.h,
                                          width: 100.w,
                                        ),
                                        builder: (context, snapshot) {
                                          if (snapshot.hasData)
                                            return snapshot.data!;
                                          return SizedBox(
                                            height: 100.h,
                                            width: 100.w,
                                          );
                                        },
                                      ),
                                    ),
                                    SizedBox(height: 14.h),
                                    Flexible(
                                      child: Text(
                                        languageService.tr(
                                          'dashboard_new_account_title',
                                        ),
                                        style: AppTextStyles.heading,
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                    SizedBox(height: 14.h),
                                    Flexible(
                                      child: Text(
                                        languageService.tr(
                                          'dashboard_new_account_description',
                                        ),
                                        style: AppTextStyles.grey14400h57,
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                    SizedBox(height: 14.h),
                                    SizedBox(
                                      height: 44.h,
                                      width: 333.w,
                                      child: OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: Size(0, 44.h),
                                          side: BorderSide(
                                            color: AppColors.primary,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12.r),
                                          ),
                                        ),
                                        onPressed: () {
                                          controller.openRealAccount();
                                        },
                                        child: Text(
                                          languageService.tr(
                                            'dashboard_open_real_account',
                                          ),
                                          style: AppTextStyles.black14600h1_71
                                              .copyWith(
                                                color: AppColors.primary,
                                              ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(height: 14.h),
                                    SizedBox(
                                      height: 44.h,
                                      width: 333.w,
                                      child: OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: Size(0, 44.h),
                                          backgroundColor: AppColors.primary,
                                          side: BorderSide(
                                            color: AppColors.backgroundLight,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12.r),
                                          ),
                                        ),
                                        onPressed: () {
                                          controller.openDemoAccount();
                                        },
                                        child: Text(
                                          languageService.tr(
                                            'dashboard_open_demo_account',
                                          ),
                                          style: AppTextStyles.black14600h1_71
                                              .copyWith(
                                                color: AppColors.whiteColor,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    )
                    : AnimatedOpacity(
                      opacity: controller.isBottomSheetOpen.value ? 0.3 : 1.0,
                      duration: Duration(milliseconds: 300),
                      child: ListView.builder(
                        // Performance optimizations
                        cacheExtent: 500, // Cache 500 pixels worth of items
                        addAutomaticKeepAlives:
                            false, // Don't keep off-screen items alive
                        addRepaintBoundaries:
                            true, // Add repaint boundaries for better performance
                        physics: AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.only(
                          left: FlavorConfig.usesNewHomeDesign ? 12.w : 16,
                          right: FlavorConfig.usesNewHomeDesign ? 12.w : 16,
                          top: FlavorConfig.usesNewHomeDesign ? 12.h : 16,
                          // The new home design docks the tab bar, so no
                          // floating-nav clearance is needed.
                          bottom:
                              FlavorConfig.usesNewHomeDesign
                                  ? 16
                                  : 16 +
                                      77.h +
                                      MediaQuery.of(context).padding.bottom,
                        ),
                        itemCount: controller.mt5Accounts.length,
                        itemBuilder: (context, index) {
                          final account = controller.mt5Accounts[index];
                          return Container(
                            margin: EdgeInsets.only(
                              bottom:
                                  FlavorConfig.usesNewHomeDesign ? 10.h : 16,
                            ),
                            child: _buildAccountCard(account),
                          );
                        },
                      ),
                    ),
                // Overlay loading indicator
                controller.isLoadingMT5Accounts.value
                    ? Center(child: CommonLoadingWidget(isFullScreen: true))
                    : SizedBox.shrink(),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }

  /// Puts the admin's active notices above the dashboard body; the banner
  /// collapses to nothing when there are no notices.
  Widget _withNotices(Widget body) {
    return Column(
      children: [
        const ActiveNoticesBanner(),
        Expanded(child: body),
      ],
    );
  }

  void _showAccountInfoBottomSheet(MT5Account account) {
    Get.bottomSheet(
      AccountInfoBottomSheet(account: account),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }

  void _showAccountMenuBottomSheet(MT5Account account) {
    Get.bottomSheet(
      AccountMenuBottomSheet(account: account),
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
    );
  }

  Widget _buildAccountCard(MT5Account account) {
    final dashboardController = Get.find<DashboardController>();

    return Obx(() {
      final accountInfo = dashboardController.getAccountInfo(
        account.metaAccountNumber,
      );

      if (FlavorConfig.usesNewHomeDesign) {
        return _buildAccountCardNew(account, accountInfo);
      }
      return _buildAccountCardContent(account, accountInfo);
    });
  }

  /// New home design: centred empty state, still scrollable so
  /// pull-to-refresh keeps working.
  Widget _buildEmptyStateNew() {
    final languageService = Get.find<LanguageService>();
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: DashboardEmptyStateNew(
                illustration: FutureBuilder<Widget>(
                  future: SvgColorHelper.loadSvgWithColor(
                    assetPath: 'assets/svg/deshboard/no_account.svg',
                    targetColor: AppColors.primary,
                    colorToReplace: '#5F259E',
                    height: 64.r,
                    width: 64.r,
                  ),
                  builder: (context, snapshot) {
                    return snapshot.data ?? SizedBox.square(dimension: 64.r);
                  },
                ),
                title: languageService.tr('dashboard_new_account_title'),
                description: languageService.tr(
                  'dashboard_new_account_description',
                ),
                realLabel: languageService.tr('dashboard_open_real_account'),
                onOpenReal: controller.openRealAccount,
                demoLabel: languageService.tr('dashboard_open_demo_account'),
                onOpenDemo: controller.openDemoAccount,
              ),
            ),
          ),
        );
      },
    );
  }

  /// New home design account card: same actions as
  /// [_buildAccountCardContent], compact layout.
  Widget _buildAccountCardNew(MT5Account account, AccountInfo? accountInfo) {
    final languageService = Get.find<LanguageService>();
    final bool isLive = account.accountType.toLowerCase() == 'live';
    final double equity =
        accountInfo?.equity ?? double.tryParse(account.equity) ?? 0.0;
    final double balance =
        accountInfo?.balance ?? double.tryParse(account.balance) ?? 0.0;
    final double profit = accountInfo?.profit ?? 0.0;
    // A new account's opening credit arrives in mt5accounts/get before the
    // live socket has data for it.
    final double credit =
        accountInfo?.credit ?? double.tryParse(account.credit) ?? 0.0;
    final Color profitColor =
        profit > 0
            ? AppColors.green
            : profit < 0
            ? AppColors.error
            : AppColors.textPrimary;

    return DashboardAccountCardNew(
      accountNumber: account.metaAccountNumber,
      accountTypeLabel: account.accountType.capitalizeFirst ?? '',
      isLive: isLive,
      groupName: account.masterGroupId,
      isScratchCard: account.isScratchCardAccount,
      activeLabel:
          account.isPrimaryAccount
              ? languageService.trf('dashboard_active', 'Active')
              : null,
      badge:
          account.enrollmentBadge != null
              ? AccountEnrollmentBadge(account: account)
              : null,
      metrics: [
        DashboardAccountMetric(
          label: languageService.tr('dashboard_equity'),
          value: CurrencyFormat.amount(equity, account),
        ),
        DashboardAccountMetric(
          label: languageService.tr('dashboard_balance'),
          value: CurrencyFormat.amount(balance, account),
        ),
        DashboardAccountMetric(
          label: languageService.tr('dashboard_total_pl'),
          value: CurrencyFormat.amount(profit, account),
          valueColor: profitColor,
        ),
        if (credit > 0)
          DashboardAccountMetric(
            label: languageService.tr('Credit'),
            value: CurrencyFormat.amount(credit, account),
          ),
      ],
      actions: [
        DashboardAccountAction(
          label: languageService.tr('trade_title'),
          svgAsset: 'assets/svg/bottom_navigation/candle_bold.svg',
          color: AppColors.primary,
          onTap: () => _openTradeForAccount(account),
        ),
        DashboardAccountAction(
          label: languageService.tr('dashboard_deposit'),
          svgAsset: 'assets/svg/deshboard/money-recive.svg',
          color: AppColors.green,
          onTap: () {
            if (isLive) {
              controller.onDepositRealAccount(account.metaAccountNumber);
            } else {
              controller.onDeposit(account.metaAccountNumber);
            }
          },
        ),
        isLive
            ? DashboardAccountAction(
              label: languageService.tr('dashboard_withdraw'),
              svgAsset: 'assets/svg/deshboard/money-send.svg',
              color: AppColors.error,
              onTap: () => controller.onWithdraw(account.metaAccountNumber),
            )
            : DashboardAccountAction(
              label: languageService.tr('more_settings'),
              svgAsset: 'assets/svg/bottom_navigation/setting.svg',
              color: AppColors.primary,
              onTap: () => controller.onSettings(account.metaAccountNumber),
            ),
      ],
      infoTooltip: languageService.trf('dashboard_account_info', 'Account info'),
      onInfo: () => _showAccountInfoBottomSheet(account),
      menuTooltip: languageService.trf('dashboard_more_options', 'More options'),
      onMenu: () => _showAccountMenuBottomSheet(account),
      switchLabel:
          account.isPrimaryAccount
              ? null
              : languageService.tr('dashboard_switch_to_trade'),
      onSwitch:
          account.isPrimaryAccount ? null : () => _switchToAccount(account),
    );
  }

  Future<void> _openTradeForAccount(MT5Account account) async {
    final accountController = Get.find<AccountController>();
    await accountController.setActiveMT5Account(account.metaAccountNumber);
    onNavigateToTab?.call(2);
  }

  /// Switches in the background and stays on the dashboard, like the old card.
  void _switchToAccount(MT5Account account) {
    Get.find<AccountController>()
        .setActiveMT5Account(account.metaAccountNumber)
        .catchError((Object e) {
          if (kDebugMode) {
            print('Account switch failed: $e');
          }
        });
  }

  Widget _buildAccountCardContent(
    MT5Account account,
    AccountInfo? accountInfo,
  ) {
    final languageService = Get.find<LanguageService>();
    // A new account's opening credit arrives in mt5accounts/get before the
    // live socket has data for it.
    final double credit =
        accountInfo?.credit ?? double.tryParse(account.credit) ?? 0.0;
    return Container(
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.whiteColor,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.border.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Account Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    account.metaAccountNumber,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                      height: 1.4,
                    ),
                  ),
                  SizedBox(width: 8),
                  Container(
                    height: 22,
                    width: 42,
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    alignment: Alignment.center,
                    // padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color:
                          account.accountType == 'live'
                              ? AppColors.isDarkMode
                                  ? AppColors.primary.withOpacity(0.1)
                                  : AppColors.primary
                              : AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      account.accountType.capitalizeFirst ?? '',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: _accountTypeBadgeTextColor(account.accountType),
                      ),
                    ),
                  ),
                  if (account.masterGroupId.toLowerCase() == 'scratchcard') ...[
                    SizedBox(width: 8),
                    BrandLogo(
                      source: "assets/svg/more/scratch.svg",
                      height: 22,
                      width: 22,
                      color: AppColors.primary,
                    ),
                  ],
                  if (account.enrollmentBadge != null) ...[
                    SizedBox(width: 6),
                    AccountEnrollmentBadge(account: account),
                  ],
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            languageService.tr('dashboard_equity'),
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              fontWeight: FontWeight.w400,
                              color: AppColors.icongrey,
                            ),
                          ),
                          Text(
                            accountInfo != null
                                ? CurrencyFormat.amount(
                                  accountInfo.equity,
                                  account,
                                )
                                : CurrencyFormat.amount(
                                  double.tryParse(account.equity) ?? 0.0,
                                  account,
                                ),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textPrimary,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(width: 4),
                      InkWell(
                        onTap: () => _showAccountInfoBottomSheet(account),
                        child: SvgPicture.asset(
                          "assets/svg/info-circle.svg",
                          height: 24,
                          width: 24,
                        ),
                      ),
                    ],
                  ),
                  if (credit > 0)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 28),
                      child: Text(
                        '${languageService.tr('Credit')} ${CurrencyFormat.amount(credit, account)}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppColors.icongrey,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),

          // Account Type
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              RichText(
                textAlign: TextAlign.start,
                text: TextSpan(
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withAlpha(50),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          account.accountType.capitalizeFirst ?? '',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w400,
                            height: 1.4,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),

                    TextSpan(
                      text: '\t${account.masterGroupId}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w400,
                        color: AppColors.icongrey,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          SizedBox(height: 16),

          // Action Buttons
          Row(
            children: [
              // Trade icon with InkWell
              InkWell(
                onTap: () async {
                  // Call setActiveMT5Account which handles socket reconnection
                  final accountController = Get.find<AccountController>();
                  await accountController.setActiveMT5Account(
                    account.metaAccountNumber,
                  );
                  // Navigate to Trade screen (index 2) and update bottom navigation
                  if (onNavigateToTab != null) {
                    onNavigateToTab!(2); // Trade screen is at index 2
                  }
                },
                borderRadius: BorderRadius.circular(5.r),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    vertical: 10.h,
                    horizontal: 8.w,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.cardBackGround,
                    borderRadius: BorderRadius.circular(5.r),
                  ),
                  child: SvgPicture.asset(
                    "assets/svg/bottom_navigation/candle_bold.svg",
                    height: 22.h,
                    color: AppColors.primary,
                  ),
                ),
              ),
              SizedBox(width: 8.w),

              // First Action (Always present)
              Expanded(
                flex: 1,
                child: _buildActionButton(
                  color: AppColors.green,
                  isSvg: true,
                  icon: Icons.add,
                  svg: 'assets/svg/deshboard/money-recive.svg',
                  // label: account.actions[0],
                  label: languageService.tr('dashboard_deposit'),
                  onTap: () {
                    if (account.accountType.toLowerCase() == 'live') {
                      controller.onDepositRealAccount(
                        account.metaAccountNumber,
                      );
                    } else {
                      controller.onDeposit(account.metaAccountNumber);
                    }
                  },
                ),
              ),

              SizedBox(width: 8.w),

              // Second Action
              Expanded(
                flex: 1,
                child: _buildActionButton(
                  color:
                      account.accountType.toLowerCase() == 'live'
                          ? AppColors.error
                          : AppColors.primary,
                  isSvg: true,
                  svg:
                      account.accountType.toLowerCase() == 'live'
                          ? "assets/svg/deshboard/money-send.svg"
                          : "assets/svg/bottom_navigation/setting.svg",
                  icon:
                      account.accountType.toLowerCase() == 'live'
                          ? Icons.trending_down
                          : Icons.settings,
                  label:
                      account.accountType.toLowerCase() == 'live'
                          ? languageService.tr('dashboard_withdraw')
                          : languageService.tr('more_settings'),
                  onTap: () {
                    if (account.accountType.toLowerCase() == 'live') {
                      controller.onWithdraw(account.metaAccountNumber);
                    } else {
                      controller.onSettings(account.metaAccountNumber);
                    }
                  },
                ),
              ),

              SizedBox(width: 6.w),

              // Three dots button with onTap functionality
              Container(
                padding: EdgeInsets.symmetric(vertical: 10.h, horizontal: 5.w),
                decoration: BoxDecoration(
                  color: AppColors.cardBackGround,
                  borderRadius: BorderRadius.circular(5.r),
                ),
                child: GestureDetector(
                  onTap: () => _showAccountMenuBottomSheet(account),
                  child: SvgPicture.asset(
                    "assets/svg/deshboard/Three_dot.svg",
                    height: 21.h,
                    color: AppColors.primary,
                  ),
                ),
              ),

              // More Options
            ],
          ),

          // Switch to Trade Button (only for some accounts)
          if (!account.isPrimaryAccount) ...[
            SizedBox(height: 14),
            Container(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () {
                  // ✅ FIX: Switch account in background, stay on current screen
                  // Same flow as account_header_widget.dart
                  final accountController = Get.find<AccountController>();
                  // Call setActiveMT5Account in background (not awaited)
                  accountController
                      .setActiveMT5Account(account.metaAccountNumber)
                      .catchError((e) {
                        if (kDebugMode) {
                          print('Account switch failed: $e');
                        }
                      });
                },
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SvgPicture.asset(
                      "assets/svg/deshboard/switch_icon.svg",
                      height: 18,
                      color: AppColors.primary,
                    ),
                    SizedBox(width: 8),
                    Text(
                      languageService.tr('dashboard_switch_to_trade'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActionButton({
    bool? isSvg,
    String? svg,
    required Color color,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Builder(
      builder: (context) {
        // Get screen width for responsive sizing
        final screenWidth = MediaQuery.of(context).size.width;
        // Calculate responsive font size based on screen width
        // Small devices (< 400px): 11sp, Medium (400-600px): 12sp, Large (> 600px): 13sp
        final double fontSize =
            screenWidth < 400
                ? 11.sp
                : screenWidth < 600
                ? 12.sp
                : 13.sp;

        return GestureDetector(
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: 40.h),
            padding: EdgeInsets.symmetric(vertical: 10.h, horizontal: 4.w),
            decoration: BoxDecoration(
              color: color.withAlpha(20),
              borderRadius: BorderRadius.circular(5.r),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                (isSvg == true)
                    ? SvgPicture.asset(
                      svg!,
                      height: 16.h,
                      width: 16.w,
                      color: color,
                    )
                    : Icon(icon, color: AppColors.primary, size: 16.sp),
                SizedBox(width: 4.w),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w500,
                      color: color,
                      height: 1.2,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

Color _accountTypeBadgeTextColor(String accountType) {
  if (accountType.toLowerCase() == 'live') {
    return AppColors.onColoredBackground;
  }
  return AppColors.isDarkMode ? AppColors.textPrimary : AppColors.primary;
}

class AccountInfoBottomSheet extends StatelessWidget {
  final MT5Account account;

  const AccountInfoBottomSheet({Key? key, required this.account})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    final dashboardController = Get.find<DashboardController>();

    return Obx(() {
      final accountInfo = dashboardController.getAccountInfo(
        account.metaAccountNumber,
      );

      return _buildContent(context, accountInfo);
    });
  }

  Widget _buildContent(BuildContext context, AccountInfo? accountInfo) {
    final languageService = Get.find<LanguageService>();
    // Falls back to mt5accounts/get while the live socket has no data yet.
    final double credit =
        accountInfo?.credit ?? double.tryParse(account.credit) ?? 0.0;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.whiteColor,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(40),
          topRight: Radius.circular(40),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag indicator
          Container(
            margin: EdgeInsets.only(top: 12, bottom: 20),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Account Header
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Account Info
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          account.metaAccountNumber,
                          style: TextStyle(
                            fontSize: 16.sp,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        SizedBox(width: 8),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color:
                                account.accountType == 'live'
                                    ? AppColors.primary.withValues(alpha: 0.1)
                                    : AppColors.primary.withAlpha(51),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            account.accountType.capitalizeFirst ?? '',
                            style: TextStyle(
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w600,
                              color: _accountTypeBadgeTextColor(
                                account.accountType,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          WidgetSpan(
                            child: Container(
                              height: 15.h,
                              // width: 29.w,
                              padding: EdgeInsets.only(left: 4.w, right: 4.w),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withAlpha(50),
                                borderRadius: BorderRadius.circular(2.r),
                              ),
                              child: Text.rich(
                                TextSpan(
                                  text: account.tradingServer.capitalizeFirst,
                                  style: AppTextStyles.grey10400,
                                ),
                              ),
                            ),
                          ),
                          TextSpan(
                            text: "  ${account.masterGroupId}",
                            style: AppTextStyles.grey10400,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // Equity Info
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      languageService.tr('dashboard_equity'),
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: AppColors.icongrey,
                        height: 1.4,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          accountInfo != null
                              ? '${CurrencyFormat.symbol(account)}${accountInfo.equity.toStringAsFixed(2)} ${CurrencyFormat.code(account)}'
                              : '${CurrencyFormat.symbol(account)}${account.equity} ${CurrencyFormat.code(account)}',
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),

          SizedBox(height: 24),

          // Account Details
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                _buildDetailRow(
                  languageService.tr('dashboard_balance'),
                  accountInfo != null
                      ? (account.isCentAccount
                          ? CurrencyFormat.amountWithCode(accountInfo.balance, account)
                          : PrecisionHelper.formatMoney(accountInfo.balance))
                      : '${CurrencyFormat.symbol(account)}${account.balance} ${CurrencyFormat.code(account)}',
                ),
                if (credit > 0)
                  _buildDetailRow(
                    languageService.tr('Credit'),
                    account.isCentAccount
                        ? CurrencyFormat.amountWithCode(credit, account)
                        : PrecisionHelper.formatMoney(credit),
                  ),
                _buildDetailRow(
                  languageService.tr('dashboard_equity'),
                  accountInfo != null
                      ? (account.isCentAccount
                          ? CurrencyFormat.amountWithCode(accountInfo.equity, account)
                          : PrecisionHelper.formatMoney(accountInfo.equity))
                      : '${CurrencyFormat.symbol(account)}${account.equity} ${CurrencyFormat.code(account)}',
                ),
                _buildDetailRow(
                  languageService.tr('dashboard_total_pl'),
                  accountInfo != null
                      ? '${CurrencyFormat.symbol(account)}${accountInfo.profit.toStringAsFixed(2)} ${CurrencyFormat.code(account)}'
                      : '${CurrencyFormat.symbol(account)}0.00 ${CurrencyFormat.code(account)}',
                ),
                _buildDetailRow(
                  languageService.tr('trade_metric_margin'),
                  accountInfo != null
                      ? '${CurrencyFormat.symbol(account)}${accountInfo.margin.toStringAsFixed(2)} ${CurrencyFormat.code(account)}'
                      : '${CurrencyFormat.symbol(account)}${account.margin} ${CurrencyFormat.code(account)}',
                ),
                _buildDetailRow(
                  languageService.tr('trade_metric_free_margin'),
                  accountInfo != null
                      ? '${CurrencyFormat.symbol(account)}${accountInfo.marginFree.toStringAsFixed(2)} ${CurrencyFormat.code(account)}'
                      : '${CurrencyFormat.symbol(account)}${account.freeMargin} ${CurrencyFormat.code(account)}',
                ),
                _buildDetailRow(
                  languageService.tr('trade_metric_margin_level'),
                  accountInfo != null && accountInfo.marginLevel > 0
                      ? '${accountInfo.marginLevel.toStringAsFixed(2)}%'
                      : account.marginLevel.isNotEmpty &&
                          account.marginLevel != '0'
                      ? '${account.marginLevel}%'
                      : '-',
                ),
                _buildDetailRow(
                  languageService.tr('dashboard_max_leverage'),
                  '1:500',
                ),
              ],
            ),
          ),

          SizedBox(height: 24),

          // Original Action Buttons (Deposit, Withdraw, Transfer)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 24,
              vertical: MediaQuery.of(context).padding.bottom > 0 ? 0 : 16,
            ),
            child: Row(
              children: [
                Expanded(
                  child: _buildActionButton(
                    isSvg: true,
                    color: AppColors.green,
                    svg: 'assets/svg/deshboard/money-recive.svg',
                    icon: Icons.arrow_upward,
                    label: languageService.tr('dashboard_deposit'),
                    onTap: () {
                      Get.back(closeOverlays: true);
                      if (account.accountType.toLowerCase() == 'live') {
                        Get.find<DashboardController>().onDepositRealAccount(
                          account.metaAccountNumber,
                        );
                      } else {
                        Get.find<DashboardController>().onDeposit(
                          account.metaAccountNumber,
                        );
                      }
                    },
                  ),
                ),
                SizedBox(width: 12),
                account.accountType.toLowerCase() == 'live'
                    ? Expanded(
                      child: _buildActionButton(
                        isSvg: true,
                        color: AppColors.error,
                        svg: 'assets/svg/deshboard/money-send.svg',
                        icon: Icons.arrow_downward,
                        label: languageService.tr('dashboard_withdraw'),
                        onTap: () {
                          Get.back(closeOverlays: true);
                          Get.find<DashboardController>().onWithdraw(
                            account.metaAccountNumber,
                          );
                        },
                      ),
                    )
                    : SizedBox.shrink(),
                SizedBox(width: 12),
                Expanded(
                  child: _buildActionButton(
                    color: AppColors.primary,
                    icon: Icons.swap_horiz,
                    label: languageService.tr('dashboard_transfer'),
                    onTap: () {
                      Get.back(closeOverlays: true);
                      Get.to(() => InternalTransferScreen());
                    },
                  ),
                ),
              ],
            ),
          ),

          SizedBox(height: 32),

          SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 16.sp,
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w400,
              height: 1.375,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 14.sp,
              color: AppColors.icongrey,
              fontWeight: FontWeight.w400,
              height: 1.57,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    IconData? icon,
    bool? isSvg,
    String? svg,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      height: 50,
      alignment: Alignment.center,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: color.withAlpha(20),
          foregroundColor: AppColors.whiteColor,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: 0,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            (isSvg == true)
                ? SvgPicture.asset(svg!, height: 18, width: 18, color: color)
                : Icon(icon, size: 18, color: color),
            SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 14.sp,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AccountMenuBottomSheet extends StatelessWidget {
  final MT5Account account;

  const AccountMenuBottomSheet({Key? key, required this.account})
    : super(key: key);

  // isInvestor=true resets the investor (read-only) password via
  // /mt5accounts/resetinvestorpassword instead of changing the master password.
  void _showMT5ChangePasswordDialog({bool isInvestor = false}) {
    final passwordController = TextEditingController();
    final confirmPasswordController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final authService = Get.find<AuthService>();
    final languageService = Get.find<LanguageService>();
    final isLoading = false.obs;
    final obscurePassword = true.obs;
    final obscureConfirmPassword = true.obs;

    Get.dialog(
      WillPopScope(
        onWillPop: () async => false,
        child: Dialog(
          backgroundColor: AppColors.whiteColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          insetPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 24.h),
          child: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.all(24.w),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      languageService.tr(
                        isInvestor
                            ? 'dashboard_reset_investor_password'
                            : 'change_master_password',
                      ),
                      style: TextStyle(
                        fontSize: 20.sp,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Text(
                      TranslationUtils.trArgs('dashboard_screen_account', {'meta_account_number': '${account.metaAccountNumber}'}),
                      style: TextStyle(
                        fontSize: 14.sp,
                        color: AppColors.textGrey,
                      ),
                    ),
                    SizedBox(height: 24.h),
                    Obx(
                      () => RTLHelper.rtlTextField(
                        controller: passwordController,
                        obscureText: obscurePassword.value,
                        style: TextStyle(
                          fontSize: 14.sp,
                          color: AppColors.textGrey,
                        ),
                        hintText: languageService.tr(
                          'create_account_create_mt5_password',
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return TranslationUtils.tr('validation_password_required');
                          }
                          if (value.length < 6) {
                            return TranslationUtils.tr('create_password_requirements');
                          }
                          return null;
                        },
                        decoration: InputDecoration(
                          labelStyle: TextStyle(
                            fontSize: 14.sp,
                            color: AppColors.textGrey,
                          ),
                          floatingLabelStyle: TextStyle(
                            color: AppColors.textGrey,
                          ),
                          labelText: TranslationUtils.tr('create_password_new'),
                          hintText: TranslationUtils.tr('dashboard_screen_enter_new_password'),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscurePassword.value
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                            ),
                            onPressed: () {
                              obscurePassword.value = !obscurePassword.value;
                            },
                          ),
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
                            borderSide: BorderSide(
                              color: AppColors.primary,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 16.h),
                    Obx(
                      () => RTLHelper.rtlTextField(
                        controller: confirmPasswordController,
                        obscureText: obscureConfirmPassword.value,
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return TranslationUtils.tr('change_password_screen_please_confirm_your_password');
                          }
                          if (value != passwordController.text) {
                            return TranslationUtils.tr('validation_password_mismatch');
                          }
                          return null;
                        },
                        decoration: InputDecoration(
                          labelText: TranslationUtils.tr('register_confirm_password'),
                          hintText: TranslationUtils.tr('dashboard_screen_confirm_new_password'),
                          floatingLabelStyle: TextStyle(
                            color: AppColors.textGrey,
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscureConfirmPassword.value
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                            ),
                            onPressed: () {
                              obscureConfirmPassword.value =
                                  !obscureConfirmPassword.value;
                            },
                          ),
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
                            borderSide: BorderSide(
                              color: AppColors.primary,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 24.h),
                    Obx(
                      () => SizedBox(
                        width: double.infinity,
                        height: 46.h,
                        child: ElevatedButton(
                          onPressed:
                              isLoading.value
                                  ? null
                                  : () async {
                                    if (formKey.currentState!.validate()) {
                                      isLoading.value = true;
                                      try {
                                        final mt5Account =
                                            account.metaAccountNumber;
                                        final newPassword =
                                            passwordController.text.trim();
                                        final response =
                                            isInvestor
                                                ? await authService
                                                    .resetInvestorPassword(
                                                      mt5Account: mt5Account,
                                                      newPassword: newPassword,
                                                    )
                                                : await authService
                                                    .changePassword(
                                                      mt5Account: mt5Account,
                                                      newPassword: newPassword,
                                                    );

                                        if (response.success) {
                                          CustomToastService.showSuccess(
                                            message:
                                                response.data?['message'] ??
                                                TranslationUtils.tr('dashboard_screen_password_changed_successfully'),
                                          );
                                          Get.back(closeOverlays: true);
                                        } else {
                                          CustomToastService.showError(
                                            message:
                                                response.message ??
                                                TranslationUtils.tr('dashboard_screen_failed_to_change_password'),
                                          );
                                        }
                                      } catch (e) {
                                        CustomToastService.showError(
                                          message: TranslationUtils.trArgs('edit_subscription_sheet_error', {'e': '$e'}),
                                        );
                                      } finally {
                                        isLoading.value = false;
                                      }
                                    }
                                  },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            disabledBackgroundColor: AppColors.border,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child:
                              isLoading.value
                                  ? SizedBox(
                                    width: 20.w,
                                    height: 20.h,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        AppColors.whiteColor,
                                      ),
                                    ),
                                  )
                                  : Text(
                                    TranslationUtils.tr('change_password'),
                                    style: TextStyle(
                                      fontSize: 14.sp,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.whiteColor,
                                    ),
                                  ),
                        ),
                      ),
                    ),
                    SizedBox(height: 12.h),
                    SizedBox(
                      width: double.infinity,
                      height: 46.h,
                      child: OutlinedButton(
                        onPressed: () => Get.back(closeOverlays: true),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: AppColors.primary),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          languageService.tr('navigation_cancel'),
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final languageService = Get.find<LanguageService>();
    return Container(
      decoration: BoxDecoration(
        color: AppColors.whiteColor,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag indicator
          Container(
            margin: EdgeInsets.only(top: 8, bottom: 16),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Menu Items
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                _buildMenuItem(
                  icon: Icons.swap_horiz,
                  label: languageService.tr('dashboard_transfer'),
                  onTap: () {
                    Get.back(closeOverlays: true);
                    Get.to(() => InternalTransferScreen());
                  },
                ),
                SizedBox(height: 8),
                _buildMenuItem(
                  svgPath: 'assets/svg/more/bonus.svg',
                  label: languageService.tr('dashboard_bonus'),
                  onTap: () {
                    Get.back(closeOverlays: true);
                    Get.toNamed(AppPages.BONUS);
                  },
                ),
                SizedBox(height: 8),
                _buildMenuItem(
                  icon: Icons.history,
                  label: languageService.tr('dashboard_history'),
                  onTap: () {
                    Get.back(closeOverlays: true);
                    Get.to(
                      () => TransactionHistoryScreen(),
                      arguments: {'from': 'dashboard'},
                    );
                  },
                ),
                // if (account.tradingServer.toLowerCase() == 'mt5' &&
                //     account.masterGroupId.toLowerCase() != 'scratchcard') ...[
                  SizedBox(height: 8),
                  _buildMenuItem(
                    icon: Icons.lock,
                    label: languageService.tr('change_password'),
                    onTap: () {
                      Get.back(closeOverlays: true);
                                      _showMT5ChangePasswordDialog();
                    },
                  ),
                  SizedBox(height: 8),
                  _buildMenuItem(
                    icon: Icons.vpn_key_outlined,
                    label: languageService.tr(
                      'dashboard_reset_investor_password',
                    ),
                    onTap: () {
                      Get.back(closeOverlays: true);
                      _showMT5ChangePasswordDialog(isInvestor: true);
                    },
                  ),
                  SizedBox(height: 8),
                  _buildMenuItem(
                    icon: Icons.edit_outlined,
                    label: languageService.tr('account_rename_title'),
                    onTap: () {
                      Get.back();
                      Get.dialog(RenameAccountDialog(account: account));
                    },
                  ),
                // ],
                if (account.leverageChangeAllowed) ...[
                  SizedBox(height: 8),
                  _buildMenuItem(
                    icon: Icons.trending_up,
                    label: TranslationUtils.tr('trade_leverage'),
                    onTap: () {
                      print('Leverage: ${account.leverageId}');
                      Get.back(closeOverlays: true);
                      Get.to(
                        () => ChangeLeverageScreen(
                          accountNumber: account.metaAccountNumber,
                          currentLeverage: account.leverageId,
                          leverageOptions: account.leverageOptions,
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),

          SizedBox(height: 16),

          // Cancel Button
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Container(
              margin: EdgeInsets.only(bottom: 10.h),

              width: double.infinity,
              child: TextButton(
                onPressed: () => Get.back(closeOverlays: true),
                child: Text(
                  languageService.tr('navigation_cancel'),
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w500,
                    color: AppColors.error,
                  ),
                ),
              ),
            ),
          ),

          SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildMenuItem({
    IconData? icon,
    String? svgPath,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            if (svgPath != null)
              SvgPicture.asset(
                svgPath,
                width: 22.w,
                height: 22.h,
                colorFilter: ColorFilter.mode(AppColors.primary, BlendMode.srcIn),
              )
            else if (icon != null)
              Icon(icon, size: 22, color: AppColors.primary),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Icon(Icons.arrow_forward_ios, size: 14, color: AppColors.icongrey),
          ],
        ),
      ),
    );
  }
}

class OpenAccountBottomSheet extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final DashboardController controller = Get.find<DashboardController>();
    final languageService = Get.find<LanguageService>();
    return Container(
      decoration: BoxDecoration(
        color: AppColors.whiteColor,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20.r),
          topRight: Radius.circular(20.r),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle Bar
              Container(
                margin: EdgeInsets.only(top: 12.h),
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2.r),
                ),
              ),

              SizedBox(height: 24.h),

              // Title
              Text(
                languageService.tr('dashboard_open_account'),
                style: TextStyle(
                  fontSize: 20.sp,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),

              SizedBox(height: 8.h),

              // Subtitle
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 40.w),
                child: Text(
                  languageService.tr('dashboard_open_account_subtitle'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14.sp,
                    color: AppColors.textGrey,
                    height: 1.4,
                  ),
                ),
              ),

              SizedBox(height: 15.h),

              // Real Account Button
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 32.w),
                child: GestureDetector(
                  onTap: controller.openRealAccount,
                  child: Container(
                    decoration: BoxDecoration(
                      // color: AppColors.primary,
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(vertical: 8.h),
                    child: Center(
                      child: Text(
                        languageService.tr('dashboard_live'),
                        style: TextStyle(
                          fontSize: 16.sp,
                          fontWeight: FontWeight.w500,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              SizedBox(height: 8.h),

              // Demo Account Button
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 32.w),
                child: GestureDetector(
                  onTap: controller.openDemoAccount,
                  child: Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(vertical: 8.h),
                    child: Center(
                      child: Text(
                        languageService.tr('dashboard_demo'),
                        style: TextStyle(
                          fontSize: 16.sp,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              SizedBox(height: 8.h),

              // Cancel Button
              GestureDetector(
                onTap: () => Get.back(closeOverlays: true),
                child: Container(
                  padding: EdgeInsets.symmetric(vertical: 12.h),
                  child: Center(
                    child: Text(
                      languageService.tr('navigation_cancel'),
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w500,
                        color: AppColors.error,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
