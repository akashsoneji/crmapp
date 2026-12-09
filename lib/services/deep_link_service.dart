import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:play_install_referrer/play_install_referrer.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:crm_app/constants/api_const.dart';
import 'package:crm_app/controllers/tenax_broker_selection_controller.dart';
import 'package:crm_app/flavor_config.dart';
import 'package:crm_app/models/tenax_broker_model.dart';
import 'package:crm_app/routes/app_pages.dart';
import 'package:crm_app/services/api_service.dart';
import 'package:crm_app/services/secure_storage_service.dart';
import 'package:crm_app/services/tenax_broker_service.dart';

import 'package:crm_app/services/language_service.dart';

/// Broker and referral code carried by a Tenax invite link.
class DeepLinkIntent {
  const DeepLinkIntent({
    required this.brokerSlug,
    this.referralCode,
    this.source = sourceLink,
    this.clickId,
    this.isIbm = false,
    this.utm = const {},
    this.landingUrl,
  });

  /// `referral_source` values sent with registration and attribution.
  static const String sourceLink = 'link';
  static const String sourcePlayReferrer = 'play_referrer';
  static const String sourceServerMatch = 'server_match';

  final String brokerSlug;
  final String? referralCode;
  final String source;
  final String? clickId;

  /// New partner programme (IB Manager) code, sent as `ibm_link_code`;
  /// otherwise an old partner / employee / branch code (`ib_affiliate_refcode`).
  final bool isIbm;

  /// `utm_*` values from the link.
  final Map<String, String> utm;

  /// The full link that opened the app, sent as `landing_url`.
  final String? landingUrl;

  /// Query keys of a new partner code, in priority order.
  static const List<String> ibmCodeKeys = [
    'ref',
    'ibm_link_code',
    'ibm_ref_code',
  ];

  /// Query keys of an old partner / employee / branch code, in priority order.
  static const List<String> legacyCodeKeys = [
    'refcode',
    'sponsorcode',
    'ib_affiliate_refcode',
    'br',
    'invite',
  ];

  static const List<String> utmKeys = [
    'utm_source',
    'utm_medium',
    'utm_campaign',
    'utm_content',
    'utm_term',
  ];

  static final RegExp _validCode = RegExp(r'^[A-Za-z0-9._-]{1,64}$');

  Map<String, dynamic> toJson() => {
    'broker_slug': brokerSlug,
    'ref': ?referralCode,
    'is_ibm': isIbm,
    'source': source,
    'click_id': ?clickId,
    if (utm.isNotEmpty) 'utm': utm,
    'landing_url': ?landingUrl,
  };

  /// Builds an intent from `broker` / `broker_slug`, a referral code key,
  /// `click_id` and `utm_*` keys, as used by invite links, the Play install
  /// referrer and the deferred-link match API. A stored `source` wins over
  /// [source]; a stored `is_ibm` wins over the key the code came from.
  static DeepLinkIntent? fromParams(
    Map<String, dynamic> params, {
    String source = sourceLink,
    String? landingUrl,
  }) {
    final slug = _clean(params['broker_slug'] ?? params['broker']);
    if (slug == null) return null;
    final clickId = _clean(params['click_id']);
    final ibmCode = _firstValid(params, ibmCodeKeys);
    final code = ibmCode ?? _firstValid(params, legacyCodeKeys);
    final storedUtm = params['utm'];
    return DeepLinkIntent(
      brokerSlug: slug,
      referralCode: code,
      source: _clean(params['source']) ?? source,
      clickId: clickId != null && clickId.length <= 64 ? clickId : null,
      isIbm: params['is_ibm'] is bool
          ? params['is_ibm'] as bool
          : ibmCode != null,
      utm: {
        for (final key in utmKeys)
          if (_clean(storedUtm is Map ? storedUtm[key] : params[key])
              case final value?)
            key: value,
      },
      landingUrl: landingUrl ?? _clean(params['landing_url']),
    );
  }

