import 'dart:async';
import 'dart:convert';

import 'package:carrocare_flutter/core/constants/app_urls.dart';
import 'package:carrocare_flutter/core/di/injection.dart';
import 'package:carrocare_flutter/core/network/api_client.dart';
import 'package:carrocare_flutter/core/theme/app_colors.dart';
import 'package:carrocare_flutter/core/theme/app_decorations.dart';
import 'package:carrocare_flutter/core/theme/app_typography.dart';
import 'package:carrocare_flutter/core/utils/profile_gate.dart';
import 'package:carrocare_flutter/core/utils/session_debug.dart';
import 'package:carrocare_flutter/core/widgets/app_bottom_nav.dart';
import 'package:carrocare_flutter/core/widgets/carro_care_app_bar.dart';
import 'package:carrocare_flutter/core/widgets/home_shell.dart';
import 'package:carrocare_flutter/features/checkout/data/local/cart_local_storage.dart';
import 'package:carrocare_flutter/features/door_step/presentation/pages/door_step_service_page.dart';
import 'package:carrocare_flutter/features/door_step/presentation/pages/on_demand_tracking_page.dart';
import 'package:carrocare_flutter/features/internal_wash/presentation/widgets/internal_wash_overlays.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final PageController _sliderController = PageController();
  Timer? _bannerTimer;
  int _currentBannerIndex = 0;
  int _bottomIndex = 1;
  String _username = '';
  int _cartCount = 0;
  bool _showInternalWashOverlay = false;
  final CartLocalStorage _cartStorage = CartLocalStorage();
  Map<String, dynamic>? _activeBooking;

  final List<String> _banners = <String>[
    'assets/images/slide_1.jpg',
    'assets/images/slide_2.jpg',
    'assets/images/slide_3.jpg',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadUserName();
    _loadCartCount();
    _checkActiveBooking();
    _startAutoBannerScroll();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkActiveBooking();
      _loadCartCount();
    }
  }

  Future<void> _checkActiveBooking() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final customerId = prefs.getString('customer_id') ?? '';
      if (customerId.isEmpty) return;

      final res = await sl<ApiClient>().dio.get<dynamic>(
        '${AppUrls.apiHost}/api/customer/on-demand/active',
        queryParameters: {'customer_id': customerId},
      );
      if (!mounted) return;
      dynamic data = res.data;
      if (data is String) {
        try {
          data = jsonDecode(data);
        } catch (_) {}
      }
      if (data is Map && data['has_active_booking'] == true && data['booking'] != null) {
        setState(() {
          _activeBooking = Map<String, dynamic>.from(data['booking'] as Map);
        });
      } else {
        setState(() {
          _activeBooking = null;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadCartCount() async {
    _cartCount = await _cartStorage.count();
    if (mounted) setState(() {});
  }

  void _startAutoBannerScroll() {
    _bannerTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || !_sliderController.hasClients || _banners.isEmpty) {
        return;
      }
      final int nextPage = (_currentBannerIndex + 1) % _banners.length;
      _sliderController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    });
  }

  Future<void> _loadUserName() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => _username = prefs.getString('username') ?? '');
    await SessionDebug.logCustomerId(tag: 'HomePage');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bannerTimer?.cancel();
    _sliderController.dispose();
    super.dispose();
  }

  Future<void> _onServiceTap(String id) async {
    if (id == 'apartment_service') {
      await ProfileGate.prefsSetLoadFromMain();
      if (!mounted) return;
      context.push('/apartment-service');
    } else if (id == 'doorstep_service') {
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const DoorStepServicePage(),
        ),
      );
      _checkActiveBooking();
    } else if (id == 'on_demand_history') {
      await context.push('/on-demand-history');
      _checkActiveBooking();
    } else if (id == 'daily_car_wash') {
      if (!await ProfileGate.ensureApartmentProfile(context)) return;
      if (!mounted) return;
      context.push('/daily-car-wash');
    } else if (id == 'bike_wash') {
      if (!await ProfileGate.ensureApartmentProfile(context)) return;
      if (!mounted) return;
      context.push('/bike-wash');
    } else if (id == 'car_disinfection') {
      if (!await ProfileGate.ensureApartmentProfile(context)) return;
      if (!mounted) return;
      context.push('/disinfection');
    } else if (id == 'extra_interior') {
      if (!await ProfileGate.ensureApartmentProfile(context)) return;
      if (!mounted) return;
      context.push('/extra-interior');
    } else if (id == 'wax_polish') {
      if (!await ProfileGate.ensureApartmentProfile(context)) return;
      if (!mounted) return;
      context.push('/wax-polish');
    } else if (id == 'my_vehicles') {
      context.push('/my-vehicles');
    }
  }

  @override
  Widget build(BuildContext context) {
    final greeting = _username.isEmpty ? 'Welcome' : 'Hi $_username';

    return HomeShell(
      appBar: CarroCareAppBar(
        title: greeting,
        subtitle: 'Your car care companion',
        leading: CarroCareAppBarLeading.menu,
        onLeadingTap: () => context.go('/main-profile'),
        transparent: true,
        showBorder: false,
        actions: <Widget>[
          CarroCareCartAction(
            count: _cartCount,
            onTap: () async {
              await context.push('/cart');
              await _loadCartCount();
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _PromoBanner(
              banners: _banners,
              controller: _sliderController,
              currentIndex: _currentBannerIndex,
              onPageChanged: (i) => setState(() => _currentBannerIndex = i),
            ),
            _buildActiveBookingBanner(),
            const SizedBox(height: 16),
            _QuickAccessRow(
              onOrdersTap: () => context.push('/my-orders'),
              onVehiclesTap: () => context.push('/my-vehicles'),
            ),
            const SizedBox(height: 20),
            const _SectionTitle(title: 'Subscription Services'),
            const SizedBox(height: 12),
            _TwoColCards(
              cards: <_ServiceCardData>[
                _ServiceCardData(
                  id: 'daily_car_wash',
                  title: 'Daily Wash',
                  imageAsset: 'assets/images/iosdailycardwash.png',
                ),
                
                _ServiceCardData(
                  id: 'bike_wash',
                  title: 'Bike Wash',
                  imageAsset: 'assets/images/iosbikewash.png',
                ),
              ],
              onTap: _onServiceTap,
            ),
            const SizedBox(height: 16),
            const _SectionTitle(title: 'On Demand Services'),
            const SizedBox(height: 10),
            _TwoColCards(
              cards: <_ServiceCardData>[
                _ServiceCardData(
                  id: 'doorstep_service',
                  title: 'Door Step Service',
                  imageAsset: 'assets/images/doorstep_service.png',
                ),
                _ServiceCardData(
                  id: 'on_demand_history',
                  title: 'On-Demand History',
                  imageAsset: 'assets/images/on_demand_history.png',
                ),
              ],
              onTap: _onServiceTap,
            ),
            const SizedBox(height: 16),
            const _SectionTitle(title: 'Quick Services'),
            const SizedBox(height: 12),
            _ThreeColCards(
              cards: <_ServiceCardData>[
                _ServiceCardData(
                  id: 'wax_polish',
                  title: 'Wax Polish',
                  imageAsset: 'assets/images/ioscarrocare.png',
                ),
                _ServiceCardData(
                  id: 'extra_interior',
                  title: 'Extra Interior',
                  imageAsset: 'assets/images/ioswaxpolish.png',
                ),
                _ServiceCardData(
                  id: 'my_vehicles',
                  title: 'My Vehicles',
                  imageAsset: 'assets/images/iosextrainerior.png',
                ),
              ],
              onTap: _onServiceTap,
            ),
          ],
        ),
      ),
      overlay: _showInternalWashOverlay
          ? InternalWashEntryOverlay(
              onClose: () => setState(() => _showInternalWashOverlay = false),
            )
          : null,
      bottomNavigationBar: AppBottomNav(
        currentIndex: _bottomIndex,
        onTap: (index) {
          if (index == 0) {
            context.push('/my-orders');
            return;
          }
          if (index == 1) {
            setState(() {
              _bottomIndex = 1;
              _showInternalWashOverlay = true;
            });
            return;
          }
          if (index == 2) {
            context.push('/customer-wash-schedule');
            return;
          }
          setState(() => _bottomIndex = index);
        },
        items: const <AppBottomNavItem>[
          AppBottomNavItem(
            iconAsset: 'assets/images/orders.png',
            label: 'Orders',
          ),
          AppBottomNavItem(
            iconAsset: 'assets/images/internal.png',
            label: 'Internal Car Wash',
          ),
          AppBottomNavItem(
            icon: Icons.local_car_wash_outlined,
            label: 'Wash Details',
          ),
        ],
      ),
    );
  }

  Widget _buildActiveBookingBanner() {
    if (_activeBooking == null) return const SizedBox.shrink();

    final status = _activeBooking!['booking_status']?.toString() ?? 'searching';
    final serviceTitle = _activeBooking!['service_title']?.toString() ?? 'Doorstep Wash';
    final startOtp = _activeBooking!['start_otp']?.toString();
    final partner = _activeBooking!['partner'] as Map<String, dynamic>?;
    final partnerName = partner?['name']?.toString();
    final totalAmount = (_activeBooking!['total_amount'] as num?)?.toDouble() ?? 0.0;
    final paymentStatus = _activeBooking!['payment_status']?.toString().toLowerCase() ?? 'pending';
    final paymentMode = _activeBooking!['payment_mode']?.toString().toLowerCase() ?? 'online';
    final isPendingPayment = _activeBooking!['is_payment_pending'] == true ||
        (status == 'completed' && paymentStatus == 'pending' && paymentMode == 'online');

    String statusText;
    Color statusBg;
    Color statusColor;
    IconData iconData;

    if (isPendingPayment) {
      statusText = '⚠️ Payment Due: ₹${totalAmount.toStringAsFixed(0)}';
      statusBg = const Color(0xFFFFF7ED);
      statusColor = const Color(0xFFC2410C);
      iconData = Icons.payment_rounded;
    } else {
      switch (status) {
        case 'searching':
          statusText = 'Waiting for apartment partner...';
          statusBg = const Color(0xFFFEF3C7);
          statusColor = const Color(0xFFB45309);
          iconData = Icons.apartment_rounded;
          break;
        case 'assigned':
        case 'on_the_way':
          statusText = partnerName != null ? '$partnerName is en route' : 'Partner en route';
          statusBg = const Color(0xFFDCFCE7);
          statusColor = const Color(0xFF15803D);
          iconData = Icons.directions_car_filled_rounded;
          break;
        case 'arrived':
          statusText = 'Arrived! Share OTP';
          statusBg = const Color(0xFFDCFCE7);
          statusColor = const Color(0xFF15803D);
          iconData = Icons.pin_drop_rounded;
          break;
        case 'in_progress':
          statusText = 'Service in Progress 🚗✨';
          statusBg = const Color(0xFFE0E7FF);
          statusColor = const Color(0xFF4338CA);
          iconData = Icons.local_car_wash_rounded;
          break;
        default:
          statusText = 'Active Service';
          statusBg = AppColors.primaryTint;
          statusColor = AppColors.primary;
          iconData = Icons.car_repair_rounded;
      }
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPendingPayment ? const Color(0xFFF97316) : AppColors.primary.withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: isPendingPayment
                ? const Color(0xFFF97316).withValues(alpha: 0.12)
                : AppColors.primary.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            await context.push(
              '/on-demand-tracking',
              extra: OnDemandTrackingArgs(
                bookingId: _activeBooking!['booking_id'].toString(),
                orderId: _activeBooking!['order_id'].toString(),
                serviceTitle: serviceTitle,
                totalAmount: totalAmount,
              ),
            );
            _checkActiveBooking();
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: isPendingPayment ? const Color(0xFFFFEDD5) : AppColors.primaryTint,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        iconData,
                        color: isPendingPayment ? const Color(0xFFEA580C) : AppColors.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isPendingPayment ? 'PAYMENT DUE' : 'ACTIVE ON-DEMAND SERVICE',
                            style: AppTypography.quicksand(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: isPendingPayment ? const Color(0xFFEA580C) : AppColors.primary,
                            ),
                          ),
                          Text(
                            serviceTitle,
                            style: AppTypography.quicksand(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.grey900,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: AppColors.grey400),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: statusBg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            statusText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: statusColor),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (!isPendingPayment && startOtp != null && startOtp.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFF59E0B)),
                        ),
                        child: Text(
                          'OTP: $startOtp',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFFB45309)),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      isPendingPayment ? 'Pay Now →' : 'Track →',
                      style: AppTypography.quicksand(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isPendingPayment ? const Color(0xFFEA580C) : AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PromoBanner extends StatelessWidget {
  const _PromoBanner({
    required this.banners,
    required this.controller,
    required this.currentIndex,
    required this.onPageChanged,
  });

  final List<String> banners;
  final PageController controller;
  final int currentIndex;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        height: 180,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppDecorations.bannerRadius),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: AppColors.shadowLight,
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppDecorations.bannerRadius),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              PageView.builder(
                controller: controller,
                itemCount: banners.length,
                onPageChanged: onPageChanged,
                itemBuilder: (_, i) => Image.asset(
                  banners[i],
                  fit: BoxFit.cover,
                  width: double.infinity,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 12,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List<Widget>.generate(
                    banners.length,
                    (index) => AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: currentIndex == index ? 18 : 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: currentIndex == index
                            ? AppColors.primary
                            : AppColors.grey300,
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

class _QuickAccessRow extends StatelessWidget {
  const _QuickAccessRow({
    required this.onOrdersTap,
    required this.onVehiclesTap,
  });

  final VoidCallback onOrdersTap;
  final VoidCallback onVehiclesTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: _MyOrdersQuickPill(onTap: onOrdersTap),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _MyVehiclesQuickPill(onTap: onVehiclesTap),
          ),
        ],
      ),
    );
  }
}

