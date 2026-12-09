import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'dart:ui';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:get/get.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:crm_app/controllers/chart_socket_controller.dart';
import 'package:crm_app/services/price_alert_service.dart';
import 'package:crm_app/services/loading_service.dart';
import 'package:crm_app/services/notification_service.dart';
import 'package:crm_app/services/secure_storage_service.dart';
import 'package:crm_app/services/stream_websocket_service.dart';
import 'constants/color.dart';

import 'flavor_config.dart';
import 'services/language_service.dart';
import 'services/theme_service.dart';
import 'controllers/auth_controller.dart';
import 'controllers/account_controller.dart';
import 'controllers/dashboard_controller.dart';
import 'controllers/instruments_controller.dart';
import 'controllers/trading_controller.dart';
import 'services/auth_service.dart';
import 'services/google_otp_service.dart';
import 'services/session_check_service.dart';
import 'services/app_settings_service.dart';
import 'services/account_service.dart';
import 'services/api_service.dart';
import 'services/websocket_endpoint_helper.dart';
import 'services/market_watch_v2_service.dart';
import 'services/symbol_selection_service.dart';
import 'services/symbol_details_cache_service.dart';
import 'routes/app_pages.dart';
import 'widgets/exit_confirmation_wrapper.dart';
import 'widgets/keyboard_dismiss_wrapper.dart';
import 'utils/keyboard_unfocus_navigator_observer.dart';
import 'widgets/app_notification_stack.dart';
import 'controllers/app_notification_controller.dart';
import 'utils/app_logger.dart';
// App status check imports are enabled
import 'services/app_status/app_status_service.dart';
import 'services/app_status/app_status_controller.dart';
import 'services/app_status/app_status_overlay.dart';
import 'services/crm_settings_service.dart';
import 'services/deep_link_service.dart';
import 'services/enabled_modules_service.dart';

// Connectivity overlay imports
import 'services/connectivity/connectivity_service.dart';
import 'services/connectivity/connectivity_controller.dart';
import 'services/connectivity/connectivity_overlay.dart';
import 'services/app_lock_service.dart';
import 'screens/finance_v2/data/finance_v2_repository.dart';
import 'services/app_lock/app_lock_overlay.dart';
import 'services/app_lock/app_lock_lifecycle.dart';

// Firebase Background Message Handler
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // If you're going to use other Firebase services in the background, such as Firestore,
  // make sure you call `initializeApp` before using other Firebase services.
  await Firebase.initializeApp();
  print("Handling a background message: ${message.messageId}");
}

void main() async {
  // 🎨 AUTO-DETECT FLAVOR FROM BUILD CONFIGURATION
  // The flavor is automatically detected from the build command
  // Example: flutter build apk --flavor afx -t lib/main.dart

  // Reset any previous flavor configuration
  FlavorConfig.reset();

  WidgetsFlutterBinding.ensureInitialized();

  // Configure audio players to respect system silent/mute settings
  try {
    await AudioPlayer.global.setAudioContext(
      AudioContextConfig(respectSilence: true).build(),
    );
    print(
      '=== AUDIO SERVICE: Global audio context initialized (respectSilence: true) ===',
    );
  } catch (e) {
    print('=== AUDIO SERVICE: Error setting global audio context: $e ===');
  }

  // Auto-detect and initialize the correct flavor
  await _initializeFlavor();

  // Initialize Firebase and get FCM Token
  try {
    await Firebase.initializeApp();

    // Set the background messaging handler early on, as a native callback
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // IMPORTANT: Do not block app startup on token fetching.
    // Native splash will stay visible until the first Flutter frame renders.
    // Token retrieval can be slow/flaky, so we fetch it in the background.
    FirebaseMessaging.instance
        .getToken()
        .then((token) async {
          try {
            print("====================================");
            print("FCM TOKEN: $token");
            print("====================================");

            if (token != null) {
              await SecureStorageService.saveFcmToken(token);
            }
          } catch (e) {
            print("FCM token handling error: $e");
          }
        })
        .catchError((e) {
          print("FCM token fetch error: $e");
        });
  } catch (e) {
    print("Firebase initialization error: $e");
  }

  // Initialize logging system
  _initializeLogging();

  // Add global error handling for debugging crashes
  FlutterError.onError = (FlutterErrorDetails details) {
    AppLogger.error(
      'Flutter Error: ${details.exception}',
      error: details.exception,
      stackTrace: details.stack,
    );
  };

  // Add global error handling for async errors
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogger.error('Platform Error: $error', error: error, stackTrace: stack);
    return true;
  };

  // Lock orientation to portrait only
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Initialize GetX services
  await initServices();

  runApp(const MyGetXApp());
}