  /// Keeps the saved code and UTM when [newer] (same broker) has none, as the
  /// web does. The landing link follows the code that will be sent.
  DeepLinkIntent mergedOnto(DeepLinkIntent? older) {
    if (older == null || older.brokerSlug != brokerSlug) return this;
    final keepCode = referralCode == null;
    return DeepLinkIntent(
      brokerSlug: brokerSlug,
      referralCode: keepCode ? older.referralCode : referralCode,
      source: keepCode ? older.source : source,
      clickId: keepCode ? older.clickId : clickId,
      isIbm: keepCode ? older.isIbm : isIbm,
      utm: utm.isEmpty ? older.utm : utm,
      landingUrl: keepCode ? (older.landingUrl ?? landingUrl) : landingUrl,
    );
  }

  static String? _firstValid(Map<String, dynamic> params, List<String> keys) {
    for (final key in keys) {
      final value = _clean(params[key]);
      if (value != null && _validCode.hasMatch(value)) return value;
    }
    return null;
  }

  static String? _clean(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }
}

/// Handles `https://app.tenaxcode.com/invite/<broker_slug>?ref=<code>` and
/// `tenax://invite/<broker_slug>?ref=<code>` for the multi-broker Tenax build.
class DeepLinkService {
  DeepLinkService._();

  static final DeepLinkService instance = DeepLinkService._();

  static const String _webHost = 'app.tenaxcode.com';
  static const String _customScheme = 'tenax';
  static const String _invitePath = 'invite';
  static const String _deferredMatchUrl =
      'https://broker.tenaxcode.com/api/mobile/deferred-link/match';
  static const Duration _timeout = Duration(seconds: 10);

  static const String _pendingReferralKey = 'deep_link_pending_referral';
  static const String _installReferralCheckedKey =
      'deep_link_install_referral_checked';
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSubscription;

  /// `uriLinkStream` also replays the link that launched the app; that one is
  /// already handled at startup, so its first emission is skipped.
  String? _launchLinkToSkip;

  static DeepLinkIntent? parse(Uri uri) {
    final List<String> segments;
    if (uri.scheme == 'https' && uri.host == _webHost) {
      segments = uri.pathSegments;
    } else if (uri.scheme == _customScheme) {
      segments = [uri.host, ...uri.pathSegments];
    } else {
      return null;
    }

    if (segments.length < 2 || segments.first != _invitePath) return null;
    return DeepLinkIntent.fromParams({
      ...uri.queryParameters,
      'broker_slug': segments[1],
    }, landingUrl: uri.toString());
  }

  /// Single-broker sign-up links on the broker's own host: `/register`,
  /// `/referral`, `/user/invite/<code>`, and `/` only with `?sponsorcode=`.
  static DeepLinkIntent? parseSignUpLink(Uri uri) {
    if (uri.scheme != 'https' || uri.host != _webHost) return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final query = uri.queryParameters;
    String? pathCode;
    switch (segments) {
      case ['register'] || ['referral']:
        break;
      case ['user', 'invite', final code]:
        pathCode = code;
      case [] when (query['sponsorcode']?.trim() ?? '').isNotEmpty:
        break;
      default:
        return null;
    }
    return DeepLinkIntent.fromParams({
      'invite': ?pathCode,
      ...query,
      'broker_slug': uri.host,
    }, landingUrl: uri.toString());
  }

  /// TenaxNew is a single broker on [_webHost].
  static bool get _signUpLinksEnabled =>
      FlavorConfig.isTenaxNew() && !FlavorConfig.isMultiBrokerEnabled;

  bool _openSignUpAfterStartup = false;

  /// True once when a sign-up link launched the app for a logged-out user.
  bool takeStartupSignUp() {
    final open = _openSignUpAfterStartup;
    _openSignUpAfterStartup = false;
    return open;
  }

