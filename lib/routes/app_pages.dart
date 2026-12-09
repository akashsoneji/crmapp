import 'package:get/get.dart';
import 'package:crm_app/widgets/kyc_lock_gate.dart';
import 'package:crm_app/bindings/more_bindings.dart';
import 'package:crm_app/bindings/ticket_binding.dart';
import 'package:crm_app/screens/home/kyc/kyc_bank_screen.dart';
import 'package:crm_app/screens/home/kyc/bank_list_screen.dart';
import 'package:crm_app/screens/home/more/bonus/bonus_screen.dart';
import 'package:crm_app/screens/home/more/copytrading/copy_trading_hub_screen.dart';
import 'package:crm_app/screens/copy_trading/copy_trading_main_screen.dart';
import 'package:crm_app/screens/copy_trading/trader_details_screen.dart';
import 'package:crm_app/bindings/demo_contest_binding.dart';
import 'package:crm_app/screens/home/more/demo_contest/contest_details_screen.dart';
import 'package:crm_app/screens/home/more/demo_contest/contest_rules_screen.dart';
import 'package:crm_app/screens/home/more/demo_contest/demo_contest_screen.dart';
import 'package:crm_app/screens/home/more/demo_contest/join_contest_screen.dart';
import 'package:crm_app/screens/home/more/demo_contest/leaderboard_screen.dart';
import 'package:crm_app/screens/home/more/demo_contest/my_contest_history_screen.dart';
import 'package:crm_app/screens/demo_contest/presentation/pages/demo_contest_my_stats_screen.dart';
import 'package:crm_app/screens/home/more/demo_contest/winners_screen.dart';
import 'package:crm_app/screens/home/more/finance/finance_screen.dart';
import 'package:crm_app/screens/home/more/finance/payment_methods_screen.dart';
import 'package:crm_app/screens/finance_v2/finance_flow_switch.dart';
import 'package:crm_app/screens/home/more/ib_dashboard/ib_dashboard_screen.dart';
import 'package:crm_app/screens/home/more/ib_dashboard/ib_main_screen.dart';
import 'package:crm_app/screens/ibm/presentation/pages/ibm_main_shell.dart';
import 'package:crm_app/screens/ibm/presentation/pages/ibm_application_screen.dart';
import 'package:crm_app/screens/home/more/setting/setting_screen.dart';
import 'package:crm_app/screens/home/more/support/support_screen.dart';
import 'package:crm_app/screens/home/more/ticket/create_ticket_screen.dart';
import 'package:crm_app/screens/home/more/ticket/ticket_detail_screen.dart';
import 'package:crm_app/screens/home/more/ticket/ticket_list_screen.dart';
import 'package:crm_app/screens/home/more/tools_education/tools_education_screen.dart';
import 'package:crm_app/screens/home/more/partnership_program_screen.dart';
import 'package:crm_app/screens/home/more/more_screen.dart';
import 'package:crm_app/screens/home/open_account_screen.dart';
import 'package:crm_app/screens/home/choose_account_screen.dart';
import 'package:crm_app/screens/home/create_crm_app_account_screen.dart';
import 'package:crm_app/screens/home/chart_screen.dart';
import '../bindings/deposit_binding.dart';
import '../bindings/payment_method_binding.dart';
import '../bindings/tenax_broker_binding.dart';
import '../screens/auth/broker/tenax_broker_info_screen.dart';
import '../screens/auth/broker/tenax_broker_selection_screen.dart';
import '../screens/auth/splash/splash_screen.dart';
import '../screens/auth/getstart/get_started_screen.dart';
import '../screens/auth/getstart/login_screen.dart';
import '../screens/auth/register/create_account_screen.dart';
import '../screens/auth/register/legal_documents_screen.dart';
import '../screens/auth/register/privacy_policy_screen.dart';
import '../screens/auth/register/account_created_screen.dart';
import '../screens/auth/password/forgot_password_screen.dart';
import '../screens/auth/password/verify_code_screen.dart';
import '../screens/auth/password/create_new_password_screen.dart';
import '../screens/home/change_password_screen.dart';
import '../screens/home/more/two_factor_auth_screen.dart';
import '../screens/home/more/active_sessions_screen.dart';
import '../screens/home/more/login_activity_screen.dart';
import '../screens/auth/google_login_otp_screen.dart';
import '../screens/home/more/chat_with_us_screen.dart';
import '../screens/home/more/edit_profile_screen.dart';
import '../screens/home/more/view_profile_screen.dart';
import '../screens/home/more/finance/deposit_screen.dart';
import '../screens/home/more/finance/internal_transfer_history_screen.dart';
import '../screens/home/more/finance/trader_transfer_screen.dart';
import '../controllers/finance/trader_transfer_controller.dart';
import '../screens/home/more/finance/internal_transfer_screen.dart';
import '../screens/home/more/finance/wallet_screen.dart';
import '../screens/home/more/finance/withdrawal_screen.dart';
import '../screens/home/kyc/kyc_success_screen.dart';
import '../screens/home/kyc/unified_compliance_wizard_screen.dart';
import '../screens/home/more/finance/transaction_history_screen.dart';
import '../screens/home/trading_home_screen.dart';
import '../screens/home/order_confirmation_screen.dart';
import '../screens/settings/language_selector_screen.dart';
import '../screens/settings/account_management_screen.dart';
import '../screens/brand_test_screen.dart';
import '../screens/copy_trading/settings/wallet_screen.dart';
import '../screens/copy_trading/finance/deposit_screen.dart';
import '../screens/copy_trading/finance/payment_methods_screen.dart';
import '../screens/copy_trading/settings/invite_friend_screen.dart';
import '../screens/copy_trading/finance/internal_transfer_screen.dart';
import '../bindings/splash_binding.dart';
// PMAM screens
import '../screens/home/more/pmam/pmam_main_screen.dart';
import '../screens/home/more/pmam/pmam_become_manager_screen.dart';
import '../screens/home/more/pmam/pmam_manager_dashboard_screen.dart';
import '../screens/home/more/pmam/pmam_manager_portal_screen.dart';
import '../screens/home/more/pmam/pmam_create_plan_screen.dart';
import '../screens/home/more/pmam/pmam_investor_portal_screen.dart';
import '../screens/home/more/pmam/pmam_my_investment_screen.dart';
import '../screens/home/more/pmam/pmam_manager_detail_screen.dart';
import '../screens/home/more/pmam/pmam_manager_plan_detail_screen.dart';
import '../screens/home/more/pmam/pmam_fund_manager_view_screen.dart';
import '../screens/trade_win/trade_win_main_screen.dart';
import '../screens/trade_win/trade_win_product_detail_screen.dart';
import '../screens/trade_win/trade_win_redeem_screen.dart';
import '../screens/trade_win/trade_win_redemption_success_screen.dart';
import '../screens/trade_win/trade_win_past_win_detail_screen.dart';
import '../bindings/auth_binding.dart';
import '../bindings/account_binding.dart';
import '../bindings/trading_binding.dart';
import '../screens/common/webview_screen.dart';
import '../controllers/finance/transaction_history_controller.dart';
import '../screens/home/more/finance/cregis_address_screen.dart';
import '../screens/home/more/finance/cregis_success_screen.dart';
import '../screens/notifications/presentation/pages/notifications_screen.dart';
import '../screens/notifications/bindings/notification_binding.dart';
import '../screens/home/more/trading_central/trading_central_screen.dart';