Future<void> initServices() async {
  // Clear stale iOS Keychain session after fresh install/reinstall only.
  // Keeps sessions across normal restarts and TestFlight updates.
  await SecureStorageService.clearStaleSessionOnFreshInstall();

  // Register services
  final languageService = Get.put<LanguageService>(
    LanguageService(),
    permanent: true,
  );
  await languageService.ensureInitialized();

  // Register ThemeService
  final themeService = Get.put<ThemeService>(ThemeService(), permanent: true);
  await themeService.ensureInitialized();

  Get.put<AuthService>(AuthServiceImpl(), permanent: true);
  Get.put<GoogleOtpService>(GoogleOtpService(), permanent: true);
  Get.put<SessionCheckService>(SessionCheckService(), permanent: true);
  Get.put<AccountService>(AccountServiceImpl(), permanent: true);
  Get.put<LoadingService>(LoadingService(), permanent: true);
  Get.put<AppLockService>(AppLockService(), permanent: true);
  // The new deposit / withdrawal screens look the repository up with Get.find.
  Get.put<FinanceV2Repository>(FinanceV2Repository(), permanent: true);

  // Initialize notification service
  final notificationService = NotificationService();
  await notificationService.initialize();
  Get.put<NotificationService>(notificationService, permanent: true);

  // Register controllers in proper order
  Get.put<AuthController>(AuthController(), permanent: true);

  // Initialize DashboardController first as AccountController depends on it
  Get.put<DashboardController>(DashboardController(), permanent: true);
  Get.put<AccountController>(AccountController(), permanent: true);
  Get.put<MarketWatchV2Service>(MarketWatchV2Service(), permanent: true);
  Get.put<SymbolSelectionService>(SymbolSelectionService(), permanent: true);
  Get.put<InstrumentsController>(InstrumentsController(), permanent: true);
  Get.put<ChartSocketController>(ChartSocketController(), permanent: true);
  Get.put<TradingController>(TradingController(), permanent: true);
  // Pippro / pipze: single multiplexed `/ws/stream` socket. The service
  // self-binds to the active MT5 account and (re)connects on account switch.
  // All other flavors still rely on the legacy per-channel sockets.
  if (FlavorConfig.usesSingleStreamSocket) {
    Get.put<StreamWebSocketService>(
      StreamWebSocketService(),
      permanent: true,
    );
  }
  await PriceAlertService().initialize();
  await SymbolDetailsCacheService.initFromStorage();

  // Initialize app notification controller for global notifications
  Get.put<AppNotificationController>(
    AppNotificationController(),
    permanent: true,
  );

  // Initialize app status service and controller for version check and maintenance mode
  // REQUIRED: Version check and maintenance check are enabled for testing
  Get.put<AppStatusService>(AppStatusService(), permanent: true);
  // Public settings (portal/feature maintenance) load before login; must be
  // registered before AppStatusController, which listens to it in onInit.
  Get.put<AppSettingsService>(AppSettingsService(), permanent: true);
  Get.put<AppStatusController>(AppStatusController(), permanent: true);
  Get.put<CrmSettingsService>(CrmSettingsService(), permanent: true);
  Get.put<EnabledModulesService>(EnabledModulesService(), permanent: true);

  // Start periodic app status checking
  // REQUIRED: Starting periodic check for testing
  final appStatusService = Get.find<AppStatusService>();
  appStatusService.startPeriodicCheck();

  // Initialize connectivity service and controller for no-internet overlay
  await Get.putAsync<ConnectivityService>(
    () async => await ConnectivityService().init(),
    permanent: true,
  );
  Get.put<ConnectivityController>(ConnectivityController(), permanent: true);
}