  Future<void> _resolveStartupSignUpLink({required bool isLoggedIn}) async {
    try {
      final initialUri = await _appLinks.getInitialLink();
      if (initialUri == null) return;
      debugPrint('DeepLinkService: launch link received: $initialUri');
      _launchLinkToSkip = initialUri.toString();
      final intent = parseSignUpLink(initialUri);
      if (intent == null || isLoggedIn) return;
      await savePendingReferral(intent);
      _openSignUpAfterStartup = true;
    } catch (e) {
      debugPrint('DeepLinkService: initial link error: $e');
    }
  }

  Future<void> _handleLiveSignUpLink(Uri uri) async {
    final intent = parseSignUpLink(uri);
    if (intent == null || await SecureStorageService.isUserLoggedIn()) return;
    await savePendingReferral(intent);
    if (Get.currentRoute == AppPages.CREATE_ACCOUNT) {
      // Reopen so the form picks up the new code.
      await Get.offNamed(AppPages.CREATE_ACCOUNT, preventDuplicates: false);
    } else {
      await Get.toNamed(AppPages.CREATE_ACCOUNT);
    }
  }

  /// Returns the invite that launched the app or, on the first launch after
  /// install, the deferred invite. Either one is saved as the pending referral.
  Future<DeepLinkIntent?> resolveStartupIntent({
    required bool isLoggedIn,
  }) async {
    if (_signUpLinksEnabled) {
      await _resolveStartupSignUpLink(isLoggedIn: isLoggedIn);
      return null;
    }
    if (!FlavorConfig.isMultiBrokerEnabled) return null;

    DeepLinkIntent? intent;
    try {
      final initialUri = await _appLinks.getInitialLink();
      if (initialUri != null) {
        debugPrint('DeepLinkService: launch link received: $initialUri');
        _launchLinkToSkip = initialUri.toString();
        intent = parse(initialUri);
      }
    } catch (e) {
      debugPrint('DeepLinkService: initial link error: $e');
    }

    final installIntent = await _resolveInstallReferralOnce(
      isLoggedIn: isLoggedIn,
    );
    intent ??= installIntent;

    if (intent != null) await savePendingReferral(intent);
    return intent;
  }

  void listenForLiveLinks() {
    final signUpOnly = _signUpLinksEnabled;
    if (!(signUpOnly || FlavorConfig.isMultiBrokerEnabled) ||
        _linkSubscription != null) {
      return;
    }
    _linkSubscription = _appLinks.uriLinkStream.listen(
      (uri) async {
        final link = uri.toString();
        debugPrint('DeepLinkService: live link received: $link');
        if (link == _launchLinkToSkip) {
          _launchLinkToSkip = null;
          return;
        }
        if (signUpOnly) return _handleLiveSignUpLink(uri);
        final intent = parse(uri);
        if (intent == null) return;
        await savePendingReferral(intent);
        final isLoggedIn = await SecureStorageService.isUserLoggedIn();
        await openBrokerFromInvite(intent, isLoggedIn: isLoggedIn);
      },
      onError: (Object e) =>
          debugPrint('DeepLinkService: link stream error: $e'),
    );
  }

  /// The last link wins; a link without a code or UTM keeps the saved ones.
  Future<void> savePendingReferral(DeepLinkIntent intent) async {
    final merged = intent.mergedOnto(await getPendingReferral());
    await _storage.write(
      key: _pendingReferralKey,
      value: jsonEncode(merged.toJson()),
    );
    debugPrint(
      'DeepLinkService: referral saved broker=${merged.brokerSlug} '
      'ref=${merged.referralCode} ibm=${merged.isIbm}',
    );
  }