class _MyOrdersQuickPill extends StatelessWidget {
  const _MyOrdersQuickPill({required this.onTap});

  static const double _pillHeight = 48;
  static const double _iconSlotSize = 34;
  static const double _iconRenderSize = 62;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _QuickAccessCard(
      height: _pillHeight,
      onTap: onTap,
      child: Row(
        children: <Widget>[
          SizedBox(
            width: _iconSlotSize,
            height: _iconSlotSize,
            child: ClipRect(
              child: OverflowBox(
                maxWidth: _iconRenderSize,
                maxHeight: _iconRenderSize,
                alignment: Alignment.center,
                child: ColorFiltered(
                  colorFilter: const ColorFilter.mode(
                    AppColors.primary,
                    BlendMode.srcIn,
                  ),
                  child: Image.asset(
                    'assets/images/orders.png',
                    width: _iconRenderSize,
                    height: _iconRenderSize,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.delivery_dining_outlined,
                      color: AppColors.primary,
                      size: _iconRenderSize,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'My Orders',
              style: AppTypography.quicksand(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.grey800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MyVehiclesQuickPill extends StatelessWidget {
  const _MyVehiclesQuickPill({required this.onTap});

  static const double _pillHeight = 48;
  static const double _iconSlotSize = 30;
  static const double _iconRenderSize = 40;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _QuickAccessCard(
      height: _pillHeight,
      onTap: onTap,
      child: Row(
        children: <Widget>[
          SizedBox(
            width: _iconSlotSize,
            height: _iconSlotSize,
            child: ClipRect(
              child: OverflowBox(
                maxWidth: _iconRenderSize,
                maxHeight: _iconRenderSize,
                alignment: Alignment.center,
                child: ColorFiltered(
                  colorFilter: const ColorFilter.mode(
                    AppColors.primary,
                    BlendMode.srcIn,
                  ),
                  child: Image.asset(
                    'assets/images/iosvechile.png',
                    width: _iconRenderSize,
                    height: _iconRenderSize,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.directions_car_outlined,
                      color: AppColors.primary,
                      size: _iconRenderSize,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'My Vehicles',
              style: AppTypography.quicksand(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.grey800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAccessCard extends StatelessWidget {
  const _QuickAccessCard({
    required this.height,
    required this.onTap,
    required this.child,
  });

  final double height;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: AppDecorations.softCardShadow,
      ),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.grey200),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Text(
        title,
        style: AppTypography.quicksand(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.primary,
        ),
      ),
    );
  }
}

class _DesignMatchedCard extends StatelessWidget {
  const _DesignMatchedCard({
    required this.title,
    required this.imageAsset,
    required this.onTap,
  });

  final String title;
  final String imageAsset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: AppDecorations.softCardShadow,
            ),
            child: Material(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.grey200),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Image.asset(
                      imageAsset,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Icon(
                        Icons.local_car_wash_outlined,
                        size: 40,
                        color: AppColors.primary.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          title,
          textAlign: TextAlign.center,
          style: AppTypography.quicksand(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.grey800,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _TwoColCards extends StatelessWidget {
  const _TwoColCards({
    required this.cards,
    required this.onTap,
  });

  static const int _gridColumns = 3;
  static const EdgeInsets _cellPadding = EdgeInsets.symmetric(horizontal: 6);
  static const double _pairGap = 20;

  final List<_ServiceCardData> cards;
  final Future<void> Function(String id) onTap;

  Widget _buildCard(_ServiceCardData card) {
    return Padding(
      padding: _cellPadding,
      child: _DesignMatchedCard(
        title: card.title,
        imageAsset: card.imageAsset,
        onTap: () => onTap(card.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double cardWidth = constraints.maxWidth / _gridColumns;

          if (cards.length == 2) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: cardWidth,
                  child: _buildCard(cards[0]),
                ),
                const SizedBox(width: _pairGap),
                SizedBox(
                  width: cardWidth,
                  child: _buildCard(cards[1]),
                ),
              ],
            );
          }

          final List<_ServiceCardData?> slots = List<_ServiceCardData?>.from(
            cards,
          );
          while (slots.length < _gridColumns) {
            slots.add(null);
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: slots
                .take(_gridColumns)
                .map(
                  (card) => SizedBox(
                    width: cardWidth,
                    child: card == null
                        ? const SizedBox.shrink()
                        : _buildCard(card),
                  ),
                )
                .toList(),
          );
        },
      ),
    );
  }
}

class _ThreeColCards extends StatelessWidget {
  const _ThreeColCards({
    required this.cards,
    required this.onTap,
  });

  static const EdgeInsets _cellPadding = EdgeInsets.symmetric(horizontal: 6);

  final List<_ServiceCardData> cards;
  final Future<void> Function(String id) onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: cards
            .map(
              (card) => Expanded(
                child: Padding(
                  padding: _cellPadding,
                  child: _DesignMatchedCard(
                    title: card.title,
                    imageAsset: card.imageAsset,
                    onTap: () => onTap(card.id),
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _ServiceCardData {
  const _ServiceCardData({
    required this.id,
    required this.title,
    required this.imageAsset,
  });

  final String id;
  final String title;
  final String imageAsset;
}