/// Build light theme
ThemeData _buildLightTheme() {
  return ThemeData(
    primaryColor: FlavorConfig.instance.primaryColor,
    colorScheme: ColorScheme.light(
      primary: FlavorConfig.instance.primaryColor,
      secondary: FlavorConfig.instance.secondaryColor,
      surface: AppColors.whiteColor,
      onPrimary: AppColors.whiteColor,
      // Light [ThemeData] — use light palette tokens (not [AppColors.textPrimary] getter).
      onSecondary: AppColors.textPrimaryLight,
      onSurface: AppColors.textPrimaryLight,
    ),
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.whiteColor,
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.borderLight),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.borderLight),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: FlavorConfig.instance.primaryColor,
          width: 2,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.error),
      ),
      contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      alignLabelWithHint: true,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: FlavorConfig.instance.primaryColor,
        foregroundColor: AppColors.whiteColor,
        minimumSize: Size(double.infinity, 40.h),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 0,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: EdgeInsets.symmetric(vertical: 8.h),
      color: AppColors.whiteColor,
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 16.w),
      minLeadingWidth: 0,
      leadingAndTrailingTextStyle: TextStyle(
        fontSize: 14.sp,
        color: AppColors.textGreyLightTheme,
      ),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: AppColors.whiteColor,
      elevation: 16,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topRight: Radius.circular(20.r),
          bottomRight: Radius.circular(20.r),
        ),
      ),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: AppColors.whiteColor,
      selectedItemColor: FlavorConfig.instance.primaryColor,
      unselectedItemColor: AppColors.textGreyLightTheme,
      type: BottomNavigationBarType.fixed,
      elevation: 8,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.whiteColor,
      foregroundColor: AppColors.textPrimaryLight,
      elevation: 0,
    ),
    iconTheme: IconThemeData(color: AppColors.textPrimaryLight),
    textTheme: TextTheme(
      bodyLarge: TextStyle(color: AppColors.textPrimaryLight),
    ),
  );
}

/// Build dark theme
ThemeData _buildDarkTheme() {
  final darkPrimary = AppColors.darkThemePrimary;
  final darkOnPrimary = AppColors.darkThemeOnPrimary;

  return ThemeData(
    primaryColor: darkPrimary,
    colorScheme: ColorScheme.dark(
      primary: darkPrimary,
      secondary: FlavorConfig.instance.secondaryColor,
      surface: AppColors.surfaceDarkTheme,
      onPrimary: darkOnPrimary,
      onSecondary: AppColors.textPrimaryDark,
      onSurface: AppColors.textPrimaryDark,
    ),
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.backgroundDarkTheme,
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.borderDark),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.borderDark),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: darkPrimary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.error),
      ),
      contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      alignLabelWithHint: true,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: darkPrimary,
        foregroundColor: darkOnPrimary,
        minimumSize: Size(double.infinity, 40.h),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 0,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: EdgeInsets.symmetric(vertical: 8.h),
      color: AppColors.cardDarkTheme,
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 16.w),
      minLeadingWidth: 0,
      leadingAndTrailingTextStyle: TextStyle(
        fontSize: 14.sp,
        color: AppColors.textGreyDark,
      ),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: AppColors.surfaceDarkTheme,
      elevation: 16,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topRight: Radius.circular(20.r),
          bottomRight: Radius.circular(20.r),
        ),
      ),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: AppColors.surfaceDarkTheme,
      selectedItemColor: darkPrimary,
      unselectedItemColor: AppColors.textGreyDark,
      type: BottomNavigationBarType.fixed,
      elevation: 8,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.surfaceDarkTheme,
      foregroundColor: AppColors.textPrimaryDark,
      elevation: 0,
    ),
    iconTheme: IconThemeData(color: AppColors.textPrimaryDark),
    textTheme: TextTheme(
      bodyLarge: TextStyle(color: AppColors.textPrimaryDark),
    ),
  );
}

