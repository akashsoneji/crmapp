import 'dart:convert';

import 'package:crm_app/screens/home/more/finance/payment_methods_screen.dart';
import 'package:crm_app/screens/finance_v2/finance_flow_switch.dart';
import 'package:crm_app/screens/home/more/promotional/promotional_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:get/get.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';
import 'package:crm_app/controllers/more/more_controller.dart';
import 'package:crm_app/flavor_config.dart';
import 'package:crm_app/widgets/home/gradient_app_bar.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/controllers/auth_controller.dart';
import 'package:crm_app/routes/app_pages.dart';
import 'package:crm_app/services/one_click_trading_service.dart';
import 'package:crm_app/screens/home/more/one_click_trading_disclaimer_screen.dart';
import 'package:crm_app/screens/ibm/view_models/ibm_controller.dart';
import 'package:crm_app/widgets/brand_logo.dart';
import 'package:crm_app/widgets/more/more_new_widgets.dart';

import 'package:crm_app/services/secure_storage_service.dart';
import 'package:crm_app/services/app_lock_service.dart';
import 'package:crm_app/services/biometric_service.dart';
import 'package:crm_app/services/enabled_modules_service.dart';
import 'package:crm_app/services/live_chat_service.dart';
import 'package:crm_app/controllers/tenax_broker_selection_controller.dart';

class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> with WidgetsBindingObserver {
  final languageService = Get.find<LanguageService>();
  late final MoreController moreController;
  bool _hasLoadedInitialData = false;
  bool _isTenaxBrokerFlowEnabled = false;
  DateTime? _lastRefreshTime;
  List<Map<String, dynamic>> _tenaxProfiles = <Map<String, dynamic>>[];
  String? _currentTenaxProfileKey;
  String? _currentBrokerName;