import 'package:crm_app/services/language_service.dart';
part 'app_routes.dart';

class AppPages {
  AppPages._();

  static const SPLASH = _Paths.SPLASH;
  static const GET_STARTED = _Paths.GET_STARTED;
  static const LOGIN = _Paths.LOGIN;
  static const CREATE_ACCOUNT = _Paths.CREATE_ACCOUNT;
  static const LEGAL_DOCUMENTS = _Paths.LEGAL_DOCUMENTS;
  static const PRIVACY_POLICY = _Paths.PRIVACY_POLICY;
  static const ACCOUNT_CREATED = _Paths.ACCOUNT_CREATED;
  static const FORGOT_PASSWORD = _Paths.FORGOT_PASSWORD;
  static const VERIFY_CODE = _Paths.VERIFY_CODE;
  static const CREATE_NEW_PASSWORD = _Paths.CREATE_NEW_PASSWORD;
  static const TRADING = _Paths.TRADING;
  static const TOAST_DEMO = _Paths.TOAST_DEMO;
  static const LANGUAGE_SELECTOR = _Paths.LANGUAGE_SELECTOR;
  static const ACCOUNT_MANAGEMENT = _Paths.ACCOUNT_MANAGEMENT;
  static const EDIT_PROFILE = _Paths.EDIT_PROFILE;
  static const VIEW_PROFILE = _Paths.VIEW_PROFILE;
  static const WITHDRAWAL = _Paths.WITHDRAWAL;
  static const DEPOSIT = _Paths.DEPOSIT;
  static const WALLET = _Paths.WALLET;
  static const TRANSACTION_HISTORY = _Paths.TRANSACTION_HISTORY;
  static const KYC_VERIFICATION = _Paths.KYC_VERIFICATION;
  static const KYC_INTRO = _Paths.KYC_INTRO;
  static const KYC_DETAILS = _Paths.KYC_DETAILS;
  static const KYC_DOCS = _Paths.KYC_DOCS;
  static const KYC_SUCCESS = _Paths.KYC_SUCCESS;
  static const COMPLIANCE_WIZARD = _Paths.COMPLIANCE_WIZARD;
  static const CHAT_WITH_US = _Paths.CHAT_WITH_US;
  static const CHOOSE_ACCOUNT = _Paths.CHOOSE_ACCOUNT;
  static const CREATE_APP_ACCOUNT = _Paths.CREATE_APP_ACCOUNT;
  static const FINANCE = _Paths.FINANCE;
  static const INTERNAL_TRANSFER = _Paths.INTERNAL_TRANSFER;
  static const INTERNAL_TRANSFER_HISTORY = _Paths.INTERNAL_TRANSFER_HISTORY;
  static const TRADER_TRANSFER = _Paths.TRADER_TRANSFER;
  static const IB_DASHBOARD = _Paths.IB_DASHBOARD;
  static const IB_MAIN = _Paths.IB_MAIN;
  static const COPY_TRADING_MAIN = _Paths.COPY_TRADING_MAIN;
  static const COPY_TRADING_HUB = _Paths.COPY_TRADING_HUB;
  static const TRADER_DETAILS = _Paths.TRADER_DETAILS;
  static const BONUS = _Paths.BONUS;
  static const DEMO_CONTEST = _Paths.DEMO_CONTEST;
  static const DEMO_CONTEST_RULES = _Paths.DEMO_CONTEST_RULES;
  static const DEMO_CONTEST_JOIN = _Paths.DEMO_CONTEST_JOIN;
  static const DEMO_CONTEST_DETAILS = _Paths.DEMO_CONTEST_DETAILS;
  static const DEMO_CONTEST_LEADERBOARD = _Paths.DEMO_CONTEST_LEADERBOARD;
  static const DEMO_CONTEST_HISTORY = _Paths.DEMO_CONTEST_HISTORY;
  static const DEMO_CONTEST_WINNERS = _Paths.DEMO_CONTEST_WINNERS;
  static const DEMO_CONTEST_MY_STATS = _Paths.DEMO_CONTEST_MY_STATS;
  static const SETTING = _Paths.SETTING;
  static const SUPPORT = _Paths.SUPPORT;
  static const TICKET_LIST = _Paths.TICKET_LIST;
  static const TICKET_CREATE = _Paths.TICKET_CREATE;
  static const TICKET_DETAIL = _Paths.TICKET_DETAIL;
  static const TOOLS_EDUCATION = _Paths.TOOLS_EDUCATION;
  static const MORE = _Paths.MORE;
  static const PARTNERSHIP_PROGRAM = _Paths.PARTNERSHIP_PROGRAM;
  static const BRAND_TEST = _Paths.BRAND_TEST;
  static const KYC_BANK = _Paths.KYC_BANK;
  static const PAYMENT_METHOD = _Paths.PAYMENT_METHOD;
  static const DEPOSIT_INSTRUCTION_SCREEN = _Paths.DEPOSIT_INSTRUCTION_SCREEN;
  static const BANK_LIST = _Paths.BANK_LIST;
  static const CHANGE_PASSWORD = _Paths.CHANGE_PASSWORD;
  static const TWO_FACTOR_AUTH = _Paths.TWO_FACTOR_AUTH;
  static const ACTIVE_SESSIONS = _Paths.ACTIVE_SESSIONS;
  static const LOGIN_ACTIVITY = _Paths.LOGIN_ACTIVITY;
  static const GOOGLE_LOGIN_OTP = _Paths.GOOGLE_LOGIN_OTP;
  static const TENAX_BROKER_SELECTION = _Paths.TENAX_BROKER_SELECTION;
  static const TENAX_BROKER_INFO = _Paths.TENAX_BROKER_INFO;
  static const COPY_TRADING_WALLET = _Paths.COPY_TRADING_WALLET;
  static const COPY_TRADING_DEPOSIT = _Paths.COPY_TRADING_DEPOSIT;
  static const COPY_TRADING_PAYMENT_METHODS =
      _Paths.COPY_TRADING_PAYMENT_METHODS;
  static const COPY_TRADING_INVITE_FRIEND = _Paths.COPY_TRADING_INVITE_FRIEND;
  static const COPY_TRADING_INTERNAL_TRANSFER =
      _Paths.COPY_TRADING_INTERNAL_TRANSFER;
  static const NOTIFICATIONS = _Paths.NOTIFICATIONS;