class MyGetXApp extends StatelessWidget {
  const MyGetXApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(375, 812),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (context, child) {
        return Obx(() {
          final languageService = Get.find<LanguageService>();
          final themeService = Get.find<ThemeService>();
          final _ = themeService.currentMode.value;
          final isRTL = languageService.isRTL();
          // Access brandingUpdateIndex to trigger reactive rebuild when broker/branding changes
          // Strictly gated: only listen if multi-broker is enabled for Tenax flavor
          if (FlavorConfig.isMultiBrokerEnabled) {
            final _ = languageService.brandingUpdateIndex.value;
          }

          return Directionality(
            textDirection: isRTL ? TextDirection.rtl : TextDirection.ltr,
            child: AppLockLifecycle(
              child: ExitConfirmationWrapper(
                forceExitDialog: true, // Always show exit dialog on back button
                child: GetMaterialApp(
                  builder: (context, child) {
                    final mediaQuery = MediaQuery.of(context);
                    return Stack(
                      children: [
                        MediaQuery(
                          data: mediaQuery.copyWith(
                            textScaleFactor: 1.0,
                            boldText: false,
                          ),
                          child: KeyboardDismissWrapper(child: child!),
                        ),
                        // Global notification overlay
                        const AppNotificationStack(),
                        // Global app status overlay (maintenance screen & force update)
                        const AppStatusOverlay(),
                        // Global connectivity overlay (no internet screen)
                        const ConnectivityOverlay(),
                        // Global app lock overlay (biometric / device credential)
                        const AppLockOverlay(),
                      ],
                    );
                  },
                  title: FlavorConfig.instance.appTitle,
                  debugShowCheckedModeBanner: false,
                  // showPerformanceOverlay: true, // Removed in favor of custom overlay
                  locale: languageService.getCurrentLocale(),
                  themeMode: themeService.themeMode,
                  theme: _buildLightTheme(),
                  darkTheme: _buildDarkTheme(),
                  // initialRoute: AppPages.GET_STARTED,
                  getPages: AppPages.routes,
                  navigatorObservers: [KeyboardUnfocusNavigatorObserver()],
                  home: const AuthCheckScreen(),
                ),
              ),
            ),
          );
        });
      },
    );
  }
}

/// Screen that checks authentication and navigates to the appropriate screen
class AuthCheckScreen extends StatefulWidget {
  const AuthCheckScreen({super.key});

  @override
  State<AuthCheckScreen> createState() => _AuthCheckScreenState();
}

class _AuthCheckScreenState extends State<AuthCheckScreen> {
  @override
  void initState() {
    super.initState();
    _checkAuthAndNavigate();
    // testDecryption();
  }

  // void testDecryption() {
  //   try {
  //     final result = EncryptionHelper.decryptPayload(
  //       'LmpLtM1LChdA2Y/rI/nsk6dzGcO9IivZg5Au9d5n9cyNPdMrQIshEKVaBhk4lSs/uNSYVqr8lkACIwIOGAEUMNvYYFoiEPvHoFZxHsKnNhg6+N9LIVhAUOOPRmWLWeMm9eQhmbXBvEIgLk3/t+V420eUevC3A7JGkuEjvTFjv4Mcp3f8BKAJVvguFpwaGDvRV++Pxys8bn5QUWtJd5e+V3Cj2aT1P8nPb3o4GuzrD6KvzYaGia2mr170GCAbFPceMgUQ1Y3k7NNjuWWx+UjgsvaGVUlnOJK+cQAmwyAUOfFcRCCwAdOb+IW64OWnVrfFCzjTSd5gxNY6qjbVokjIlLeUc1qH4ym1yCI5Qs0/rOq9L9Ypmyb17pkmgIFnl0R7dJSwPZCmUzixSOCguQHLhltaJd2gNCTWMo8n1Y9vpuj7fZ11SJz2k/S9ztvP2b5vi6Q3jCPieC7A3sdmAAnLMV5upcy4fHpTt7uaGdNgtwBugf7cq9rI0JUvae+ctv2m', // payload
  //       'vYXxNGG/cNbEh7zBCUPhTg==', // iv
  //     );
  //     print('✅ DECRYPTED: $result');
  //   } catch (e) {
  //     print('❌ FAILED: $e');
  //   }
  // }