  Future<DeepLinkIntent?> getPendingReferral() async {
    final raw = await _storage.read(key: _pendingReferralKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic>
          ? DeepLinkIntent.fromParams(decoded)
          : null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> getPendingReferralCode() async =>
      (await getPendingReferral())?.referralCode;

  Future<void> clearPendingReferral() =>
      _storage.delete(key: _pendingReferralKey);

  /// Referral, UTM and landing link fields for both register steps. The
  /// invite's partner code goes as `ibm_link_code`; any other code (old
  /// partner, employee, branch, or one the user typed) as
  /// `ib_affiliate_refcode`.
  static Map<String, String> registrationFieldsFor(
    DeepLinkIntent? intent,
    String enteredCode,
  ) {
    final code = enteredCode.trim();
    final fromLink = intent != null && intent.referralCode == code;
    return {
      if (code.isNotEmpty)
        (fromLink && intent.isIbm ? 'ibm_link_code' : 'ib_affiliate_refcode'):
            code,
      if (fromLink) 'referral_source': intent.source,
      if (fromLink) 'referral_click_id': ?intent.clickId,
      ...?intent?.utm,
      'landing_url': ?intent?.landingUrl,
    };
  }

  final Set<String> _trackedVisits = {};

  /// Counts the invite visit for the partner once per app run, on the
  /// invite's broker (call it once the API points there). Failures are
  /// ignored so sign-up is never blocked.
  Future<void> trackVisit(DeepLinkIntent intent) async {
    final code = intent.referralCode;
    if (code == null ||
        !_trackedVisits.add('${intent.brokerSlug}|${intent.isIbm}|$code')) {
      return;
    }
    try {
      if (intent.isIbm) {
        await ApiService.get(endpoint: ApiConstants.ibmLinkVisit(code));
      } else {
        await ApiService.post(
          endpoint: ApiConstants.trackSponsorVisit,
          data: {'sponsorcode': code},
        );
      }
    } catch (e) {
      debugPrint('DeepLinkService: visit tracking failed: $e');
    }
  }

  /// Tells the broker the account was just registered on which invite click
  /// it came from (`POST deeplink/attribution`). Runs after registration, when
  /// the API points at that broker. Failures are ignored.
  Future<void> reportAttribution() async {
    final intent = await getPendingReferral();
    final code = intent?.referralCode;
    final clickId = intent?.clickId;
    if (intent == null || code == null || clickId == null) return;
    try {
      await ApiService.post(
        endpoint: ApiConstants.deepLinkAttribution,
        data: {
          'brand': intent.brokerSlug,
          'click_id': clickId,
          'code': code,
          'source': intent.source,
        },
      );
    } catch (e) {
      debugPrint('DeepLinkService: attribution report failed: $e');
    }
  }

  /// Selects the invite's broker through the normal broker-selection flow.
  /// Returns true when it navigated away from the current screen.
  Future<bool> openBrokerFromInvite(
    DeepLinkIntent intent, {
    required bool isLoggedIn,
  }) async {
    if (!FlavorConfig.isMultiBrokerEnabled) return false;
    try {
      final current = await SecureStorageService.getTenaxBrokerSelection();
      final currentSlug = (current?['selected_slug'] ?? '').toString();
      // Same broker: the normal flow continues and the referral stays pending.
      if (currentSlug == intent.brokerSlug) return false;

      if (isLoggedIn && !await _confirmBrokerSwitch()) return false;

      final broker = await _findBroker(intent.brokerSlug);
      if (broker == null) return false;

      Map<String, dynamic> routeArguments = const {};
      if (isLoggedIn) {
        // Same arguments as MoreScreen._openBrokerSelection, so the Home button
        // on the login / register screens can restore the current session.
        final snapshot = await SecureStorageService.snapshotCurrentSession();
        routeArguments = {
          'cameFromLoggedInSession': true,
          'pendingBroker': true,
          'forceAuth': true,
          'preserveBroker': false,
          'shadowAuthToken': snapshot?.token,
          'shadowWsToken': snapshot?.wsToken,
          'shadowUserDataJson': snapshot?.userJson,
        };
      }

      final controller = Get.isRegistered<TenaxBrokerSelectionController>()
          ? Get.find<TenaxBrokerSelectionController>()
          : Get.put(TenaxBrokerSelectionController());
      await controller.selectBroker(broker, routeArguments: routeArguments);
      return true;
    } catch (e) {
      debugPrint('DeepLinkService: unable to open invite broker: $e');
      return false;
    }
  }

  Future<DeepLinkIntent?> _resolveInstallReferralOnce({
    required bool isLoggedIn,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_installReferralCheckedKey) ?? false) return null;
    // Marked before the lookup so a slow or failing lookup is never retried
    // on a later launch and applied to an unrelated session.
    await prefs.setBool(_installReferralCheckedKey, true);

    // SharedPreferences is wiped on uninstall but the iOS Keychain is not, so
    // drop any referral left over from a previous install.
    await clearPendingReferral();

    if (isLoggedIn) return null;
    try {
      if (Platform.isAndroid) return await _readPlayInstallReferrer();
      if (Platform.isIOS) return await _matchDeferredLink();
    } catch (e) {
      debugPrint('DeepLinkService: install referral lookup failed: $e');
    }
    return null;
  }

  /// The store link carries `referrer=broker%3D<slug>%26ref%3D<code>`.
  Future<DeepLinkIntent?> _readPlayInstallReferrer() async {
    final details = await PlayInstallReferrer.installReferrer;
    final referrer = details.installReferrer;
    debugPrint('DeepLinkService: play install referrer: $referrer');
    if (referrer == null || referrer.isEmpty) return null;
    return DeepLinkIntent.fromParams(
      Uri.splitQueryString(referrer),
      source: DeepLinkIntent.sourcePlayReferrer,
    );
  }

  /// The App Store passes nothing to the app, so the backend matches this
  /// device against the invite click it logged before the store redirect.
  Future<DeepLinkIntent?> _matchDeferredLink() async {
    final views = PlatformDispatcher.instance.views;
    final logicalSize = views.isEmpty
        ? Size.zero
        : views.first.physicalSize / views.first.devicePixelRatio;

    final response = await http
        .post(
          Uri.parse(_deferredMatchUrl),
          headers: const {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'platform': 'ios',
            'os_version': Platform.operatingSystemVersion,
            'locale': PlatformDispatcher.instance.locale.toLanguageTag(),
            'timezone_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
            'screen_width': logicalSize.width.round(),
            'screen_height': logicalSize.height.round(),
          }),
        )
        .timeout(_timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    final body = jsonDecode(response.body);
    if (body is! Map<String, dynamic> || body['status'] != true) return null;
    final data = body['data'];
    return data is Map<String, dynamic>
        ? DeepLinkIntent.fromParams(
            data,
            source: DeepLinkIntent.sourceServerMatch,
          )
        : null;
  }

  Future<TenaxBrokerModel?> _findBroker(String slug) async {
    final service = TenaxBrokerService();
    final brokers = await service.fetchBrokers(search: slug);
    for (final broker in brokers) {
      if (broker.slug == slug) return broker;
    }

    // The list search matches names, so fall back to the broker's own config.
    final config = await service.fetchBrokerConfigBySlug(slug);
    return TenaxBrokerModel.fromJson({
      ...config,
      'slug': slug,
      'name': config['brandName'] ?? config['name'] ?? slug,
    });
  }

  Future<bool> _confirmBrokerSwitch() async {
    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: Text(TranslationUtils.tr('deep_link_service_switch_broker')),
        content: const Text(
          'This invite link is for a different broker. Switch now? You can '
          'return to your current account with the Home button.',
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: Text(TranslationUtils.tr('ticket_cancel')),
          ),
          TextButton(
            onPressed: () => Get.back(result: true),
            child: Text(TranslationUtils.tr('deep_link_service_switch')),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }
}
