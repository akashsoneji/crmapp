// lib/presentation/screens/instruments_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:crm_app/constants/color.dart';
import 'package:crm_app/constants/text_styles.dart';

import 'package:crm_app/controllers/instruments_controller.dart';
import 'package:crm_app/controllers/trading_controller.dart'; // ✅ ADD: For floating P&L
import 'package:crm_app/controllers/ib_controller.dart';

import 'package:crm_app/models/socket_response.dart';
import 'package:crm_app/services/language_service.dart';
import 'package:crm_app/utils/precision_helper.dart';
import 'package:crm_app/utils/svg_color_helper.dart';
import '../../widgets/account_header_widget.dart';
import '../../widgets/banner_carousel.dart';
import '../../widgets/common_loading_widget.dart';
import 'chart_screen.dart';
import 'search_instruments_screen.dart';
import 'package:crm_app/services/symbol_selection_service.dart';
import 'package:crm_app/services/market_watch_v2_service.dart';

class InstrumentsScreen extends StatefulWidget {
  final Function(String)? onNavigateToChart;
  final Function(int)? onNavigateToTab; // Bottom navigation index (0..4)

  const InstrumentsScreen({
    super.key,
    this.onNavigateToChart,
    this.onNavigateToTab,
  });

  @override
  State<InstrumentsScreen> createState() => _InstrumentsScreenState();
}