  Future<void> _checkAuthAndNavigate() async {
    try {
      if (!FlavorConfig.isMultiBrokerEnabled) {
        unawaited(Get.find<AppStatusService>().checkAppStatus());
      }

      final isLoggedIn = await SecureStorageService.isUserLoggedIn();
      await _applySavedTenaxBrokerSelection();
      final inviteIntent = await DeepLinkService.instance.resolveStartupIntent(
        isLoggedIn: isLoggedIn,
      );
      DeepLinkService.instance.listenForLiveLinks();
      // Runs before broker selection so an invite skips the broker picker.
      if (!isLoggedIn && await _openInviteBroker(inviteIntent)) return;
      if (await _shouldOpenTenaxBrokerSelection(isLoggedIn: isLoggedIn)) {
        ApiService.endStartupPhase();
        Get.offAllNamed(
          AppPages.TENAX_BROKER_SELECTION,
          arguments: {'allowBack': false, 'nextRoute': AppPages.LOGIN},
        );
        return;
      }

      print('AuthCheckScreen: User login status: $isLoggedIn');

      if (isLoggedIn) {
        // User is logged in, validate token before navigating
        print('AuthCheckScreen: Validating authentication token...');
        final authController = Get.find<AuthController>();
        await authController.checkAuthStatus();

        // Only navigate to trading if token is valid
        if (authController.isAuthenticated) {
          // AppLock: if enabled, AppLockOverlay will block UI + auto-prompt.
          // Avoid triggering device auth here to prevent double-prompts/loops.
          await Get.find<AppLockService>().lockIfNeeded(
            reason: 'Authenticate to continue.',
          );
          print(
            'AuthCheckScreen: User is authenticated, fetching accounts before navigation...',
          );

          // ✅ PRE-FETCH: Fetch primary account and store in helper before navigating
          try {
            final primaryAccount =
                await WebSocketEndpointHelper.fetchPrimaryAccount();
            if (primaryAccount != null) {
              WebSocketEndpointHelper.setPrimaryAccount(primaryAccount);
              print(
                'AuthCheckScreen: Primary account loaded: ${primaryAccount.metaAccountNumber}',
              );
            }
          } catch (e) {
            print('AuthCheckScreen: Error fetching accounts: $e');
          }

          // ✅ FIX: FIRST API call after login = getMT5Account.
          // We AWAIT this (do not fire-and-forget) so that:
          //   1. The Trading screen is only shown after MT5 account data is available
          //   2. AccountHeaderWidget and Dashboard show real data immediately
          //   3. An activity indicator is shown via isLoadingMT5Accounts while loading
          print(
            'AuthCheckScreen: First API call -> getMT5Accounts (awaiting response)...',
          );
          try {
            final dc = Get.find<DashboardController>();
            // Mark loading=true synchronously so any Obx listening to
            // isLoadingMT5Accounts (Dashboard overlay, AccountHeaderWidget) immediately
            // renders its loading indicator.
            dc.isLoadingMT5Accounts.value = true;
            await dc.forceCheckMT5Accounts();
            print(
              'AuthCheckScreen: getMT5Accounts response received (${dc.mt5Accounts.length} accounts). Navigating to Trading.',
            );
          } catch (e) {
            print('AuthCheckScreen: Error fetching MT5 accounts: $e');
            // Continue to Trading screen even on error so the user is not
            // stuck on splash; the dashboard's empty-state will guide them.
          }

          // 🚀 CHART PRELOAD: Background me chart WebSocket pre-connect karo
          // Taaki user jab chart tab pe jaye, data already ready ho (loading time = 0)
          unawaited(
            Future.microtask(() async {
              try {
                await ChartSocketController.preloadForDefaultSymbol();
                print('AuthCheckScreen: Chart WebSocket preload initiated in background');
              } catch (e) {
                print('AuthCheckScreen: Chart preload error (non-critical): $e');
              }
            }),
          );

          if (Get.isRegistered<EnabledModulesService>()) {
            unawaited(
              Get.find<EnabledModulesService>().fetchEnabledModules(
                force: true,
              ),
            );
          }

          print('AuthCheckScreen: Navigating to Trading screen (Home)');
          // End startup phase so normal 401 handling (session expired) resumes
          ApiService.endStartupPhase();
          Get.offAllNamed(AppPages.TRADING);
          if (inviteIntent != null) {
            // Asks for confirmation before leaving the active session.
            unawaited(
              DeepLinkService.instance.openBrokerFromInvite(
                inviteIntent,
                isLoggedIn: true,
              ),
            );
          }
        } else {
          // Token validation failed, navigate to get started
          // (no session-expired toast — user was not actively using the app)
          print(
            'AuthCheckScreen: Token validation failed, navigating to Get Started',
          );
          // Clear any stale auth data
          await SecureStorageService.clearAuthData();
          if (await _openInviteBroker(inviteIntent)) return;
          // End startup phase before navigating
          ApiService.endStartupPhase();
          if (await _shouldSkipWelcomeForTenax()) {
            Get.offAllNamed(AppPages.LOGIN);
          } else {
            Get.offAllNamed(AppPages.GET_STARTED);
          }
        }
      } else {
        // User is not logged in, navigate to get started screen
        print(
          'AuthCheckScreen: User is not logged in, navigating to Get Started',
        );
        ApiService.endStartupPhase();
        if (await _shouldSkipWelcomeForTenax()) {
          Get.offAllNamed(AppPages.LOGIN);
        } else {
          Get.offAllNamed(AppPages.GET_STARTED);
        }
        if (DeepLinkService.instance.takeStartupSignUp()) {
          unawaited(Get.toNamed(AppPages.CREATE_ACCOUNT));
        }
      }
    } catch (e) {
      print('AuthCheckScreen: Error checking auth status: $e');
      // On error, navigate to get started screen
      try {
        await SecureStorageService.clearAuthData();
      } catch (clearError) {
        print('AuthCheckScreen: Error clearing storage: $clearError');
      }
      ApiService.endStartupPhase();
      Get.offAllNamed(AppPages.GET_STARTED);
    }
  }