  @override
  void initState() {
    super.initState();
    moreController = Get.put(MoreController());
    WidgetsBinding.instance.addObserver(this);
    _hasLoadedInitialData = false;
    // Don't fire API calls while a deferred broker switch is in flight —
    // the stored token belongs to the previous broker while FlavorConfig
    // already points at the new broker's URL. Hitting the dashboard now
    // would send the old token to the new host and trip a 401.
    if (!TenaxBrokerSelectionController.hasPendingBroker) {
      moreController.loadMoreScreenData();
      LiveChatService.load();
    }
    _loadTenaxProfiles();
    _hasLoadedInitialData = true;
    _lastRefreshTime = DateTime.now();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Refresh data when screen becomes visible after navigation
    // Only refresh if it's been more than 500ms since last refresh to avoid excessive calls
    // Reduced from 1 second to make it more responsive
    if (_hasLoadedInitialData &&
        (_lastRefreshTime == null ||
            DateTime.now().difference(_lastRefreshTime!).inMilliseconds >
                500)) {
      // Add a small delay to ensure screen is fully visible before refreshing
      Future.delayed(const Duration(milliseconds: 200), () {
        if (mounted) {
          _refreshDataIfNeeded();
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // Refresh when app resumes (user returns to app)
    if (state == AppLifecycleState.resumed) {
      _refreshDataIfNeeded();
    }
  }

  void _refreshDataIfNeeded() {
    if (mounted) {
      _lastRefreshTime = DateTime.now();
      // Skip API calls while a deferred broker switch is staged. The
      // stored token belongs to the previous broker's session but
      // FlavorConfig currently points at the new broker's host, so any
      // call here would send the old token to the new host and surface
      // as a 401 (which the app interprets as session expiry and
      // wipes the active session).
      final isBrokerSwitchInFlight =
          TenaxBrokerSelectionController.hasPendingBroker;
      if (!isBrokerSwitchInFlight) {
        moreController.loadMoreScreenData();
      }
      _loadTenaxProfiles();
      if (!isBrokerSwitchInFlight &&
          Get.isRegistered<EnabledModulesService>()) {
        Get.find<EnabledModulesService>().fetchEnabledModules(force: true);
      }
    }
  }

  Future<void> _loadTenaxProfiles() async {
    final isEnabled = await _isTenaxBrokerFeatureEnabled();
    if (!mounted) return;
    if (!isEnabled) {
      setState(() {
        _isTenaxBrokerFlowEnabled = false;
        _tenaxProfiles = <Map<String, dynamic>>[];
        _currentTenaxProfileKey = null;
        _currentBrokerName = null;
      });
      return;
    }

    await _seedCurrentProfileIfMissing();
    final profiles = await SecureStorageService.getTenaxUserBrokerProfiles();
    final current = await SecureStorageService.getTenaxCurrentProfileKey();
    if (!mounted) return;

    String? brokerName;
    final brokerData = await SecureStorageService.getTenaxBrokerSelection();
    if (brokerData != null) {
      final selectedName =
          (brokerData['selected_name'] ?? '').toString().trim();
      if (selectedName.isNotEmpty) {
        brokerName = selectedName;
      } else {
        final selectedSlug =
            (brokerData['selected_slug'] ??
                    brokerData['slug'] ??
                    brokerData['broker_list_item']?['slug'] ??
                    '')
                .toString();
        brokerName = selectedSlug.isNotEmpty ? selectedSlug : null;
      }
    }
    brokerName ??= FlavorConfig.instance.appName;

    setState(() {
      _isTenaxBrokerFlowEnabled = true;
      _tenaxProfiles = profiles;
      _currentTenaxProfileKey = current;
      _currentBrokerName = brokerName;
    });
  }

  Future<bool> _isTenaxBrokerFeatureEnabled() async {
    if (!FlavorConfig.isMultiBrokerEnabled) return false;
    return await SecureStorageService.getTenaxBrokerSelectionFlag();
  }

  Future<void> _seedCurrentProfileIfMissing() async {
    final authController = Get.find<AuthController>();
    final email = (authController.userEmail ?? '').trim().toLowerCase();
    final name = (authController.userFullName ?? '').trim();
    final brokerData = await SecureStorageService.getTenaxBrokerSelection();
    if (email.isEmpty || brokerData == null) return;

    final brokerSlug =
        (brokerData['selected_slug'] ??
                brokerData['slug'] ??
                brokerData['broker_list_item']?['slug'] ??
                '')
            .toString();
    if (brokerSlug.isEmpty) return;
    final profileKey = '$email|$brokerSlug';
    final existingProfiles =
        await SecureStorageService.getTenaxUserBrokerProfiles();
    final exists = existingProfiles.any(
      (item) => (item['profile_key'] ?? '').toString() == profileKey,
    );
    if (exists) {
      await SecureStorageService.setTenaxCurrentProfileKey(profileKey);
      return;
    }

    final authToken = await SecureStorageService.getAuthToken();
    final wsToken = await SecureStorageService.getWebsocketToken();
    final loginData = await SecureStorageService.getCompleteLoginData();
    final loginUser =
        loginData != null && loginData['user'] is Map<String, dynamic>
        ? loginData['user'] as Map<String, dynamic>
        : null;
    final loginEmail = (loginUser?['email'] ?? loginUser?['user_email'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (authToken == null || authToken.isEmpty) return;
    if (loginEmail.isNotEmpty && loginEmail != email) return;

    final profile = <String, dynamic>{
      'profile_key': profileKey,
      'user_email': email,
      'user_name': name.isNotEmpty
          ? name
          : (loginUser?['full_name'] ??
                    loginUser?['fullName'] ??
                    loginUser?['name'] ??
                    '')
                .toString(),
      'broker_name':
          (brokerData['selected_name'] ?? FlavorConfig.instance.appName)
              .toString(),
      'broker_slug': brokerSlug,
      'broker_logo_local_path': brokerData['selected_logo_local_path'] ?? '',
      'broker_logo_url': brokerData['selected_logo_url'] ?? '',
      'broker_data': brokerData,
      'login_data': {
        'token': authToken,
        'websocket_token': wsToken ?? '',
        'user': loginData?['user'],
        'is_logged_in': true,
      },
      'saved_at': DateTime.now().toIso8601String(),
    };
    await SecureStorageService.upsertTenaxUserBrokerProfile(profile);
  }

  Future<void> _onTapAccountDropdown() async {
    await _loadTenaxProfiles();
    if (!mounted) return;
    _showSwitchAccountBottomSheet();
  }

  void _showSwitchAccountBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => TweenAnimationBuilder<double>(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        tween: Tween(begin: 0.95, end: 1),
        builder: (context, value, child) =>
            Transform.scale(scale: value, child: child),
        child: _buildSwitchAccountSheet(),
      ),
    );
  }

  Widget _buildSwitchAccountSheet() {
    // Pin the currently-selected profile at the top of the list.
    final profiles = [..._tenaxProfiles];
    String? currentKey = _currentTenaxProfileKey;
    Map<String, dynamic>? active;
    final others = <Map<String, dynamic>>[];
    if (currentKey != null) {
      for (final p in profiles) {
        if ((p['profile_key'] ?? '').toString() == currentKey) {
          active = p;
        } else {
          others.add(p);
        }
      }
    } else {
      others.addAll(profiles);
    }

    // Max-height when scrollable: ~3.4 tiles. Below that, expand naturally.
    final scrollable = profiles.length > 3;
    final maxListHeight = 3.4 * 78.h;

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 14.w, vertical: 16.h),
      decoration: BoxDecoration(
        color: AppColors.whiteColor,
        borderRadius: BorderRadius.circular(22.r),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Gradient header strip
          Container(
            padding: EdgeInsets.fromLTRB(18.w, 14.h, 12.w, 16.h),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.primary.withValues(alpha: 0.10),
                  AppColors.primary.withValues(alpha: 0.02),
                ],
              ),
              borderRadius:
                  BorderRadius.vertical(top: Radius.circular(22.r)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36.w,
                      height: 36.w,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      child: Icon(
                        Icons.swap_horiz_rounded,
                        color: AppColors.primary,
                        size: 20.sp,
                      ),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            TranslationUtils.tr('more_screen_switch_account'),
                            style: AppTextStyles.heading,
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            profiles.isEmpty
                                ? TranslationUtils.tr('more_screen_no_accounts_yet')
                                : TranslationUtils.trArgs('more_screen_account_linked', {'profiles': '${profiles.length}', 'profiles2': '${profiles.length == 1 ? '' : 's'}'}),
                            style: TextStyle(
                              fontSize: 12.sp,
                              color: AppColors.textGrey,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(20.r),
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 32.w,
                        height: 32.w,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.whiteColor,
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          size: 18.sp,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Account list
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxListHeight),
              child: _tenaxProfiles.isEmpty
                  ? Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: 28.h,
                        horizontal: 18.w,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.account_circle_outlined,
                            size: 44.sp,
                            color:
                                AppColors.textGrey.withValues(alpha: 0.6),
                          ),
                          SizedBox(height: 10.h),
                          Text(
                            TranslationUtils.tr('more_screen_no_accounts_yet'),
                            style: TextStyle(
                              color: AppColors.textGrey,
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          SizedBox(height: 4.h),
                          Text(
                            TranslationUtils.tr('more_screen_tap_add_new_broker_to_link'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color:
                                  AppColors.textGrey.withValues(alpha: 0.85),
                              fontSize: 12.sp,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ShaderMask(
                      shaderCallback: (rect) {
                        // Top + bottom fade hints at scrollability.
                        return const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black,
                            Colors.black,
                            Colors.transparent,
                          ],
                          stops: [0.0, 0.04, 0.96, 1.0],
                        ).createShader(rect);
                      },
                      blendMode: BlendMode.dstIn,
                      child: ListView(
                        shrinkWrap: !scrollable,
                        physics: scrollable
                            ? const BouncingScrollPhysics()
                            : const NeverScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(14.w, 10.h, 14.w, 8.h),
                        children: [
                          if (active != null)
                            _buildAccountTile(active, isPrimary: true),
                          ...others.map(
                            (p) => _buildAccountTile(p, isPrimary: false),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          // Sticky CTA
          Container(
            padding: EdgeInsets.fromLTRB(18.w, 8.h, 18.w, 16.h),
            decoration: BoxDecoration(
              color: AppColors.whiteColor,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(22.r),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                width: double.infinity,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        AppColors.primary,
                        AppColors.primary.withValues(alpha: 0.85),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(14.r),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.30),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      // Direct navigate to broker selection - no extra sheet.
                      _openBrokerSelection();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      padding: EdgeInsets.symmetric(vertical: 12.h),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_rounded,
                          color: AppColors.whiteColor,
                          size: 20.sp,
                        ),
                        SizedBox(width: 6.w),
                        Text(
                          TranslationUtils.tr('more_screen_add_new_broker'),
                          style: TextStyle(
                            color: AppColors.whiteColor,
                            fontSize: 15.sp,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountTile(
    Map<String, dynamic> profile, {
    bool isPrimary = false,
  }) {
    final isSelected =
        (profile['profile_key'] ?? '').toString() == _currentTenaxProfileKey;
    final name = (profile['user_name'] ?? '').toString();
    final email = (profile['user_email'] ?? '').toString();
    final broker = (profile['broker_name'] ?? '').toString();
    final initials = _initialsFor(name.isNotEmpty ? name : email);

    final borderColor = isSelected
        ? AppColors.primary.withValues(alpha: 0.55)
        : AppColors.border;
    final bgColor = isSelected
        ? AppColors.primary.withValues(alpha: 0.06)
        : AppColors.whiteColor;

    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14.r),
          onTap: () async {
            Navigator.pop(context);
            await Future.delayed(const Duration(milliseconds: 120));
            await _selectTenaxProfile(profile);
          },
          child: Container(
            padding: EdgeInsets.fromLTRB(10.w, 10.h, 12.w, 10.h),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(14.r),
              border:
                  Border.all(color: borderColor, width: isSelected ? 1.4 : 1),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.10),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                // Gradient avatar with initials
                Container(
                  width: 42.w,
                  height: 42.w,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppColors.primary,
                        AppColors.primary.withValues(alpha: 0.65),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initials,
                    style: TextStyle(
                      color: AppColors.whiteColor,
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              name.isNotEmpty ? name : email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15.sp,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          if (isPrimary) ...[
                            SizedBox(width: 6.w),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6.w,
                                vertical: 2.h,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(6.r),
                              ),
                              child: Text(
                                'ACTIVE',
                                style: TextStyle(
                                  color: AppColors.whiteColor,
                                  fontSize: 9.sp,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      SizedBox(height: 3.h),
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: AppColors.textGrey,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      SizedBox(height: 4.h),
                      // Broker chip
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8.w,
                          vertical: 3.h,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(6.r),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.account_balance_rounded,
                              size: 11.sp,
                              color: AppColors.primary,
                            ),
                            SizedBox(width: 4.w),
                            Flexible(
                              child: Text(
                                broker,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 8.w),
                // Custom radio
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  width: 24.w,
                  height: 24.w,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected
                          ? AppColors.primary
                          : AppColors.textGrey.withValues(alpha: 0.5),
                      width: 2,
                    ),
                    color: isSelected ? AppColors.primary : Colors.transparent,
                  ),
                  alignment: Alignment.center,
                  child: isSelected
                      ? Icon(
                          Icons.check_rounded,
                          color: AppColors.whiteColor,
                          size: 14.sp,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _initialsFor(String input) {
    final cleaned = input.trim();
    if (cleaned.isEmpty) return '?';
    final parts =
        cleaned.split(RegExp(r'\s+|@')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return cleaned.substring(0, 1).toUpperCase();
    if (parts.length == 1) {
      final p = parts.first;
      return p.length == 1
          ? p.toUpperCase()
          : p.substring(0, 2).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  Future<void> _selectTenaxProfile(Map<String, dynamic> profile) async {
    if (!await _isTenaxBrokerFeatureEnabled()) return;
    final brokerData = profile['broker_data'] is Map<String, dynamic>
        ? profile['broker_data'] as Map<String, dynamic>
        : null;
    if (brokerData == null) return;

    await SecureStorageService.saveTenaxBrokerSelection(brokerData);
    await SecureStorageService.setTenaxCurrentProfileKey(
      (profile['profile_key'] ?? '').toString(),
    );

    // ── Apply FlavorConfig (URL, colors, logo) ───────────────────────────
    final runtimeConfig =
        brokerData['broker_runtime_config'] is Map<String, dynamic>
        ? brokerData['broker_runtime_config'] as Map<String, dynamic>
        : brokerData;
    final selectedName = (brokerData['selected_name'] ?? '').toString();
    final selectedLogo =
        (brokerData['selected_logo_local_path'] ??
                brokerData['selected_logo_url'] ??
                '')
            .toString();

    FlavorConfig.applyTenaxBrokerRuntimeConfig(
      config: runtimeConfig,
      brokerName: selectedName.isNotEmpty ? selectedName : null,
      brokerLogoUrl: selectedLogo.isNotEmpty ? selectedLogo : null,
      brokerData: brokerData,
    );

    // ── Restore auth token from saved login_data ─────────────────────────
    final loginData = profile['login_data'];
    if (loginData is Map) {
      final token = (loginData['token'] ?? '').toString();
      final wsToken = (loginData['websocket_token'] ?? '').toString();
      final userData = loginData['user'];
      if (token.isNotEmpty) {
        await SecureStorageService.saveAuthToken(token);
        await SecureStorageService.saveWebsocketToken(wsToken);
        if (userData is Map<String, dynamic>) {
          await SecureStorageService.saveUserData(
            jsonEncode({
              'token': token,
              'websocket_token': wsToken,
              'user': userData,
              'is_logged_in': true,
            }),
          );
        }
        await SecureStorageService.saveLoginStatus(true);
        // Reload user data in AuthController
        try {
          await Get.find<AuthController>().getUserData();
        } catch (_) {}
      }
    }

    // ── Global Branding & Data Refresh ──────────────────────────────────
    // 1. Increment branding index to trigger Immediate UI theme/color refresh
    Get.find<LanguageService>().brandingUpdateIndex.value++;

    // 2. Reload saved profile list, then redirect like a fresh logged-in user flow.
    await _loadTenaxProfiles();
    Get.offAllNamed(AppPages.TRADING, arguments: 3);
  }

  /// Direct navigation to the multi-broker selection screen.
  /// Snapshots the active session so the user can return via the Home
  /// button on the broker selection / login / register screens.
  Future<void> _openBrokerSelection() async {
    final snapshot = await SecureStorageService.snapshotCurrentSession();
    Get.toNamed(
      AppPages.TENAX_BROKER_SELECTION,
      arguments: {
        'nextRoute': AppPages.LOGIN,
        'allowBack': true,
        'cameFromLoggedInSession': true,
        'pendingBroker': true,
        'forceAuth': true,
        'preserveBroker': false,
        'shadowAuthToken': snapshot?.token,
        'shadowWsToken': snapshot?.wsToken,
        'shadowUserDataJson': snapshot?.userJson,
      },
    );
  }

  Future<void> _handleSwitchToIB() async {
    final ibmController = Get.isRegistered<IbmController>()
        ? Get.find<IbmController>()
        : Get.put(IbmController());
    await ibmController.checkSystemAndNavigate();
  }

  int _calculateCompletion(StageCompletion? stage) {
    //print('_calculateCompletion - stage: $stage');
    if (stage == null) {
      //print('_calculateCompletion - stage is null, returning 0');
      return 0;
    }

    //print('_calculateCompletion - mobileVerified: ${stage.mobileVerified}');
    //print('_calculateCompletion - emailVerified: ${stage.emailVerified}');
    //print('_calculateCompletion - personalDetails: ${stage.personalDetails}');
    //print('_calculateCompletion - identityVerified: ${stage.identityVerified}');
    //print('_calculateCompletion - addressProofVerified: ${stage.addressProofVerified}',);

    int completion = 0;

    if (stage.mobileVerified == true) {
      completion += 20;
    }

    // Step 2: Check email verification - if emailVerified is not null (has valid DateTime)
    if (stage.emailVerified == true) {
      completion += 20;
      // print('Step 2 - Email Verified: +20% = $completion%');
    } else {
      // print('Step 2 - Email Not Verified: $completion%');
    }

    // Step 3: Check personal details - if personalDetails is true
    if (stage.personalDetails == true) {
      completion += 20;
      // print('Step 3 - Personal Details: +20% = $completion%');
    } else {
      // print('Step 3 - Personal Details Not Complete: $completion%');
    }

    // Step 4: Check identity verification - if identityVerified is true
    if (stage.identityVerified == true) {
      completion += 20;
      // print('Step 4 - Identity Verified: +20% = $completion%');
    } else {
      // print('Step 4 - Identity Not Verified: $completion%');
    }

    // Step 5: Check address proof verification - if addressProofVerified is true
    if (stage.addressProofVerified == true) {
      completion += 20;
      // print('Step 5 - Address Proof Verified: +20% = $completion%');
    } else {
      // print('Step 5 - Address Proof Not Verified: $completion%');
    }

    // print('FINAL COMPLETION: $completion%');
    return completion;
  }

  void _openProfile(bool isProfileVerified) {
    if (isProfileVerified) {
      Get.toNamed(AppPages.VIEW_PROFILE);
    } else {
      Get.toNamed(AppPages.EDIT_PROFILE, arguments: isProfileVerified);
    }
  }

  /// New-design (tenaxnew) body. Same data sources and handlers as the
  /// legacy body below; only the presentation differs.
  Widget _buildNewDesignBody(AuthController authController) {
    final quickActions = [
      MoreQuickAction(
        svgIcon: 'deposit',
        label: languageService.tr('general_deposit'),
        onTap: () => Get.to(
          () => FinanceFlowSwitch.deposit(
            accountNumber: '',
            legacy: () => PaymentMethodsScreen(accountNumber: ''),
          ),
        ),
      ),
      MoreQuickAction(
        svgIcon: 'withdrawal',
        label: languageService.tr('general_withdraw'),
        onTap: () => Get.toNamed(AppPages.WITHDRAWAL),
      ),
      MoreQuickAction(
        svgIcon: 'internal-transfer',
        label: languageService.tr('general_transfer'),
        onTap: () => Get.toNamed(AppPages.INTERNAL_TRANSFER),
      ),
      MoreQuickAction(
        svgIcon: 'clock',
        label: languageService.tr('general_history'),
        onTap: () => Get.toNamed(AppPages.TRANSACTION_HISTORY),
      ),
    ];

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(14.w, 10.h, 14.w, 24.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Obx(() {
            final stage = moreController.dashboardModel.value?.data
                ?.stageCompletion;
            final completion = _calculateCompletion(stage);
            final isProfileVerified =
                (stage?.emailVerified == true) &&
                (stage?.mobileVerified == true) &&
                (stage?.personalDetails == true);
            final name = authController.userFullName ?? '';
            final email = authController.userEmail ?? '';
            final showBroker = _isTenaxBrokerFlowEnabled &&
                (_currentBrokerName ?? '').isNotEmpty;
            return MoreProfileHero(
              name: name,
              email: email,
              initials: _initialsFor(name.isNotEmpty ? name : email),
              brokerName: showBroker ? _currentBrokerName : null,
              isFullyVerified: completion == 100,
              completion: completion,
              isProfileVerified: isProfileVerified,
              onProfileTap: () => _openProfile(isProfileVerified),
              onSwitchAccount:
                  _isTenaxBrokerFlowEnabled ? _onTapAccountDropdown : null,
              quickActions: quickActions,
            );
          }),
          GetBuilder<MoreController>(
            builder: (controller) {
              final stage = controller.dashboardModel.value?.data
                  ?.stageCompletion;
              if (_calculateCompletion(stage) == 100) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: EdgeInsets.only(top: 10.h),
                child: VerifyAccountCard(
                  title: languageService.tr('verify_your_account'),
                  subTitle: languageService.tr(
                    'complete_verification_to_unlock',
                  ),
                  percentage: '',
                ),
              );
            },
          ),
          MoreSectionLabel(
            title: languageService.trf('more_explore', 'Explore'),
          ),
          Obx(() {
            final modulesService = Get.find<EnabledModulesService>();
            final modules = modulesService.modules.value;
            return MoreFeatureGrid(
              items: [
                MoreFeatureItem(
                  svgIcon: 'dollar-circle',
                  label: languageService.tr('general_finance'),
                  onTap: () async {
                    await Get.toNamed(AppPages.FINANCE);
                    if (mounted) _refreshDataIfNeeded();
                  },
                ),
                if (modulesService.isPromotionalMenuVisible)
                  MoreFeatureItem(
                    svgIcon: 'promotional',
                    label: languageService.tr('general_promotional'),
                    onTap: () => Get.to(
                      () => const PromotionalScreen(),
                      transition: Transition.rightToLeft,
                    ),
                  ),
                // `enabled-modules.ib` off → admin hid the IB area.
                if (EnabledModulesService.flags.ib)
                  MoreFeatureItem(
                    svgIcon: 'dashboard',
                    label: languageService.tr('more_dashboard'),
                    onTap: () async => await _handleSwitchToIB(),
                  ),
                if (modules?.copytrading ?? false)
                  MoreFeatureItem(
                    svgIcon: 'copy-trading',
                    label: languageService.tr('more_copy_trading'),
                    onTap: () => Get.toNamed(AppPages.COPY_TRADING_MAIN),
                  ),
                if (modules?.pmam ?? false)
                  MoreFeatureItem(
                    svgIcon: 'dashboard',
                    label: 'PAMM',
                    onTap: () => Get.toNamed(AppPages.PMAM_MAIN),
                  ),
                if (modules?.tradingCentral ?? false)
                  MoreFeatureItem(
                    svgIcon: '',
                    materialIcon: Icons.insights_rounded,
                    label: languageService.trf(
                      'trading_central_title',
                      'Trading Central',
                    ),
                    onTap: () => Get.toNamed(AppPages.TRADING_CENTRAL),
                  ),
                MoreFeatureItem(
                  svgIcon: 'setting/notifications',
                  label: languageService.trf(
                    'general_notifications',
                    'Notifications',
                  ),
                  onTap: () => Get.toNamed(AppPages.NOTIFICATIONS),
                ),
                MoreFeatureItem(
                  svgIcon: 'democontest-icon',
                  label: languageService.tr('more_demo_contest'),
                  onTap: () => Get.toNamed(AppPages.DEMO_CONTEST),
                ),
              ],
            );
          }),
          MoreSectionLabel(
            title: languageService.tr('general_tradind_settings'),
          ),
          const MoreSettingsGroup(children: [_OneClickTradingMenuItem()]),
          MoreSectionLabel(title: languageService.tr('more_app_settings')),
          MoreSettingsGroup(
            children: [
              MoreSettingsRow(
                svgIcon: 'settings',
                label: languageService.tr('more_app_settings'),
                onTap: () => Get.toNamed(AppPages.SETTING),
              ),
            ],
          ),
          MoreSectionLabel(
            title: languageService.tr('general_account_security'),
          ),
          // Obx: the live-chat row appears once the broker config loads.
          Obx(() {
            final liveChat = LiveChatService.config.value;
            final showLiveChat = liveChat != null && liveChat.enabled;
            return MoreSettingsGroup(
              children: [
                MoreSettingsRow(
                  svgIcon: 'support',
                  label: languageService.tr('ticket_title'),
                  onTap: () => Get.toNamed(AppPages.TICKET_LIST),
                ),
                if (showLiveChat)
                  MoreSettingsRow(
                    svgIcon: 'support',
                    label: liveChat.label.isNotEmpty
                        ? liveChat.label
                        : languageService.tr('live_chat'),
                    onTap: LiveChatService.open,
                  ),
                const _BiometricLoginMenuItem(),
                MoreSettingsRow(
                  svgIcon: 'two_factor_auth',
                  label: languageService.tr('two_factor_authentication'),
                  onTap: () => Get.toNamed(AppPages.TWO_FACTOR_AUTH),
                ),
                MoreSettingsRow(
                  svgIcon: 'personal_info',
                  label: languageService.tr('delete_account'),
                  onTap: () => _showDeleteAccountDialog(authController),
                  isDestructive: true,
                ),
              ],
            );
          }),
          SizedBox(height: 16.h),
          MoreLogoutButton(
            label: languageService.tr('more_logout'),
            onTap: () => _showLogoutDialog(authController),
          ),
          SizedBox(height: 12.h),
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const SizedBox.shrink();
              return Text(
                '${languageService.tr('version_label')} ${snapshot.data!.version}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.sp,
                  color: AppColors.textGrey,
                  fontWeight: FontWeight.w500,
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AuthController authController = Get.find<AuthController>();
    final languageService = Get.find<LanguageService>();

    final bool useGradientBar = FlavorConfig.usesNewHomeDesign;
    final notificationsAction = IconButton(
      icon: Icon(
        Icons.notifications_none_rounded,
        size: 24.sp,
        color:
            useGradientBar ? AppColors.onColoredBackground : AppColors.primary,
      ),
      padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 8.h),
      onPressed: () => Get.toNamed(AppPages.NOTIFICATIONS),
    );

    return Scaffold(
      backgroundColor: AppColors.tradeBackgroundCenterColor,
      appBar:
          useGradientBar
              ? GradientAppBar(
                title: languageService.tr('setting_title'),
                actions: [notificationsAction],
              )
              : AppBar(
                scrolledUnderElevation: 0.0,
                backgroundColor: AppColors.tradeBackgroundCenterColor,
                elevation: 0,
                title: Text(
                  languageService.tr('setting_title'),
                  style: AppTextStyles.screenTitle,
                ),
                centerTitle: true,
                actions: [notificationsAction],
              ),
      body: useGradientBar
          ? _buildNewDesignBody(authController)
          : SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16.w,
            8.h,
            16.w,
            40.h + MediaQuery.of(context).padding.bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Profile Section Card
              Container(
                padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
                decoration: BoxDecoration(
                  color: AppColors.whiteColor,
                  borderRadius: BorderRadius.circular(16.r),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.border.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 24.r,
                      backgroundColor: AppColors.primary.withOpacity(0.1),
                      child: Icon(
                        Icons.person,
                        size: 28.r,
                        color: AppColors.primary,
                      ),
                    ),
                    SizedBox(width: 14.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Obx(() {
                                  final name =
                                      authController.userFullName ?? '';
                                  return Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 18.sp,
                                      color: AppColors.textPrimary,
                                    ),
                                  );
                                }),
                              ),
                              SizedBox(width: 6.w),
                              GetBuilder<MoreController>(
                                builder: (controller) {
                                  final model = controller.dashboardModel.value;
                                  final stage = model?.data?.stageCompletion;
                                  final completion = _calculateCompletion(
                                    stage,
                                  );
                                  return Icon(
                                    Icons.verified,
                                    color: (completion == 100)
                                        ? AppColors.primary
                                        : AppColors.icongrey.withValues(
                                            alpha: 0.3,
                                          ),
                                    size: 18.r,
                                  );
                                },
                              ),
                            ],
                          ),
                          SizedBox(height: 2.h),
                          Obx(() {
                            final email = authController.userEmail ?? '';
                            return Text(
                              email,
                              style: TextStyle(
                                color: AppColors.textGrey,
                                fontSize: 13.sp,
                                fontWeight: FontWeight.w400,
                              ),
                            );
                          }),
                          if (_isTenaxBrokerFlowEnabled &&
                              (_currentBrokerName ?? '').isNotEmpty) ...[
                            SizedBox(height: 2.h),
                            Row(
                              children: [
                                Icon(
                                  Icons.business_rounded,
                                  size: 13.sp,
                                  color: AppColors.textGrey,
                                ),
                                SizedBox(width: 4.w),
                                Flexible(
                                  child: Text(
                                    _currentBrokerName!,
                                    style: TextStyle(
                                      color: AppColors.textGrey,
                                      fontSize: 12.sp,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Obx(() {
                          final model = moreController.dashboardModel.value;
                          final stage = model?.data?.stageCompletion;
                          final isProfileVerified =
                              (stage?.emailVerified == true) &&
                              (stage?.mobileVerified == true) &&
                              (stage?.personalDetails == true);
                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20.r),
                              onTap: () {
                                if (isProfileVerified) {
                                  Get.toNamed(AppPages.VIEW_PROFILE);
                                } else {
                                  Get.toNamed(
                                    AppPages.EDIT_PROFILE,
                                    arguments: isProfileVerified,
                                  );
                                }
                              },
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                horizontal: 8.w,
                                vertical: 4.h,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(20.r),
                              ),
                                child: isProfileVerified
                                    ? Icon(
                                        Icons.remove_red_eye_outlined,
                                        size: 18.sp,
                                        color: AppColors.primary,
                                      )
                                    : SvgPicture.asset(
                                        'assets/svg/edit_profile.svg',
                                        height: 18.h,
                                        width: 18.w,
                                        color: AppColors.primary,
                                      ),
                              ),
                            ),
                          );
                        }),
                        if (_isTenaxBrokerFlowEnabled) ...[
                          SizedBox(height: 6.h),
                          InkWell(
                            onTap: _onTapAccountDropdown,
                            borderRadius: BorderRadius.circular(20.r),
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 8.w,
                                vertical: 4.h,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(20.r),
                              ),
                              child: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: AppColors.primary,
                                size: 20.sp,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),

              SizedBox(height: 8.h),
              GetBuilder<MoreController>(
                builder: (controller) {
                  final model = controller.dashboardModel.value;
                  final stage = model?.data?.stageCompletion;
                  final completion = _calculateCompletion(stage);
                  return completion == 100
                      ? const SizedBox.shrink()
                      : Column(
                          children: [
                            VerifyAccountCard(
                              title: languageService.tr('verify_your_account'),
                              subTitle: languageService.tr(
                                'complete_verification_to_unlock',
                              ),
                              percentage: '',
                            ),
                          ],
                        );
                },
              ),
              SizedBox(height: 8.h),

              // Quick Actions Bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _QuickActionButton(
                    icon: 'deposit',
                    label: languageService.tr('general_deposit'),
                    color: AppColors.quickActionGreen, // Green
                    onTap: () => Get.to(
                      () => FinanceFlowSwitch.deposit(
                        accountNumber: '',
                        legacy: () => PaymentMethodsScreen(accountNumber: ''),
                      ),
                    ),
                  ),
                  _QuickActionButton(
                    icon: 'withdrawal',
                    label: languageService.tr('general_withdraw'),
                    color: AppColors.quickActionOrange, // Orange
                    onTap: () => Get.toNamed(AppPages.WITHDRAWAL),
                  ),
                  _QuickActionButton(
                    icon: 'internal-transfer',
                    label: languageService.tr('general_transfer'),
                    color: AppColors.quickActionBlue, // Blue
                    onTap: () => Get.toNamed(AppPages.INTERNAL_TRANSFER),
                  ),
                  _QuickActionButton(
                    icon: 'clock',
                    label: languageService.tr('general_history'),
                    color: AppColors.quickActionPurple, // Purple
                    onTap: () => Get.toNamed(AppPages.TRANSACTION_HISTORY),
                  ),
                ],
              ),

              // Verification Card (if not completed)

              // Financial Section
              // _SectionHeader(title: languageService.tr('general_financial')),
              Obx(() {
                final modulesService = Get.find<EnabledModulesService>();
                final modules = modulesService.modules.value;
                final showCopyTrading = modules?.copytrading ?? false;
                final showPmam = modules?.pmam ?? false;
                final showTradingCentral = modules?.tradingCentral ?? false;
                final showPromotional = modulesService.isPromotionalMenuVisible;

                final items = <Widget>[
                  _MenuItem(
                    icon: 'dollar-circle',
                    label: languageService.tr('general_finance'),
                    onTap: () async {
                      await Get.toNamed(AppPages.FINANCE);
                      if (mounted) _refreshDataIfNeeded();
                    },
                  ),
                  // `enabled-modules.ib` off → admin hid the IB area.
                  if (EnabledModulesService.flags.ib)
                    _MenuItem(
                      icon: 'dashboard',
                      label: languageService.tr('more_dashboard'),
                      onTap: () async => await _handleSwitchToIB(),
                    ),
                ];

                if (showPromotional) {
                  items.insert(
                    1,
                    _MenuItem(
                      icon: 'promotional',
                      label: languageService.tr('general_promotional'),
                      onTap: () => Get.to(
                        () => const PromotionalScreen(),
                        transition: Transition.rightToLeft,
                      ),
                    ),
                  );
                }

                if (showCopyTrading) {
                  items.add(
                    _MenuItem(
                      icon: 'copy-trading',
                      label: languageService.tr('more_copy_trading'),
                      onTap: () => Get.toNamed(AppPages.COPY_TRADING_MAIN),
                    ),
                  );
                }
                if (showPmam) {
                  items.add(
                    _MenuItem(
                      icon: 'dashboard',
                      label: 'PAMM',
                      onTap: () => Get.toNamed(AppPages.PMAM_MAIN),
                    ),
                  );
                }
                if (showTradingCentral) {
                  items.add(
                    _MenuItem(
                      icon: '',
                      materialIcon: Icons.insights_rounded,
                      label: languageService.trf(
                        'trading_central_title',
                        'Trading Central',
                      ),
                      onTap: () => Get.toNamed(AppPages.TRADING_CENTRAL),
                    ),
                  );
                }
                items.add(
                  _MenuItem(
                    icon: 'setting/notifications',
                    label: languageService.trf(
                      'general_notifications',
                      'Notifications',
                    ),
                    onTap: () => Get.toNamed(AppPages.NOTIFICATIONS),
                  ),
                );

                items.add(
                  _MenuItem(
                    icon: 'democontest-icon',
                    label: languageService.tr('more_demo_contest'),
                    onTap: () => Get.toNamed(AppPages.DEMO_CONTEST),
                  ),
                );

                return _CardGroup(children: items);
              }),

              SizedBox(height: 20.h),

              // Account & Security Section
              _SectionHeader(
                title: languageService.tr('general_tradind_settings'),
              ),
              _CardGroup(children: [const _OneClickTradingMenuItem()]),

              SizedBox(height: 20.h),

              // App Settings Section
              _SectionHeader(
                title: languageService.tr('more_app_settings'),
              ),
              // Language, theme, password, sessions, login activity and
              // platforms live on the App Settings screen.
              _CardGroup(
                children: [
                  _MenuItem(
                    icon: 'settings',
                    label: languageService.tr('more_app_settings'),
                    onTap: () => Get.toNamed(AppPages.SETTING),
                  ),
                ],
              ),

              SizedBox(height: 20.h),

              // Others Section
              _SectionHeader(
                title: languageService.tr('general_account_security'),
              ),
              _CardGroup(
                children: [
                  _MenuItem(
                    icon: 'support',
                    label: languageService.tr('ticket_title'),
                    onTap: () => Get.toNamed(AppPages.TICKET_LIST),
                  ),
                  // Shown only when `GET user/live-chat` says enabled; label
                  // comes from the broker's admin setting.
                  Obx(() {
                    final liveChat = LiveChatService.config.value;
                    if (liveChat == null || !liveChat.enabled) {
                      return const SizedBox.shrink();
                    }
                    return _MenuItem(
                      icon: 'support',
                      label: liveChat.label.isNotEmpty
                          ? liveChat.label
                          : languageService.tr('live_chat'),
                      onTap: LiveChatService.open,
                    );
                  }),
                  const _BiometricLoginMenuItem(),
                  _MenuItem(
                    icon: 'two_factor_auth',
                    label: languageService.tr('two_factor_authentication'),
                    onTap: () => Get.toNamed(AppPages.TWO_FACTOR_AUTH),
                  ),
                  _MenuItem(
                    icon: 'personal_info',
                    label: languageService.tr('delete_account'),
                    onTap: () => _showDeleteAccountDialog(authController),
                  ),
                  _MenuItem(
                    icon: 'logout',
                    label: languageService.tr('more_logout'),
                    onTap: () => _showLogoutDialog(authController),
                    color: AppColors.error,
                    showArrow: false,
                  ),
                ],
              ),

              SizedBox(height: 22.h),

              // App Version
              // App Version
              FutureBuilder<PackageInfo>(
                future: PackageInfo.fromPlatform(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const SizedBox.shrink();
                  final version = snapshot.data!.version;

                  return Center(
                    child: Text(
                      '${languageService.tr('version_label')} $version',
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: AppColors.textGrey.withValues(alpha: 0.6),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  );
                },
              ),
              SizedBox(height: 42.h),
            ],
          ),
        ),
      ),
    );
  }

  String _logoutBrokerLogoSource() {
    final brokerData = FlavorConfig.brokerData;
    final candidates = <String>[
      (brokerData?['selected_logo_local_path'] ?? '').toString(),
      (brokerData?['selected_logo_url'] ?? '').toString(),
      (brokerData?['app_icon_url'] ?? '').toString(),
      (brokerData?['app_logo_url'] ?? '').toString(),
      (brokerData?['logo_url'] ?? '').toString(),
      (brokerData?['logoUrl'] ?? '').toString(),
      FlavorConfig.effectiveLogo,
    ];

    for (final candidate in candidates) {
      final value = candidate.trim();
      if (value.isNotEmpty) return value;
    }
    return FlavorConfig.svgLogoAsset;
  }

  void _showLogoutDialog(AuthController authController) {
    final logoSource = _logoutBrokerLogoSource();
    Get.dialog(
      Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: AppColors.whiteColor,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 20.h),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: AppColors.whiteColor,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // App logo - replace asset path with your app logo svg or image
              // BrandLogo(
              //   source: logoSource,
              //   height: 60.h,
              //   width: 60.w,
              //   color:
              //       FlavorConfig.isONSA() && !FlavorConfig.hasRemoteLogo
              //           ? AppColors.primary
              //           : null,
              // ),
              SizedBox(height: 24.h),
              Text(
                languageService.tr('logout_confirm_message'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15.sp,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              SizedBox(height: 16.h),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: Obx(
                      () => InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: authController.isLoading
                            ? null
                            : () async {
                                await authController.logout();
                              },
                        child: Container(
                          height: 44.h,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            languageService.tr('navigation_yes'),
                            style: TextStyle(
                              color: AppColors.whiteColor,
                              fontSize: 16.sp,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 16.w),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Get.back(closeOverlays: true);
                      },
                      child: Container(
                        height: 44.h,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          languageService.tr('navigation_no'),
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 16.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDeleteAccountDialog(AuthController authController) {
    final TextEditingController _passwordController = TextEditingController();
    final RxBool _isPasswordEmpty = false.obs;
    Get.dialog(
      Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: AppColors.whiteColor,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 20.h),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: AppColors.whiteColor,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // App logo - replace asset path with your app logo svg or image
              BrandLogo(
                source: FlavorConfig.effectiveLogo,
                height: 80.h,
                width: 80.w,
                color: FlavorConfig.isONSA() && !FlavorConfig.hasRemoteLogo
                    ? AppColors.primary
                    : null,
              ),
              SizedBox(height: 24.h),
              Text(
                languageService.tr('delete_account_confirm_message'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15.sp,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(vertical: 16.h),
                child: Obx(
                  () => TextField(
                    controller: _passwordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      hintText: languageService.tr(
                        'delete_account_password_hint',
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: _isPasswordEmpty.value
                              ? AppColors.error
                              : AppColors.textGrey,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: _isPasswordEmpty.value
                              ? AppColors.error
                              : AppColors.textGrey,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: _isPasswordEmpty.value
                              ? AppColors.error
                              : AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: Obx(
                      () => InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: authController.isLoading
                            ? null
                            : () {
                                if (_passwordController.text.isEmpty) {
                                  _isPasswordEmpty.value = true;
                                } else {
                                  _isPasswordEmpty.value = false;
                                  authController.deleteAccount({
                                    "password": _passwordController.text,
                                    "reason": languageService.tr(
                                      'delete_account_reason_no_longer_needed',
                                    ),
                                    "accept_terms": true,
                                    "confirm_deletion": true,
                                  });
                                }
                              },
                        child: Container(
                          height: 48.h,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            languageService.tr('navigation_yes'),
                            style: TextStyle(
                              color: AppColors.whiteColor,
                              fontSize: 16.sp,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 16.w),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Get.back(closeOverlays: true);
                      },
                      child: Container(
                        height: 48.h,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          languageService.tr('navigation_no'),
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 16.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final String icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12.r),
      child: Container(
        width: MediaQuery.of(context).size.width * 0.21,
        padding: EdgeInsets.symmetric(vertical: 8.h),
        child: Column(
          children: [
            Container(
              width: 48.w,
              height: 48.w,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Center(
                child: SvgPicture.asset(
                  'assets/svg/more/$icon.svg',
                  width: 20.w,
                  height: 20.w,
                  color: color,
                ),
              ),
            ),
            SizedBox(height: 8.h),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.sp,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary.withValues(alpha: 0.8),
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: 4.w, bottom: 10.h, top: 2.h),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 10.5.sp,
          fontWeight: FontWeight.w700,
          color: AppColors.textGrey.withValues(alpha: 0.75),
          letterSpacing: 1.0,
        ),
      ),
    );
  }
}

class _CardGroup extends StatelessWidget {
  final List<Widget> children;
  const _CardGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.whiteColor,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: AppColors.icongrey.withValues(alpha: 0.14)),
      ),
      child: Column(
        children: children.asMap().entries.map((entry) {
          int idx = entry.key;
          Widget val = entry.value;
          if (idx == children.length - 1) return val;
          return Column(
            children: [
              val,
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 14.w),
                child: Divider(
                  height: 1,
                  color: AppColors.icongrey.withValues(alpha: 0.14),
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }
}

class _MenuItemWithButton extends StatelessWidget {
  final String icon;
  final String label;
  final String buttonText;
  final VoidCallback onTap;
  final VoidCallback onButtonTap;

  const _MenuItemWithButton({
    required this.icon,
    required this.label,
    required this.buttonText,
    required this.onTap,
    required this.onButtonTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16.r),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 6.h),
          child: Row(
            children: [
              Container(
                width: 30.w,
                height: 30.w,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: SvgPicture.asset(
                    'assets/svg/more/$icon.svg',
                    height: 16.h,
                    width: 16.w,
                    color: AppColors.primary,
                  ),
                ),
              ),
              SizedBox(width: 14.w),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontFamily: 'Roboto',
                    fontWeight: FontWeight.w400,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: onButtonTap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.whiteColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 4.h,
                  ),
                  elevation: 0,
                  minimumSize: Size(0, 30.h),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  buttonText,
                  style: TextStyle(
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w700,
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

class _MenuItem extends StatelessWidget {
  final String icon;

  /// Used instead of the `assets/svg/more/$icon.svg` asset when set, for
  /// entries that have no SVG in the brand asset set.
  final IconData? materialIcon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final bool showArrow;

  const _MenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.materialIcon,
    this.color,
    this.showArrow = true,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18.r),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 11.h),
          child: Row(
            children: [
              Container(
                width: 34.w,
                height: 34.w,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: materialIcon != null
                      ? Icon(materialIcon, size: 18.sp, color: AppColors.primary)
                      : SvgPicture.asset(
                          'assets/svg/more/$icon.svg',
                          height: 18.h,
                          width: 18.w,
                          color: AppColors.primary,
                        ),
                ),
              ),
              SizedBox(width: 14.w),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w400,
                    color: color ?? AppColors.textPrimary,
                  ),
                ),
              ),
              if (showArrow)
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16.sp,
                  color: AppColors.icongrey.withValues(alpha: 0.6),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OneClickTradingMenuItem extends StatefulWidget {
  const _OneClickTradingMenuItem();

  @override
  State<_OneClickTradingMenuItem> createState() =>
      _OneClickTradingMenuItemState();
}

class _OneClickTradingMenuItemState extends State<_OneClickTradingMenuItem> {
  final OneClickTradingService _oneClickService =
      OneClickTradingService.instance;
  bool _isEnabled = false;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final enabled = await _oneClickService.isOneClickTradingEnabled();
    if (mounted) {
      setState(() {
        _isEnabled = enabled;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 11.h),
      child: Row(
        children: [
          Container(
            width: 34.w,
            height: 34.w,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Icon(
                Icons.touch_app_rounded,
                size: 18.sp,
                color: AppColors.primary,
              ),
            ),
          ),
          SizedBox(width: 14.w),
          Expanded(
            child: Text(
              TranslationUtils.tr('more_screen_one_click_trading'),
              style: TextStyle(
                fontFamily: 'Roboto',
                fontSize: 14.sp,
                fontWeight: FontWeight.w400,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          GestureDetector(
            onTap: () async {
              if (!_isEnabled) {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        const OneClickTradingDisclaimerScreen(),
                  ),
                );
                await _loadState();
              } else {
                await _oneClickService.setOneClickTradingEnabled(false);
                setState(() => _isEnabled = false);
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 44.w,
              height: 24.h,
              decoration: BoxDecoration(
                color: _isEnabled
                    ? AppColors.primary
                    : AppColors.icongrey.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(20.r),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 200),
                alignment: _isEnabled
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                curve: Curves.easeOut,
                child: Container(
                  padding: EdgeInsets.all(2.w),
                  margin: EdgeInsets.symmetric(horizontal: 4.w),
                  width: 16.w,
                  height: 16.w,
                  decoration: BoxDecoration(
                    color: AppColors.whiteColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.border.withValues(alpha: 0.1),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BiometricLoginMenuItem extends StatefulWidget {
  const _BiometricLoginMenuItem();

  @override
  State<_BiometricLoginMenuItem> createState() =>
      _BiometricLoginMenuItemState();
}

class _BiometricLoginMenuItemState extends State<_BiometricLoginMenuItem> {
  bool _isEnabled = false;
  bool _isBusy = false;
  final _languageService = Get.find<LanguageService>();

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final enabled = await SecureStorageService.getBiometricEnabled();
    if (!mounted) return;
    setState(() {
      _isEnabled = enabled;
    });
  }

  Future<void> _showNotEnrolledDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: AppColors.cardBackground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.r),
          ),
          title: Text(
            _languageService.tr('biometric_not_enabled_title'),
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            _languageService.tr('biometric_not_enabled_message'),
            style: TextStyle(color: AppColors.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                _languageService.tr('common_close'),
                style: TextStyle(color: AppColors.primary),
              ),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await BiometricService.instance.openDeviceSecuritySettings();
              },
              child: Text(
                _languageService.tr('biometric_open_settings'),
                style: TextStyle(color: AppColors.primary),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _toggle() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      if (_isEnabled) {
        await SecureStorageService.setBiometricEnabled(false);
        try {
          if (Get.isRegistered<AppLockService>()) {
            await Get.find<AppLockService>().clearLock();
          }
        } catch (_) {}
        if (!mounted) return;
        setState(() => _isEnabled = false);
        return;
      }

      final bio = BiometricService.instance;
      final supported = await bio.isDeviceSupported();
      final enrolled = await bio.isEnrolled();
      if (!supported || !enrolled) {
        await SecureStorageService.setBiometricEnabled(false);
        if (mounted) {
          await _showNotEnrolledDialog();
          setState(() => _isEnabled = false);
        }
        return;
      }

      final ok = await bio.authenticate(
        reason: _languageService.tr('biometric_auth_reason_enable'),
      );
      if (!ok) {
        await SecureStorageService.setBiometricEnabled(false);
        if (!mounted) return;
        setState(() => _isEnabled = false);
        return;
      }

      try {
        if (Get.isRegistered<AppLockService>()) {
          Get.find<AppLockService>().markJustAuthenticated();
        }
      } catch (_) {}

      await SecureStorageService.setBiometricEnabled(true);
      if (!mounted) return;
      setState(() => _isEnabled = true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 11.h),
      child: Row(
        children: [
          Container(
            width: 34.w,
            height: 34.w,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Icon(
                Icons.fingerprint_rounded,
                size: 18.sp,
                color: AppColors.primary,
              ),
            ),
          ),
          SizedBox(width: 14.w),
          Expanded(
            child: Text(
              _languageService.tr('biometric_login'),
              style: TextStyle(
                fontFamily: 'Roboto',
                fontSize: 14.sp,
                fontWeight: FontWeight.w400,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          AbsorbPointer(
            absorbing: _isBusy,
            child: GestureDetector(
              onTap: _toggle,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 44.w,
                height: 24.h,
                decoration: BoxDecoration(
                  color: _isEnabled
                      ? AppColors.primary
                      : AppColors.icongrey.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20.r),
                ),
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 200),
                  alignment: _isEnabled
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  curve: Curves.easeOut,
                  child: Container(
                    padding: EdgeInsets.all(2.w),
                    margin: EdgeInsets.symmetric(horizontal: 4.w),
                    width: 16.w,
                    height: 16.w,
                    decoration: BoxDecoration(
                      color: AppColors.whiteColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.border.withValues(alpha: 0.1),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class VerifyAccountCard extends StatelessWidget {
  final String title;
  final String subTitle;
  final String percentage;

  VerifyAccountCard({
    super.key,
    required this.title,
    required this.subTitle,
    required this.percentage,
  });

  final languageService = Get.find<LanguageService>();
  final MoreController moreController = Get.find<MoreController>();

  int _calculateCompletion(StageCompletion? stage) {
    // print('_calculateCompletion - stage: $stage');
    if (stage == null) {
      // print('_calculateCompletion - stage is null, returning 0');
      return 0;
    }

    // print('_calculateCompletion - mobileVerified: ${stage.mobileVerified}');
    // print('_calculateCompletion - emailVerified: ${stage.emailVerified}');
    // print('_calculateCompletion - personalDetails: ${stage.personalDetails}');
    // print('_calculateCompletion - identityVerified: ${stage.identityVerified}');
    // print('_calculateCompletion - addressProofVerified: ${stage.addressProofVerified}',);

    int completion = 0;

    if (stage.mobileVerified == true) {
      completion += 20;
    }

    if (stage.emailVerified == true) {
      completion += 20;
    }

    // Step 3: Check personal details - if personalDetails is true
    if (stage.personalDetails == true) {
      completion += 20;
      //print('Step 3 - Personal Details: +20% = $completion%');
    } else {
      //print('Step 3 - Personal Details Not Complete: $completion%');
    }

    // Step 4: Check identity verification - if identityVerified is true
    if (stage.identityVerified == true) {
      completion += 20;
      //print('Step 4 - Identity Verified: +20% = $completion%');
    } else {
      //print('Step 4 - Identity Not Verified: $completion%');
    }

    // Step 5: Check address proof verification - if addressProofVerified is true
    if (stage.addressProofVerified == true) {
      completion += 20;
      //print('Step 5 - Address Proof Verified: +20% = $completion%');
    } else {
      //print('Step 5 - Address Proof Not Verified: $completion%');
    }

    //print('FINAL COMPLETION: $completion%');
    return completion;
  }

  @override
  Widget build(BuildContext context) {
    return GetBuilder<MoreController>(
      builder: (controller) {
        final model = controller.dashboardModel.value;
        final stage = model?.data?.stageCompletion;
        final completion = _calculateCompletion(stage);

        //print('COMPLETION----- $completion');
        //print('Model data: ${model?.data}');
        //print('Stage completion: $stage');
        return Card(
          elevation: 0,
          color: AppColors.primary.withOpacity(0.1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: InkWell(
            onTap: () async {
              final model = controller.dashboardModel.value;
              final stage = model?.data?.stageCompletion;
              // Open the KYC wizard and refresh data when returning
              await Get.toNamed(AppPages.COMPLIANCE_WIZARD, arguments: stage);
              // Refresh data when returning from KYC screens
              controller.loadMoreScreenData();
            },
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top row with title + arrow
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(title, style: AppTextStyles.headingblack),
                      ),
                      Icon(
                        Icons.arrow_forward_ios,
                        color: AppColors.textPrimary,
                        size: 16,
                      ),
                    ],
                  ),

                  // const SizedBox(height: 6),

                  // Subtitle
                  Text(subTitle, style: AppTextStyles.labelOnChartPendingOrder),

                  const SizedBox(height: 8),

                  // Progress row with percentage
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "$completion% ${languageService.tr('completed')}",
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: completion / 100,
                          minHeight: 3,
                          backgroundColor: AppColors.border,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