  // ── PMAM ──
  static const PMAM_MAIN = _Paths.PMAM_MAIN;
  static const PMAM_BECOME_MANAGER = _Paths.PMAM_BECOME_MANAGER;
  static const PMAM_MANAGER_DASHBOARD = _Paths.PMAM_MANAGER_DASHBOARD;
  static const PMAM_MANAGER_PORTAL = _Paths.PMAM_MANAGER_PORTAL;
  static const PMAM_CREATE_PLAN = _Paths.PMAM_CREATE_PLAN;
  static const PMAM_INVESTOR_PORTAL = _Paths.PMAM_INVESTOR_PORTAL;
  static const PMAM_MANAGER_DETAIL = _Paths.PMAM_MANAGER_DETAIL;
  static const PMAM_MANAGER_PLAN_DETAIL = _Paths.PMAM_MANAGER_PLAN_DETAIL;
  static const PMAM_FUND_MANAGER_VIEW = _Paths.PMAM_FUND_MANAGER_VIEW;

  // ── Trade & Win ──
  static const TRADE_WIN_MAIN = _Paths.TRADE_WIN_MAIN;
  static const TRADE_WIN_PRODUCT_DETAIL = _Paths.TRADE_WIN_PRODUCT_DETAIL;
  static const TRADE_WIN_REDEEM = _Paths.TRADE_WIN_REDEEM;
  static const TRADE_WIN_REDEMPTION_SUCCESS = _Paths.TRADE_WIN_REDEMPTION_SUCCESS;
  static const TRADE_WIN_PAST_WIN_DETAIL = _Paths.TRADE_WIN_PAST_WIN_DETAIL;
  static const CREGIS_CHECKOUT = _Paths.CREGIS_CHECKOUT;
  static const CREGIS_ADDRESS = _Paths.CREGIS_ADDRESS;
  static const CREGIS_SUCCESS = _Paths.CREGIS_SUCCESS;