  /// Opens the invite's broker for a logged-out user. Returns true when it
  /// navigated, in which case the normal startup routing must stop.
  Future<bool> _openInviteBroker(DeepLinkIntent? intent) async {
    if (intent == null) return false;
    final opened = await DeepLinkService.instance.openBrokerFromInvite(
      intent,
      isLoggedIn: false,
    );
    if (opened) ApiService.endStartupPhase();
    return opened;
  }

  Future<void> _applySavedTenaxBrokerSelection() async {
    if (!FlavorConfig.isMultiBrokerEnabled) {
      return;
    }

    final selectedBroker = await SecureStorageService.getTenaxBrokerSelection();
    if (selectedBroker == null) {
      return;
    }

    final selectedName =
        (selectedBroker['selected_name'] ??
                selectedBroker['name'] ??
                selectedBroker['brandName'] ??
                '')
            .toString();
    final selectedLogo =
        (selectedBroker['selected_logo_local_path'] ??
                selectedBroker['selected_logo_url'] ??
                selectedBroker['logo_url'] ??
                '')
            .toString();
    final runtimeConfig =
        selectedBroker['broker_runtime_config'] is Map<String, dynamic>
            ? selectedBroker['broker_runtime_config'] as Map<String, dynamic>
            : selectedBroker;

    FlavorConfig.applyTenaxBrokerRuntimeConfig(
      config: runtimeConfig,
      brokerName: selectedName.isNotEmpty ? selectedName : null,
      brokerLogoUrl: selectedLogo.isNotEmpty ? selectedLogo : null,
      brokerData: selectedBroker,
    );
  }