class _InstrumentsScreenState extends State<InstrumentsScreen>
    with AutomaticKeepAliveClientMixin {
  final InstrumentsController _controller = Get.put(InstrumentsController());
  final List<String> _sortOptions = ['Default', 'Symbol A-Z', 'Symbol Z-A'];
  static const Map<String, String> _sortOptionKeys = {
    'Default': 'ibm_default',
    'Symbol A-Z': 'instruments_screen_symbol_a_z',
    'Symbol Z-A': 'instruments_screen_symbol_z_a',
  };
  final LanguageService languageService = Get.find<LanguageService>();
  final SymbolSelectionService _symbolSelectionService =
      Get.find<SymbolSelectionService>();
  late final IBController _ibController = Get.isRegistered<IBController>()
      ? Get.find<IBController>()
      : Get.put(IBController());

  late final Future<Widget> _swipeDeleteIconFuture;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _controller.markInitialScreenOpening();
    _swipeDeleteIconFuture = SvgColorHelper.loadSvgWithColor(
      assetPath: 'assets/svg/delete.svg',
      targetColor: AppColors.onColoredBackground,
      colorToReplace: '#000000',
    );
    _listenToPriceUpdates();
    // Explicit `marketwatchv2` WS: this tab opens the session (auth + subscribe when favorites exist).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureMarketWatchV2ForTab();
      _ibController.getBanners(showLoading: false);
    });

    // NOTE: Unified legacy market-watch WS lifecycle is still managed by AccountController.
  }

  /// Opens `ws/marketwatchv2` from this tab.
  ///
  /// First tab entry must hydrate the favorite instrument rows before subscribing
  /// prices. If we only subscribe ticks here, the list stays empty until the first
  /// tick and the UI can briefly show the empty/no-data container. Hydrating via
  /// the controller keeps the loader visible and then shows data directly.
  Future<void> _ensureMarketWatchV2ForTab() async {
    final ic = _controller;
    final deadline = DateTime.now().add(const Duration(milliseconds: 400));
    while (ic.isLoadingFavorites.value && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }

    try {
      await ic.startMarketWatchV2Only();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin

    // NOTE: WebSocket initialization is handled centrally by AccountController.setActiveMT5Account()
    // DO NOT call ensureWebSocketInitialized() here - it causes redundant refreshes on every build

    return Scaffold(
      backgroundColor: AppColors.tradeBackgroundCenterColor,
      // drawer: const GlobalDrawer(),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Obx(() {
              if (_ibController.banners.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: EdgeInsets.fromLTRB(12.w, 8.h, 12.w, 0),
                child: BannerCarousel(banners: _ibController.banners),
              );
            }),
            _buildSearchAndFilters(),
            Expanded(
              child: Obx(() {
                final controller = _controller;
                final showInitialLoader =
                    controller.isLoadingFavorites.value ||
                    controller.isHydratingInstrumentCatalog.value ||
                    (!controller.hasAttemptedInitialLoad.value &&
                        controller.allInstruments.isEmpty);
      // On lifecycle resume/reconnect, keep the existing list visible. Only
      // show the full loader for first load / genuinely empty state.
      if (showInitialLoader) {
                  return Center(
                    child: CommonLoadingWidget(
                      message: TranslationUtils.tr('instruments_loading'),
                      size: 50.0,
                      color: AppColors.primary,
                    ),
                  );
                }
                // Build list content (reactive - updates automatically when instruments list changes)
                if (controller.instruments.isEmpty) {
                  return _buildNoData();
                }
                return _buildInstrumentsList(controller.instruments);
              }),
            ),
            // _buildMarketWatchV2DecodedPanel(),
          ],
        ),
      ),
    );
  }

  /// `marketwatchv2` WebSocket — outgoing JSON requests + incoming decoded frames.
  Widget _buildMarketWatchV2DecodedPanel() {
    if (!Get.isRegistered<MarketWatchV2Service>()) {
      return const SizedBox.shrink();
    }
    final svc = Get.find<MarketWatchV2Service>();
    return Obx(() {
      final text = svc.decodedLog.value;
      return SizedBox(
        height: 160.h,
        child: Material(
          color: AppColors.border.withValues(alpha: 0.06),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.max,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(8.w, 6.h, 8.w, 2.h),
                child: Text(
                  TranslationUtils.tr('instruments_screen_marketwatchv2_request_response'),
                  style: AppTextStyles.subheading.copyWith(
                    fontSize: 10.sp,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textGrey,
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(8.w, 0, 8.w, 6.h),
                  child: SelectableText(
                    text.isEmpty
                        ? TranslationUtils.tr('instruments_screen_no_traffic_yet_waiting_for_auth')
                        : text,
                    style: AppTextStyles.subheading.copyWith(
                      fontSize: 9.sp,
                      height: 1.25,
                      color: AppColors.textGrey,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  Widget _buildHeader() {
    // ✅ Get floating P&L from trading controller
    final tradingController = Get.find<TradingController>();

    return Obx(() {
      final double? floatingProfit = tradingController.accountInfo?.profit;

      return AccountHeaderWidget(
        onMenuTap: widget.onNavigateToTab != null
            ? () => widget.onNavigateToTab!(4)
            : null,
        onSearchTap: () {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder:
                (context) => Container(
                  height: MediaQuery.of(context).size.height * 0.9,
                  decoration: BoxDecoration(
                    color: AppColors.tradeBackgroundCenterColor,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(20.r),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(20.r),
                    ),
                    child: SearchInstrumentsScreen(
                      onNavigateToChart: widget.onNavigateToChart,
                    ),
                  ),
                ),
          );
        },
        floatingProfit: floatingProfit, // ✅ ADD: Show floating P&L
      );
    });
  }

  Widget _buildSearchAndFilters() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: Column(
        children: [
          SizedBox(height: 10.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                languageService.tr("watchlist_title"),
                style: AppTextStyles.heading.copyWith(
                  fontSize: 20.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(width: 12.w),
              _buildSortDropdown(),
            ],
          ),
          SizedBox(height: 10.h),
          // Row(children: [Expanded(child: _buildFilterButtons())]),
          // SizedBox(height: 16.h),
        ],
      ),
    );
  }

  Widget _buildFilterButtons() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Obx(() {
        // Use dynamic filters from controller (based on WebSocket categories)
        // Remove 'All' tab - only show Favorites and category filters
        final filters = [
          'Favorites',
          ..._controller.availableFilters.where(
            (f) => f != 'All' && f != 'Favorites',
          ),
        ];

        return Row(
          children:
              filters.map((filter) {
                final isSelected = filter == _controller.currentFilter.value;
                // Show favorites count for Favorites filter
                final displayText =
                    filter == 'Favorites'
                        ? TranslationUtils.trArgs(
                          'instruments_screen_favorites_count',
                          {'count': '${_controller.favoritesCount}'},
                        )
                        : filter;
                return Padding(
                  padding: EdgeInsets.only(right: 8.w),
                  child: GestureDetector(
                    onTap: () {
                      _controller.filterInstruments(filter);
                    },
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 16.w,
                        vertical: 8.h,
                      ),
                      decoration: BoxDecoration(
                        color:
                            isSelected
                                ? AppColors.selectedChipBackground
                                : AppColors.tradeBackgroundCenterColor,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color:
                              isSelected
                                  ? AppColors.primary
                                  : AppColors.primary,
                        ),
                      ),
                      child: Text(
                        displayText,
                        style: AppTextStyles.input.copyWith(
                          fontSize: 13.sp,
                          height: 22 / 15,
                          color:
                              isSelected
                                  ? AppColors.selectedChipForeground
                                  : AppColors.primary,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
        );
      }),
    );
  }

  Widget _buildSortDropdown() {
    return GestureDetector(
      onTap: () {
        _showSortBottomSheet();
      },
      child: Obx(() {
        return Container(
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                TranslationUtils.trArgs('instruments_screen_by', {'current_sort': TranslationUtils.tr(_sortOptionKeys[_controller.currentSort.value] ?? _controller.currentSort.value)}),
                style: AppTextStyles.input.copyWith(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w400,
                  height: 22 / 15,
                  color: AppColors.textPrimary,
                ),
              ),
              SizedBox(width: 4.w),
              Icon(
                Icons.keyboard_arrow_down,
                size: 16.h,
                color: AppColors.primary,
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildInstrumentsList(List<ListElement> instruments) {
    final currentTime = DateFormat('HH:mm:ss').format(DateTime.now());

    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        _controller.notifyUserScrollActivity();
        return false;
      },
      child: ReorderableListView.builder(
        // Reorderable properties
        onReorderStart: (index) {
          HapticFeedback.heavyImpact();
        },
        onReorder: (oldIndex, newIndex) {
          _controller.reorderInstruments(oldIndex, newIndex);
        },
        buildDefaultDragHandles: true,
        proxyDecorator: (child, index, animation) {
          return AnimatedBuilder(
            animation: animation,
            builder: (context, child) {
              final double animValue = Curves.easeInOut.transform(
                animation.value,
              );
              final double scale = 1.0 + (0.05 * animValue);
              final double elevation = 8.0 * animValue;

              return Transform.scale(
                scale: scale,
                child: Material(
                  elevation: elevation,
                  color: AppColors.tradeBackgroundCenterColor,
                  shadowColor: AppColors.border.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(8.r),
                  child: child,
                ),
              );
            },
            child: child,
          );
        },
        // ListView properties
        cacheExtent: 250,
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.only(
          bottom: 77.h + MediaQuery.of(context).padding.bottom,
        ),
        itemCount: instruments.length,
        itemBuilder: (context, index) {
          final instrument = instruments[index];
          return _buildInstrumentItem(instrument, currentTime, index);
        },
      ),
    );
  }

  Widget _buildInstrumentItem(
    ListElement instrument,
    String currentTime,
    int index,
  ) {
    final itemContent = RepaintBoundary(
      child: GestureDetector(
        onTap: () {
          _navigateToChartWithSymbol(instrument.symbol);
        },
        child: Container(
          padding: EdgeInsets.only(
            left: 12.w,
            right: 8.w,
            top: 8.h,
            bottom: 8.h,
          ),
          decoration: BoxDecoration(
            color: AppColors.tradeBackgroundCenterColor,
            border: Border(
              bottom: BorderSide(
                color: AppColors.border.withOpacity(0.3),
                width: 0.5,
              ),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              // Drag Handle
              Icon(
                Icons.drag_indicator,
                size: 20.h,
                color: AppColors.textGrey.withOpacity(0.4),
              ),
              SizedBox(width: 4.w),
              Expanded(
                flex: 5,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 45.w,
                      alignment: Alignment.centerLeft,
                      child: _buildFlagIcon(instrument.symbol),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _removeSymbolSuffix(instrument.symbol),
                            style: AppTextStyles.input.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 14.sp,
                              height: 1.2,
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            currentTime,
                            style: AppTextStyles.subheading.copyWith(
                              fontSize: 10.sp,
                              color: AppColors.textGrey,
                              height: 1.1,
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SvgPicture.asset(
                                'assets/svg/spread.svg',
                                width: 10.w,
                                height: 10.h,
                                color: AppColors.textGrey,
                              ),
                              SizedBox(width: 2.w),
                              Flexible(
                                child: Obx(() {
                                  final spreadDiff =
                                      _controller
                                          .priceRx(instrument.symbol)
                                          .value
                                          .spreadDiff;
                                  return Text(
                                    _formatSpreadDiff(spreadDiff),
                                    style: AppTextStyles.subheading.copyWith(
                                      fontSize: 10.sp,
                                      color: AppColors.textGrey,
                                      height: 1.1,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  );
                                }),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 3,
                child: _BidPriceColumn(
                  symbol: instrument.symbol,
                  controller: _controller,
                  dayLow: instrument.dayLow,
                  digits: instrument.digits,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                flex: 3,
                child: _AskPriceColumn(
                  symbol: instrument.symbol,
                  controller: _controller,
                  dayHigh: instrument.dayHigh,
                  digits: instrument.digits,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // Only allow swipe to remove if we are in Favorites mode
    if (_controller.currentFilter.value == 'Favorites') {
      return Dismissible(
        key: ValueKey('fav_${instrument.symbol}'),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: EdgeInsets.symmetric(horizontal: 20.w),
          color: AppColors.error.withValues(alpha: 0.8),
          child: _buildSwipeDeleteIcon(),
        ),
        onDismissed: (direction) {
          // Remove from local list immediately to satisfy Dismissible requirements
          _controller.instruments.removeAt(index);
          // Then handle the persistent removal
          _controller.removeFromFavorites(instrument.symbol);
        },
        child: itemContent,
      );
    }

    return Container(
      key: ValueKey('item_${instrument.symbol}'),
      child: itemContent,
    );
  }

  void _navigateToChartWithSymbol(String symbol) {
    _symbolSelectionService.setSymbol(symbol);

    // Set the selected symbol for the chart screen
    ChartScreen.setSelectedSymbol(symbol);

    // Navigate to chart screen
    if (widget.onNavigateToChart != null) {
      widget.onNavigateToChart!(symbol);
    }
  }

  /// Swipe-delete affordance — uses [assets/svg/delete.svg] tinted white.
  Widget _buildSwipeDeleteIcon() {
    return FutureBuilder<Widget>(
      future: _swipeDeleteIconFuture,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return SizedBox(width: 28.w, height: 28.h, child: snapshot.data);
        }
        return SizedBox(width: 28.w, height: 28.h);
      },
    );
  }

  // Listen to price updates from instruments controller
  void _listenToPriceUpdates() {
    // Real-time updates: InstrumentsController + unified market-watch WS.
  }

  // NOTE: _listenToAccountChanges() was removed
  // WebSocket account-switching is handled centrally by AccountController
  // Screen should only display data reactively via Obx(), not manage WebSocket lifecycle

  Widget _buildNoData() {
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // SvgPicture.asset('assets/svg/no_imge_icon.svg'),
            FutureBuilder<Widget>(
              future: SvgColorHelper.loadSvgWithColor(
                assetPath: 'assets/svg/no_imge_icon.svg',
                targetColor: AppColors.primary,
                colorToReplace: '#5F259E', // Replace this color in the SVG
                height: 100.h,
                width: 100.w,
              ),
              builder: (context, snapshot) {
                if (snapshot.hasData) return snapshot.data!;
                return SizedBox(height: 100.h, width: 100.w);
              },
            ),
            SizedBox(height: 24.h),
            Obx(() {
              final isFavoritesFilter =
                  _controller.currentFilter.value == 'Favorites';
              return Text(
                isFavoritesFilter
                    ? languageService.tr("no_favorites_added")
                    : languageService.tr("common_no_data"),
                style: AppTextStyles.heading.copyWith(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w400,
                  color: AppColors.textPrimary,
                ),
                textAlign: TextAlign.center,
              );
            }),
            Obx(() {
              final isFavoritesFilter =
                  _controller.currentFilter.value == 'Favorites';
              return Text(
                isFavoritesFilter
                    ? languageService.tr("tap_circle_icon_to_add_instruments")
                    : languageService.tr("common_no_data_description"),
                style: AppTextStyles.subheading.copyWith(
                  color: AppColors.textPrimary,
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w400,
                ),
                textAlign: TextAlign.center,
              );
            }),
            SizedBox(height: 32.h),
          ],
        ),
      ),
    );
  }

  void _showSortBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.backgroundLight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(40.r)),
      ),
      builder: (context) {
        return Container(
          padding: EdgeInsets.symmetric(vertical: 20.w),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: AppColors.sheetHandle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              SizedBox(height: 16.h),
              Text(
                TranslationUtils.tr('instruments_screen_sort_by'),
                style: AppTextStyles.heading.copyWith(
                  fontSize: 18.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 16.h),
              Obx(() {
                return Column(
                  children: [
                    ..._sortOptions.map((option) {
                      return Column(
                        children: [
                          ListTile(
                            title: Row(
                              children: [
                                Container(
                                  width: 24.w,
                                  height: 24.h,
                                  margin: EdgeInsets.all(8.sp),
                                  padding: EdgeInsets.all(2.sp),
                                  child: _getSortIcon(option),
                                ),
                                Text(
                                  TranslationUtils.tr(
                                    _sortOptionKeys[option] ?? option,
                                  ),
                                  style: AppTextStyles.input,
                                ),
                              ],
                            ),
                            trailing:
                                option == _controller.currentSort.value
                                    ? Icon(
                                      Icons.check,
                                      color: AppColors.primary,
                                    )
                                    : null,
                            onTap: () {
                              _controller.sortInstruments(option);
                              Navigator.pop(context);
                            },
                          ),
                          Divider(color: AppColors.border, height: 1.h),
                        ],
                      );
                    }).toList(),
                  ],
                );
              }),
              SizedBox(height: MediaQuery.of(context).padding.bottom + 0.1),
            ],
          ),
        );
      },
    );
  }

  Widget _getSortIcon(String option) {
    switch (option) {
      case 'Default':
        return Icon(Icons.view_list, size: 20.h, color: AppColors.textGrey);
      case 'Symbol A-Z':
        return Icon(Icons.sort_by_alpha, size: 20.h, color: AppColors.textGrey);
      case 'Symbol Z-A':
        return Icon(Icons.sort_by_alpha, size: 20.h, color: AppColors.textGrey);
      default:
        return Icon(Icons.sort, size: 20.h, color: AppColors.textGrey);
    }
  }

  // Helper method to remove symbol suffixes (.c, .r, etc.)
  // Handles both cases: symbols WITH suffix (EURUSD.c) and WITHOUT suffix (EURUSD)
  // Returns cleaned symbol for display purposes only
  String _removeSymbolSuffix(String symbol) {
    // If symbol has suffix (contains '.'), remove it
    // If symbol has no suffix, return as-is
    if (symbol.contains('.')) {
      return symbol.substring(0, symbol.lastIndexOf('.'));
    }
    return symbol; // No suffix, return original
  }

  String _formatSpreadDiff(double spreadDiff) {
    // Convert to string and remove leading zeros and decimal point
    String formatted = spreadDiff.toString();

    // Remove leading zeros and decimal point
    // For example: 0.00003 -> 3, 0.03 -> 3, 0.0012 -> 12
    if (formatted.contains('.')) {
      // Split by decimal point
      List<String> parts = formatted.split('.');
      String integerPart = parts[0];
      String decimalPart = parts[1];

      // If integer part is 0, remove it and leading zeros from decimal part
      if (integerPart == '0') {
        // Remove leading zeros from decimal part
        String trimmedDecimal = decimalPart.replaceFirst(RegExp(r'^0+'), '');
        return trimmedDecimal.isEmpty ? '0' : trimmedDecimal;
      } else {
        // If integer part is not 0, return it
        return integerPart;
      }
    }

    return formatted;
  }

  /// Get the flag SVG path based on the instrument symbol
  /// Extracts currency code from symbol (e.g., EURUSD -> EUR)
  /// Returns path like 'assets/svg/flags/eur.svg'
  String _getFlagPath(String symbol) {
    // Remove suffix if present (e.g., EURUSD.c -> EURUSD)
    String cleanSymbol =
        symbol.contains('.')
            ? symbol.substring(0, symbol.lastIndexOf('.'))
            : symbol;

    // Extract first currency code (typically first 3 characters)
    // For pairs like EURUSD, GBPUSD, etc.
    return 'assets/svg/flags/${cleanSymbol.toLowerCase()}.svg';
  }

  /// Build flag icon widget - Direct rendering for max performance
  Widget _buildFlagIcon(String symbol) {
    final flagPath = _getFlagPath(symbol);

    // Direct rendering without async checks
    // This eliminates the "freezing" caused by file I/O on the UI thread
    return Container(
      width: 40.w,
      height: 40.h,
      decoration: BoxDecoration(
        color: AppColors.primary.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: Padding(
        padding: EdgeInsets.all(4.w),
        child: SvgPicture.asset(
          flagPath,
          width: 32.w,
          height: 32.h,
          fit: BoxFit.cover,
          // If asset is missing, it will just log a warning but won't crash/freeze
          placeholderBuilder: (context) => _buildFallbackFlag(),
        ),
      ),
    );
  }

  // Helper for fallback flag (used by placeholderBuilder)
  Widget _buildFallbackFlag() {
    return Container(
      width: 40.w,
      height: 40.h,
      decoration: BoxDecoration(
        color: AppColors.primary.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: Icon(Icons.flag, color: AppColors.primary, size: 20.w),
    );
  }

  @override
  void dispose() {
    super.dispose();
  }
}

// ✅ PERFORMANCE: Separate widget for Bid price column
// Isolates repaints to only this column when bid price updates
class _BidPriceColumn extends StatelessWidget {
  final String symbol;
  final InstrumentsController controller;
  final double? dayLow;
  final int digits;

  const _BidPriceColumn({
    required this.symbol,
    required this.controller,
    required this.dayLow,
    required this.digits,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        // ✅ PERFORMANCE FIX: Use Obx to observe only the bid price for this symbol
        // This ensures only the price text updates, not the entire widget
        Obx(() {
          final bid = controller.priceRx(symbol).value.bid;
          return RichText(
            text: TextSpan(
              children: _buildPriceTextSpans(bid, AppColors.error, digits),
            ),
          );
        }),
        // ✅ FIX: Make L: reactive - observe dayLow from reactive price store
        // This fixes the issue where L: only appears after switching tabs
        // because the widget wasn't rebuilding when WebSocket updated dayLow/dayHigh
        Obx(() {
          final dayLow = controller.priceRx(symbol).value.dayLow;
          return dayLow > 0
              ? Padding(
                padding: EdgeInsets.only(top: 1.h),
                child: RichText(
                  textAlign: TextAlign.right,
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: 'L: ',
                        style: AppTextStyles.subheading.copyWith(
                          fontSize: 9.sp,
                          color: AppColors.textGrey,
                          height: 1.0,
                        ),
                      ),
                      TextSpan(
                        text: PrecisionHelper.formatPrice(
                          dayLow,
                          decimals: digits,
                        ),
                        style: AppTextStyles.subheading.copyWith(
                          fontSize: 9.sp,
                          color: AppColors.textGrey,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
              )
              : const SizedBox.shrink();
        }),
      ],
    );
  }

  List<InlineSpan> _buildPriceTextSpans(
    dynamic price,
    Color color,
    int digits,
  ) {
    String priceStr = PrecisionHelper.formatPrice(price, decimals: digits);

    if (priceStr.length < 3) {
      return [
        TextSpan(
          text: priceStr,
          style: TextStyle(fontSize: 14.sp, color: color),
        ),
      ];
    }

    String lastDigit = priceStr.substring(priceStr.length - 1);
    String bigPart = "";
    String prefix = "";

    if (priceStr.length >= 3) {
      bigPart = priceStr.substring(priceStr.length - 3, priceStr.length - 1);
      prefix = priceStr.substring(0, priceStr.length - 3);
    } else {
      prefix = priceStr.substring(0, priceStr.length - 1);
    }

    return [
      TextSpan(
        text: prefix,
        style: TextStyle(
          fontSize: 14.sp,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
      TextSpan(
        text: bigPart,
        style: TextStyle(
          fontSize: 20.sp,
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
      WidgetSpan(
        alignment: PlaceholderAlignment.top,
        child: Transform.translate(
          offset: const Offset(0, -11),
          child: Text(
            lastDigit,
            style: TextStyle(
              fontSize: 10.sp,
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    ];
  }
}

// ✅ PERFORMANCE: Separate widget for Ask price column
// Isolates repaints to only this column when ask price updates
class _AskPriceColumn extends StatelessWidget {
  final String symbol;
  final InstrumentsController controller;
  final double? dayHigh;
  final int digits;

  const _AskPriceColumn({
    required this.symbol,
    required this.controller,
    required this.dayHigh,
    required this.digits,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: 10.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ✅ PERFORMANCE FIX: Use Obx to observe only the ask price for this symbol
          // This ensures only the price text updates, not the entire widget
          Obx(() {
            final ask = controller.priceRx(symbol).value.ask;
            return RichText(
              text: TextSpan(
                children: _buildPriceTextSpans(ask, AppColors.green, digits),
              ),
            );
          }),
          // ✅ FIX: Make H: reactive - observe dayHigh from reactive price store
          // This fixes the issue where H: only appears after switching tabs
          // because the widget wasn't rebuilding when WebSocket updated dayHigh/dayLow
          Obx(() {
            final dayHigh = controller.priceRx(symbol).value.dayHigh;
            return dayHigh > 0
                ? Padding(
                  padding: EdgeInsets.only(top: 1.h),
                  child: RichText(
                    textAlign: TextAlign.left,
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: 'H: ',
                          style: AppTextStyles.subheading.copyWith(
                            fontSize: 9.sp,
                            color: AppColors.textGrey,
                            height: 1.0,
                          ),
                        ),
                        TextSpan(
                          text: PrecisionHelper.formatPrice(
                            dayHigh,
                            decimals: digits,
                          ),
                          style: AppTextStyles.subheading.copyWith(
                            fontSize: 9.sp,
                            color: AppColors.textGrey,
                            height: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                : const SizedBox.shrink();
          }),
        ],
      ),
    );
  }

  List<InlineSpan> _buildPriceTextSpans(
    dynamic price,
    Color color,
    int digits,
  ) {
    String priceStr = PrecisionHelper.formatPrice(price, decimals: digits);

    if (priceStr.length < 3) {
      return [
        TextSpan(
          text: priceStr,
          style: TextStyle(fontSize: 14.sp, color: color),
        ),
      ];
    }

    String lastDigit = priceStr.substring(priceStr.length - 1);
    String bigPart = "";
    String prefix = "";

    if (priceStr.length >= 3) {
      bigPart = priceStr.substring(priceStr.length - 3, priceStr.length - 1);
      prefix = priceStr.substring(0, priceStr.length - 3);
    } else {
      prefix = priceStr.substring(0, priceStr.length - 1);
    }

    return [
      TextSpan(
        text: prefix,
        style: TextStyle(
          fontSize: 14.sp,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
      TextSpan(
        text: bigPart,
        style: TextStyle(
          fontSize: 20.sp,
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
      WidgetSpan(
        alignment: PlaceholderAlignment.top,
        child: Transform.translate(
          offset: const Offset(0, -11),
          child: Text(
            lastDigit,
            style: TextStyle(
              fontSize: 10.sp,
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    ];
  }
}