  // ── IBM (Manager Portal) ──
  static const IBM_MANAGER_PORTAL = _Paths.IBM_MANAGER_PORTAL;
  static const IBM_APPLICATION = _Paths.IBM_APPLICATION;

  // ── Trading Central ──
  static const TRADING_CENTRAL = _Paths.TRADING_CENTRAL;

  static final routes = [
    GetPage(
      name: _Paths.SPLASH,
      page: () => const SplashScreen(),
      binding: SplashBinding(),
    ),
    GetPage(
      name: _Paths.TENAX_BROKER_SELECTION,
      page: () => const TenaxBrokerSelectionScreen(),
      binding: TenaxBrokerBinding(),
    ),
    GetPage(
      name: _Paths.TENAX_BROKER_INFO,
      page: () => const TenaxBrokerInfoScreen(),
    ),
    GetPage(name: _Paths.GET_STARTED, page: () => GetStartedScreen()),
    // GetPage(
    //   name: _Paths.DEPOSIT_INSTRUCTION_SCREEN,
    //   page: () {
    //     return DepositInstructionScreen(object: object, amountString: amountString);
    //   },
    // ),
    GetPage(name: _Paths.KYC_BANK, page: () => KycBankScreen()),
    GetPage(name: _Paths.CHANGE_PASSWORD, page: () => ChangePasswordScreen()),
    GetPage(name: _Paths.TWO_FACTOR_AUTH, page: () => const TwoFactorAuthScreen()),
    GetPage(
      name: _Paths.ACTIVE_SESSIONS,
      page: () => const ActiveSessionsScreen(),
    ),
    GetPage(
      name: _Paths.LOGIN_ACTIVITY,
      page: () => const LoginActivityScreen(),
    ),
    GetPage(
      name: _Paths.PAYMENT_METHOD,
      page: () => FinanceFlowSwitch.deposit(
        accountNumber: '',
        legacy: () => PaymentMethodsScreen(accountNumber: ''),
      ),
      // The new flow builds its own controllers; the legacy ones would only
      // fire the old deposit calls.
      binding: BindingsBuilder(() {
        if (!FinanceFlowSwitch.useNewFlow) {
          PaymentMethodBinding().dependencies();
        }
      }),
    ),
    GetPage(name: _Paths.BANK_LIST, page: () => BankListScreen()),
    GetPage(
      name: _Paths.LOGIN,
      page: () => const LoginScreen(),
      binding: AuthBinding(),
    ),
    GetPage(
      name: _Paths.GOOGLE_LOGIN_OTP,
      page: () => const GoogleLoginOtpScreen(),
      binding: AuthBinding(),
    ),
    GetPage(
      name: _Paths.CREATE_ACCOUNT,
      page: () => const CreateAccountScreen(),
      binding: AuthBinding(),
    ),
    GetPage(
      name: _Paths.LEGAL_DOCUMENTS,
      page: () => const LegalDocumentsScreen(registrationData: {}),
      binding: AuthBinding(),
    ),
    GetPage(
      name: _Paths.PRIVACY_POLICY,
      page: () => const PrivacyPolicyScreen(),
    ),
    GetPage(name: _Paths.ACCOUNT_CREATED, page: () => AccountCreatedScreen()),
    GetPage(
      name: _Paths.FORGOT_PASSWORD,
      page: () => const ForgotPasswordScreen(),
      binding: AuthBinding(),
    ),
    GetPage(
      name: _Paths.VERIFY_CODE,
      page: () => VerifyCodeScreen(email: Get.arguments ?? ''),
      binding: AuthBinding(),
    ),
    GetPage(
      name: _Paths.CREATE_NEW_PASSWORD,
      page: () => const CreateNewPasswordScreen(),
      binding: AuthBinding(),
    ),
    GetPage(
      name: _Paths.TRADING,
      page: () => const KycLockGate(child: TradingHomeScreen()),
      binding: TradingBinding(),
    ),
    GetPage(
      name: _Paths.LANGUAGE_SELECTOR,
      page: () => const LanguageSelectorScreen(),
    ),
    GetPage(
      name: _Paths.ACCOUNT_MANAGEMENT,
      page: () => const AccountManagementScreen(),
      binding: AccountBinding(),
    ),
    GetPage(name: _Paths.EDIT_PROFILE, page: () => EditProfile()),
    GetPage(name: _Paths.VIEW_PROFILE, page: () => const ViewProfileScreen()),
    GetPage(
      name: _Paths.WITHDRAWAL,
      page: () => FinanceFlowSwitch.withdrawal(
        legacy: () => const WithdrawalScreen(),
      ),
    ),
    GetPage(
      name: _Paths.DEPOSIT,
      page: () => FinanceFlowSwitch.deposit(
        accountNumber: Get.arguments ?? '',
        legacy: () => DepositScreen(accountNumber: Get.arguments ?? ''),
      ),
      binding: BindingsBuilder(() {
        if (!FinanceFlowSwitch.useNewFlow) DepositBinding().dependencies();
      }),
    ),
    GetPage(name: _Paths.WALLET, page: () => WalletScreen()),
    GetPage(
      name: _Paths.TRANSACTION_HISTORY,
      page: () => const TransactionHistoryScreen(),
    ),
    // The old KYC screens are retired: their routes open the unified wizard.
    GetPage(
      name: _Paths.KYC_VERIFICATION,
      page: () => const UnifiedComplianceWizardScreen(),
    ),
    GetPage(
      name: _Paths.KYC_INTRO,
      page: () => const UnifiedComplianceWizardScreen(),
    ),
    GetPage(
      name: _Paths.KYC_DETAILS,
      page: () => const UnifiedComplianceWizardScreen(),
    ),
    GetPage(
      name: _Paths.KYC_DOCS,
      page: () => const UnifiedComplianceWizardScreen(),
    ),
    GetPage(name: _Paths.KYC_SUCCESS, page: () => const KycSuccessScreen()),
    GetPage(
      name: _Paths.COMPLIANCE_WIZARD,
      page: () => const UnifiedComplianceWizardScreen(),
    ),
    GetPage(name: _Paths.CHAT_WITH_US, page: () => ChatWithUsScreen()),
    GetPage(name: _Paths.OPEN_ACCOUNT, page: () => const OpenAccountScreen()),

    GetPage(
      name: _Paths.CHOOSE_ACCOUNT,
      page: () {
        final arguments = Get.arguments as Map<String, dynamic>?;
        final isDemo = arguments?['isDemo'] as bool?;
        return ChooseAccountScreen(isDemo: isDemo);
      },
    ),
    GetPage(
      name: _Paths.CREATE_APP_ACCOUNT,
      page:
          () => CreateCrmAppAccountScreen(
            accountType: Get.arguments ?? 'demo',
            isDemo: false,
          ),
    ),
    GetPage(
      name: _Paths.INTERNAL_TRANSFER,
      page: () => const InternalTransferScreen(),
    ),
    GetPage(
      name: _Paths.INTERNAL_TRANSFER_HISTORY,
      page: () => const InternalTransferHistoryScreen(),
    ),
    GetPage(
      name: _Paths.TRADER_TRANSFER,
      page: () => const TraderTransferScreen(),
      binding: BindingsBuilder(() {
        Get.lazyPut<TraderTransferController>(() => TraderTransferController());
      }),
    ),
    GetPage(name: _Paths.CHART, page: () => const ChartScreen()),
    GetPage(name: _Paths.FINANCE, page: () => const FinanceScreen()),
    GetPage(name: _Paths.IB_DASHBOARD, page: () => const IbDashboardScreen()),
    GetPage(name: _Paths.IB_MAIN, page: () => const IbMainScreen()),
    GetPage(
      name: _Paths.COPY_TRADING_MAIN,
      page: () => const CopyTradingMainScreen(),
    ),
    GetPage(
      name: _Paths.COPY_TRADING_HUB,
      page: () => const CopyTradingHubScreen(),
    ),
    GetPage(
      name: _Paths.TRADER_DETAILS,
      page: () => const TraderDetailsScreen(),
    ),
    GetPage(name: _Paths.BONUS, page: () => const BonusScreen()),
    GetPage(name: _Paths.DEMO_CONTEST, page: () => const DemoContestScreen()),
    GetPage(
      name: _Paths.DEMO_CONTEST_RULES,
      page: () => const ContestRulesScreen(),
      binding: DemoContestBinding(),
    ),
    GetPage(
      name: _Paths.DEMO_CONTEST_JOIN,
      page: () => const JoinContestScreen(),
      binding: DemoContestBinding(),
    ),
    GetPage(
      name: _Paths.DEMO_CONTEST_DETAILS,
      page: () {
        final id = (Get.arguments as String?) ?? '';
        return ContestDetailsScreen(contestId: id);
      },
      binding: DemoContestBinding(),
    ),
    GetPage(
      name: _Paths.DEMO_CONTEST_LEADERBOARD,
      page: () {
        final id = Get.arguments as String?;
        return LeaderboardScreen(contestIdArg: id);
      },
      binding: DemoContestBinding(),
    ),
    GetPage(
      name: _Paths.DEMO_CONTEST_HISTORY,
      page: () => const MyContestHistoryScreen(),
      binding: DemoContestBinding(),
    ),
    GetPage(
      name: _Paths.DEMO_CONTEST_WINNERS,
      page: () {
        final id = Get.arguments as String?;
        return WinnersScreen(contestIdArg: id);
      },
      binding: DemoContestBinding(),
    ),
    GetPage(
      name: _Paths.DEMO_CONTEST_MY_STATS,
      page: () {
        final id = (Get.arguments as String?) ?? '';
        return DemoContestMyStatsScreen(contestId: id);
      },
      binding: DemoContestBinding(),
    ),
    GetPage(name: _Paths.SETTING, page: () => const SettingScreen()),
    GetPage(name: _Paths.SUPPORT, page: () => const SupportScreen()),
    GetPage(
      name: _Paths.TICKET_LIST,
      page: () => const TicketListScreen(),
      binding: TicketBinding(),
    ),
    GetPage(
      name: _Paths.TICKET_CREATE,
      page: () => const CreateTicketScreen(),
      binding: TicketBinding(),
    ),
    GetPage(
      name: _Paths.TICKET_DETAIL,
      page: () => const TicketDetailScreen(),
      binding: TicketBinding(),
    ),
    GetPage(
      name: _Paths.TOOLS_EDUCATION,
      page: () => const ToolsEducationScreen(),
    ),
    GetPage(
      name: _Paths.MORE,
      page: () => const MoreScreen(),
      binding: MoreBinding(),
    ),
    GetPage(
      name: _Paths.PARTNERSHIP_PROGRAM,
      page: () => const PartnershipProgramScreen(),
    ),
    GetPage(name: _Paths.BRAND_TEST, page: () => const BrandTestScreen()),
    GetPage(
      name: _Paths.ORDER_CONFIRMATION,
      page: () {
        final args = Get.arguments as Map<String, dynamic>? ?? {};
        return OrderConfirmationScreen(
          orderData: args['orderData'] ?? {},
          symbol: args['symbol'] ?? '',
          orderType: args['orderType'] ?? '',
          volume: args['volume'] ?? 0.0,
          price: args['price'],
          executionPrice: args['executionPrice'],
          isPlacing: args['isPlacing'] ?? false,
          positionId: args['positionId'],
          orderId: args['orderId'],
          tabIndex: args['tabIndex'] ?? 0, // Default to Market tab (0)
          onNavigateToTrade: args['onNavigateToTrade'],
        );
      },
    ),
    GetPage(
      name: _Paths.COPY_TRADING_WALLET,
      page: () => const CopyTradingWalletScreen(),
    ),
    GetPage(
      name: _Paths.COPY_TRADING_DEPOSIT,
      page: () => const CopyTradingDepositScreen(),
    ),
    GetPage(
      name: _Paths.COPY_TRADING_PAYMENT_METHODS,
      page: () => const CopyTradingPaymentMethodsScreen(),
    ),
    GetPage(
      name: _Paths.COPY_TRADING_INVITE_FRIEND,
      page: () => const CopyTradingInviteFriendScreen(),
    ),
    GetPage(
      name: _Paths.COPY_TRADING_INTERNAL_TRANSFER,
      page: () => const CopyTradingInternalTransferScreen(),
    ),
    GetPage(
      name: _Paths.NOTIFICATIONS,
      page: () => const NotificationsScreen(),
      binding: NotificationBinding(),
    ),
    // ── PMAM ──
    GetPage(name: _Paths.PMAM_MAIN, page: () => const PmamMainScreen()),
    GetPage(name: _Paths.PMAM_BECOME_MANAGER, page: () => const PmamBecomeManagerScreen()),
    GetPage(name: _Paths.PMAM_MANAGER_DASHBOARD, page: () => const PmamManagerDashboardScreen()),
    GetPage(name: _Paths.PMAM_MANAGER_PORTAL, page: () => const PmamManagerPortalScreen()),
    GetPage(name: _Paths.PMAM_CREATE_PLAN, page: () => const PmamCreatePlanScreen()),
    GetPage(name: _Paths.PMAM_INVESTOR_PORTAL, page: () => const PmamInvestorPortalScreen()),
    GetPage(name: _Paths.PMAM_MY_INVESTMENT, page: () => const PmamMyInvestmentScreen()),
    GetPage(name: _Paths.PMAM_MANAGER_DETAIL, page: () => const PmamManagerDetailScreen()),
    GetPage(name: _Paths.PMAM_MANAGER_PLAN_DETAIL, page: () => const PmamManagerPlanDetailScreen()),
    GetPage(name: _Paths.PMAM_FUND_MANAGER_VIEW, page: () => const PmamFundManagerViewScreen()),
    // ── Trade & Win ──
    GetPage(name: _Paths.TRADE_WIN_MAIN, page: () => const TradeWinMainScreen()),
    GetPage(
      name: _Paths.TRADE_WIN_PRODUCT_DETAIL,
      page: () => const TradeWinProductDetailScreen(),
    ),
    GetPage(name: _Paths.TRADE_WIN_REDEEM, page: () => const TradeWinRedeemScreen()),
    GetPage(
      name: _Paths.TRADE_WIN_REDEMPTION_SUCCESS,
      page: () => const TradeWinRedemptionSuccessScreen(),
    ),
    GetPage(
      name: _Paths.TRADE_WIN_PAST_WIN_DETAIL,
      page: () => const TradeWinPastWinDetailScreen(),
    ),
    GetPage(
      name: _Paths.CREGIS_CHECKOUT,
      page: () {
        final args = Get.arguments as Map<String, dynamic>?;
        return WebViewScreen(
          url: args?['checkoutUrl'] ?? '',
          title: args?['title'] ?? TranslationUtils.tr('app_pages_cregis_payment'),
        );
      },
    ),
    GetPage(
      name: _Paths.CREGIS_ADDRESS,
      binding: BindingsBuilder(() {
        if (!Get.isRegistered<TransactionHistoryController>()) {
          Get.put(TransactionHistoryController());
        }
      }),
      page: () {
        final args = Get.arguments as Map<String, dynamic>?;
        return CregisAddressScreen(
          cregisAddress: args?['cregisAddress'] ?? '',
          referenceNumber: args?['referenceNumber'] ?? '',
          amount: args?['amount'] ?? '',
          networkKey: args?['networkKey'] ?? 'trc20',
          tapTimeIso: args?['tapTimeIso'] ?? '',
        );
      },
    ),
    GetPage(
      name: _Paths.CREGIS_SUCCESS,
      binding: BindingsBuilder(() {
        if (!Get.isRegistered<TransactionHistoryController>()) {
          Get.put(TransactionHistoryController());
        }
      }),
      page: () {
        final args = Get.arguments as Map<String, dynamic>?;
        return CregisSuccessScreen(
          referenceNumber: args?['referenceNumber'] ?? '',
          amount: args?['amount'] ?? '',
          checkoutUrl: args?['checkoutUrl'] ?? '',
          tapTimeIso: args?['tapTimeIso'] ?? '',
          gatewayName: args?['gatewayName'] ?? '',
        );
      },
    ),
    GetPage(
      name: _Paths.IBM_MANAGER_PORTAL,
      page: () => const IbmMainShell(),
    ),
    GetPage(
      name: _Paths.IBM_APPLICATION,
      page: () => const IbmApplicationScreen(),
    ),
    GetPage(
      name: _Paths.TRADING_CENTRAL,
      page: () => const TradingCentralScreen(),
    ),
  ];
}