  Future<bool> _shouldOpenTenaxBrokerSelection({
    required bool isLoggedIn,
  }) async {
    if (!FlavorConfig.isMultiBrokerEnabled) return false;
    final isEnabled = await SecureStorageService.getTenaxBrokerSelectionFlag();
    if (!isEnabled) return false;

    // ✅ FIX: If the user is already logged in, NEVER redirect to broker
    // selection – even if the flag is set. This prevents the broker selection
    // screen from appearing after an app update where the SharedPreferences
    // install-marker may have been reset while the Keychain session (token)
    // was preserved.
    if (isLoggedIn) return false;

    // For non-logged-in users in demo mode, skip broker selection when a
    // previous broker selection is already saved.
    if (FlavorConfig.isTenaxBrokerDemoEnabled &&
        await SecureStorageService.hasTenaxBrokerSelection()) {
      return false;
    }

    return true; // Not logged in → show broker selection
  }

  Future<bool> _shouldSkipWelcomeForTenax() async {
    if (!FlavorConfig.isMultiBrokerEnabled) return false;
    final isEnabled = await SecureStorageService.getTenaxBrokerSelectionFlag();
    if (!isEnabled) return false;
    if (FlavorConfig.isTenaxBrokerDemoEnabled) {
      return await SecureStorageService.hasTenaxBrokerSelection();
    }
    return SecureStorageService.hasTenaxBrokerSelection();
  }

  @override
  Widget build(BuildContext context) {
    // Show neutral loading UI while async auth check runs.
    // Prevents SR flavor's red background "flash" before GetStarted.
    // The auth flow awaits getMT5Account before navigating to Trading, so this
    // activity indicator stays visible until the first MT5 accounts response
    // arrives — the user never sees a blank/empty account header.
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // SvgPicture.asset(FlavorConfig.instance.splashLogoPath),
            const SizedBox(height: 24),
            LoadingAnimationWidget.fourRotatingDots(
              color: FlavorConfig.instance.primaryColor,
              size: 48,
            ),
          ],
        ),
      ),
    );
  }
}

/// Initialize logging system based on environment
void _initializeLogging() {
  // Check if running in debug mode
  bool isDebugMode = false;
  assert(isDebugMode = true);

  if (isDebugMode) {
    // Development mode - enable all logs
    AppLogger.enableAllLogs();
    AppLogger.debug('App started in DEBUG mode - All logs enabled');
  } else {
    // Production mode - only errors and warnings
    AppLogger.enableProductionLogging();
    AppLogger.error('App started in PRODUCTION mode - Error logs only');
  }

  // Disable InAppWebView debug logging
  try {
    PlatformInAppWebViewController.debugLoggingSettings.enabled = false;
    AppLogger.debug('InAppWebView debug logging disabled');
  } catch (e) {
    AppLogger.error('Failed to disable InAppWebView debug logging: $e');
  }

  // Log app initialization
  AppLogger.chart('Chart system ready');
  AppLogger.websocket('WebSocket system ready');
}

/// Auto-detect and initialize the correct flavor based on build configuration
Future<void> _initializeFlavor() async {
  // Try to detect flavor from build configuration
  // The flavor is passed via --dart-define=FLAVOR=afx or through build.gradle
  const flavorFromDefine = String.fromEnvironment('FLAVOR', defaultValue: '');
  const flavorFromFlutterBuild = String.fromEnvironment(
    'FLUTTER_APP_FLAVOR',
    defaultValue: '',
  );

  if (flavorFromDefine.isNotEmpty) {
    // Flavor specified via --dart-define
    _initializeFlavorByName(flavorFromDefine);
    AppLogger.debug('Flavor initialized from dart-define: $flavorFromDefine');
  } else if (flavorFromFlutterBuild.isNotEmpty) {
    // Flavor specified via flutter --flavor <name>
    _initializeFlavorByName(flavorFromFlutterBuild);
    AppLogger.debug(
      'Flavor initialized from flutter build flavor: $flavorFromFlutterBuild',
    );
  } else {
    // Fallback: detect flavor from package id.
    try {
      final info = await PackageInfo.fromPlatform();
      final packageName = info.packageName.toLowerCase();
      // tenaxnew/tenax3 must be checked before tenax: contains('tenax') matches them too.
      if (packageName.contains('tenaxnew')) {
        FlavorConfig.tenaxnew;
        AppLogger.debug('Flavor initialized from package id: tenaxnew');
      } else if (packageName.contains('tenax3')) {
        FlavorConfig.tenax3;
        AppLogger.debug('Flavor initialized from package id: tenax3');
      } else if (packageName.contains('tenax')) {
        FlavorConfig.tenax;
        AppLogger.debug('Flavor initialized from package id: tenax');
      } else if (packageName.contains('celestial')) {
        FlavorConfig.celestial;
        AppLogger.debug('Flavor initialized from package id: celestial');
      } else if (packageName.contains('pipze')) {
        FlavorConfig.pipze;
        AppLogger.debug('Flavor initialized from package id: pipze');
      } else if (packageName.contains('octa')) {
        FlavorConfig.octa;
        AppLogger.debug('Flavor initialized from package id: octa');
      } else if (packageName.contains('onsa')) {
        FlavorConfig.onsa;
        AppLogger.debug('Flavor initialized from package id: onsa');
      } else if (packageName.contains('profx')) {
        FlavorConfig.profx;
        AppLogger.debug('Flavor initialized from package id: profx');
      } else if (packageName.contains('afx')) {
        FlavorConfig.afx;
        AppLogger.debug('Flavor initialized from package id: afx');
      } else if (packageName.contains('kantara')) {
        FlavorConfig.kantara;
        AppLogger.debug('Flavor initialized from package id: kantara');
      } else if (packageName.contains('tradoxy')) {
        FlavorConfig.tradoxy;
        AppLogger.debug('Flavor initialized from package id: tradoxy');
      } else if (packageName.contains('askbid')) {
        FlavorConfig.askbid;
        AppLogger.debug('Flavor initialized from package id: askbid');
      } else if (packageName.contains('sr')) {
        FlavorConfig.sr;
        AppLogger.debug('Flavor initialized from package id: sr');
      } else if (packageName.contains('vr19')) {
        FlavorConfig.vr19;
        AppLogger.debug('Flavor initialized from package id: vr19');
      } else if (packageName.contains('goldenwolffx')) {
        FlavorConfig.goldenwolffx;
        AppLogger.debug('Flavor initialized from package id: goldenwolffx');
      } else if (packageName.contains('amirifx')) {
        FlavorConfig.amirifx;
        AppLogger.debug('Flavor initialized from package id: amirifx');
      } else if (packageName.contains('gtxprime')) {
        FlavorConfig.gtxprime;
        AppLogger.debug('Flavor initialized from package id: gtxprime');
      } else {
        FlavorConfig.pipze;
        AppLogger.debug('Flavor initialized: pipze (default)');
      }
    } catch (_) {
      FlavorConfig.pipze;
      AppLogger.debug('Flavor initialized: pipze (default)');
    }
  }
}

/// Initialize flavor by name
void _initializeFlavorByName(String flavorName) {
  switch (flavorName.toLowerCase()) {
    case 'afx':
      FlavorConfig.afx;
      break;
    case 'kantara':
      FlavorConfig.kantara;
      break;
    case 'pipze':
      FlavorConfig.pipze;
      break;
    case 'octa':
      FlavorConfig.octa;
      break;
    case 'tenax':
      FlavorConfig.tenax;
      break;
    case 'tenax3':
      FlavorConfig.tenax3;
      break;
    case 'tenaxnew':
      FlavorConfig.tenaxnew;
      break;
    case 'celestial':
      FlavorConfig.celestial;
      break;
    case 'onsa':
      FlavorConfig.onsa;
      break;
    case 'profx':
      FlavorConfig.profx;
      break;
    case 'tradoxy':
      FlavorConfig.tradoxy;
      break;
    case 'askbid':
      FlavorConfig.askbid;
      break;
    case 'sr':
      FlavorConfig.sr;
      break;
    case 'vr19':
      FlavorConfig.vr19;
      break;
    case 'goldenwolffx':
      FlavorConfig.goldenwolffx;
      break;
    case 'amirifx':
      FlavorConfig.amirifx;
      break;
    case 'gtxprime':
      FlavorConfig.gtxprime;
      break;

    default:
      FlavorConfig.pipze; // Default fallback
      AppLogger.error('Unknown flavor: $flavorName, using pipze as default');
  }
}

// adb --version
// flutter doctor
