import 'dart:async';
import 'dart:convert';
import 'package:carrocare_flutter/core/constants/app_urls.dart';
import 'package:carrocare_flutter/core/di/injection.dart';
import 'package:carrocare_flutter/core/network/api_client.dart';
import 'package:carrocare_flutter/core/theme/app_colors.dart';
import 'package:carrocare_flutter/core/theme/app_typography.dart';
import 'package:carrocare_flutter/core/widgets/carro_care_scaffold.dart';
import 'package:carrocare_flutter/features/checkout/domain/repositories/checkout_repository.dart';
import 'package:carrocare_flutter/features/checkout/presentation/services/razorpay_checkout_service.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class OnDemandTrackingArgs {
  const OnDemandTrackingArgs({
    required this.bookingId,
    required this.orderId,
    required this.serviceTitle,
    this.totalAmount = 0.0,
  });

  final String bookingId;
  final String orderId;
  final String serviceTitle;
  final double totalAmount;
}

class OnDemandTrackingPage extends StatefulWidget {
  const OnDemandTrackingPage({super.key, required this.args});
  static const routeName = '/on-demand-tracking';

  final OnDemandTrackingArgs args;

  @override
  State<OnDemandTrackingPage> createState() => _OnDemandTrackingPageState();
}

class _OnDemandTrackingPageState extends State<OnDemandTrackingPage> {
  final ApiClient _apiClient = sl<ApiClient>();
  Map<String, dynamic>? _bookingData;
  bool _isLoading = true;
  String? _error;
  int _selectedRating = 5;
  final _reviewController = TextEditingController();
  bool _feedbackSubmitted = false;
  final RazorpayCheckoutService _razorpay = RazorpayCheckoutService();
  bool _isPaying = false;
  bool _hasShownCompletedPaymentModal = false;

  @override
  void initState() {
    super.initState();
    _fetchStatus();
  }

  @override
  void dispose() {
    _reviewController.dispose();
    _razorpay.dispose();
    super.dispose();
  }

  Future<void> _fetchStatus() async {
    try {
      final response = await _apiClient.dio.get<dynamic>(
        '${AppUrls.apiHost}/api/customer/on-demand/bookings/${widget.args.bookingId}/status',
      );
      Map<String, dynamic>? data;
      if (response.data is Map<String, dynamic>) {
        data = response.data as Map<String, dynamic>;
      } else if (response.data is Map) {
        data = Map<String, dynamic>.from(response.data as Map);
      } else if (response.data is String && (response.data as String).isNotEmpty) {
        try {
          final decoded = jsonDecode(response.data as String);
          if (decoded is Map<String, dynamic>) data = decoded;
          else if (decoded is Map) data = Map<String, dynamic>.from(decoded);
        } catch (_) {}
      }

      if (data != null && mounted) {
        setState(() {
          _bookingData = data;
          _isLoading = false;
          _error = null;
        });

        final status = data['booking_status']?.toString();
        final payment = data['payment'] as Map<String, dynamic>?;
        final paymentStatus = payment?['status']?.toString().toLowerCase();
        final paymentMode = payment?['mode']?.toString().toLowerCase();

        if (status == 'completed' &&
            paymentStatus != 'paid' &&
            paymentMode == 'online' &&
            !_hasShownCompletedPaymentModal) {
          _hasShownCompletedPaymentModal = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _showCompletedPaymentModal();
          });
        }
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Could not load tracking updates';
      });
    }
  }

  Future<void> _cancelBooking() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Request?'),
        content: const Text('Are you sure you want to cancel this on-demand service request?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Yes, Cancel', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _apiClient.dio.post<dynamic>(
          '${AppUrls.apiHost}/api/customer/on-demand/bookings/${widget.args.bookingId}/cancel',
          data: {'reason': 'Customer requested cancellation'},
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Booking cancelled successfully.')),
          );
          context.go('/home');
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to cancel request.')),
          );
        }
      }
    }
  }

  Future<void> _submitRating() async {
    try {
      await _apiClient.dio.post<dynamic>(
        '${AppUrls.apiHost}/api/customer/on-demand/bookings/${widget.args.bookingId}/rate',
        data: {
          'rating': _selectedRating,
          'review': _reviewController.text.trim(),
        },
      );
      if (mounted) {
        setState(() => _feedbackSubmitted = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Thank you for rating your service! 🌟')),
        );
      }
    } catch (_) {}
  }

  void _showCompletedPaymentModal() {
    final payment = _bookingData?['payment'] as Map<String, dynamic>?;
    final rawTotal = payment?['total_amount'];
    final total = rawTotal is num
        ? rawTotal.toDouble()
        : (double.tryParse(rawTotal?.toString() ?? '') ?? widget.args.totalAmount);
    final partner = _bookingData?['partner'] as Map<String, dynamic>?;
    final partnerName = partner?['name']?.toString() ?? 'Partner';

    showModalBottomSheet<void>(
      context: context,
      isDismissible: true,
      enableDrag: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.grey300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: const BoxDecoration(
                          color: Color(0xFFDCFCE7),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Service Completed! 🚗✨',
                              style: AppTypography.quicksand(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppColors.grey900,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Serviced by $partnerName',
                              style: AppTypography.dmSans(fontSize: 13, color: AppColors.grey600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFDBA74)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.args.serviceTitle,
                              style: AppTypography.quicksand(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.grey900,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Doorstep Car Wash',
                              style: TextStyle(fontSize: 12, color: AppColors.grey600),
                            ),
                          ],
                        ),
                        Text(
                          '₹${total.toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFEA580C),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _isPaying
                        ? null
                        : () async {
                            Navigator.pop(ctx);
                            await _payOnlineNow();
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEA580C),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      'Pay ₹${total.toStringAsFixed(0)} Now via UPI / Card',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Colors.white),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _callPartner(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[\s-]'), '');
    final uri = Uri.parse('tel:$clean');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _payOnlineNow() async {
    if (_isPaying) return;
    setState(() => _isPaying = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final email = prefs.getString('email') ?? prefs.getString('useremail') ?? '';
      final mobile = prefs.getString('mobile') ?? prefs.getString('usermobile') ?? '';
      final customerId = prefs.getString('customer_id') ?? '';

      final repo = sl<CheckoutRepository>();
      final keys = await repo.getRazorpayKeys();

      final payment = _bookingData?['payment'] as Map<String, dynamic>?;
      final rawTotal = payment?['total_amount'];
      final total = rawTotal is num
          ? rawTotal.toDouble()
          : (double.tryParse(rawTotal?.toString() ?? '') ?? widget.args.totalAmount);
      final amountPaise = (total * 100).round();

      // Create Razorpay Order ID via backend to bind the order
      String? rzpOrderId;
      try {
        final orderRes = await _apiClient.dio.post<dynamic>(
          'save_order.php',
          data: <String, dynamic>{
            'action': 'create_orderid',
            'amount': total.toStringAsFixed(0),
            'customer_id': customerId,
            'checkout_source': 'on_demand',
          },
        );
        final orderData = orderRes.data is Map ? orderRes.data as Map : {};
        final rawId = orderData['rzp_order_id']?.toString() ?? '';
        if (rawId.isNotEmpty) {
          rzpOrderId = rawId;
        }
      } catch (_) {}

      final paymentId = await _razorpay.openAndWait(
        keyId: keys.keyId,
        amountPaise: amountPaise,
        description: widget.args.serviceTitle,
        email: email,
        contact: mobile,
        customerId: customerId,
        orderId: rzpOrderId,
        extraNotes: {
          'customer_id': customerId,
          'booking_id': widget.args.bookingId,
          'order_id': widget.args.orderId,
          'service_type': 'OnDemand',
        },
      );

      // Confirm payment with backend
      final payRes = await _apiClient.dio.post<dynamic>(
        '${AppUrls.apiHost}/api/customer/on-demand/bookings/${widget.args.bookingId}/pay',
        data: {
          'razorpay_payment_id': paymentId,
          if (rzpOrderId != null && rzpOrderId.isNotEmpty)
            'razorpay_order_id': rzpOrderId,
        },
      );

      if (mounted) {
        // Show the OTP generated by this payment right away on this screen.
        dynamic payData = payRes.data;
        if (payData is String && payData.isNotEmpty) {
          try {
            payData = jsonDecode(payData);
          } catch (_) {}
        }
        final otp = payData is Map ? payData['start_otp']?.toString() ?? '' : '';
        if (otp.isNotEmpty && _bookingData != null) {
          setState(() {
            _bookingData = <String, dynamic>{
              ..._bookingData!,
              'start_otp': otp,
              'payment': <String, dynamic>{...?payment, 'status': 'paid'},
            };
          });
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payment Successful! Thank you.'),
            backgroundColor: Color(0xFF10B981),
          ),
        );
        _fetchStatus();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Payment failed or cancelled: ${e.toString().replaceAll('Exception: ', '')}'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPaying = false);
    }
  }

  Widget _buildPaymentCard() {
    final payment = _bookingData?['payment'] as Map<String, dynamic>?;
    final mode = payment?['mode']?.toString().toLowerCase() ?? 'online';
    final paymentStatus = payment?['status']?.toString().toLowerCase() ?? 'pending';
    final rawTotal = payment?['total_amount'];
    final total = rawTotal is num
        ? rawTotal.toDouble()
        : (double.tryParse(rawTotal?.toString() ?? '') ?? widget.args.totalAmount);

    final isPaid = paymentStatus == 'paid';

    if (isPaid) {
      return Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF86EFAC)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Color(0xFFDCFCE7),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Payment Completed',
                    style: AppTypography.quicksand(fontSize: 15, fontWeight: FontWeight.w700, color: const Color(0xFF166534)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '₹${total.toStringAsFixed(0)} paid online securely via Razorpay',
                    style: AppTypography.dmSans(fontSize: 12, color: const Color(0xFF15803D)),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Online payment pending
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFDBA74)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  color: Color(0xFFFFEDD5),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.credit_card_rounded, color: Color(0xFFEA580C), size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Payment Pending',
                      style: AppTypography.quicksand(fontSize: 15, fontWeight: FontWeight.w700, color: const Color(0xFF9A3412)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Total Amount: ₹${total.toStringAsFixed(0)}',
                      style: AppTypography.dmSans(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFFC2410C)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _isPaying ? null : _payOnlineNow,
            icon: _isPaying
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.flash_on_rounded, size: 18, color: Colors.white),
            label: Text(
              _isPaying ? 'Processing...' : 'Pay ₹${total.toStringAsFixed(0)} Now (UPI / Card)',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEA580C),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _bookingData?['booking_status']?.toString() ?? 'searching';

    return CarroCareScaffold(
      title: 'Service Tracking',
      onBack: () => context.go('/home'),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _error != null && _bookingData == null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline_rounded, size: 48, color: Colors.red),
                      const SizedBox(height: 12),
                      Text(_error!, style: AppTypography.quicksand(fontSize: 16, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () {
                          setState(() => _isLoading = true);
                          _fetchStatus();
                        },
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                        child: const Text('Retry', style: TextStyle(color: Colors.white)),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _fetchStatus,
                  color: AppColors.primary,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(20),
                    children: [
                      if (status == 'searching')
                        _buildSearchingView()
                      else if (['assigned', 'on_the_way', 'arrived'].contains(status))
                        _buildAssignedTrackingView(status)
                      else if (status == 'in_progress')
                        _buildInProgressView()
                      else if (status == 'completed')
                        _buildCompletedView()
                      else if (status == 'expired')
                        _buildExpiredView()
                      else
                        _buildCancelledView(status),
                    ],
                  ),
                ),
    );
  }

  Widget _buildSearchingView() {
    final address = _bookingData?['service']?['address']?.toString() ?? '';

    return Column(
      children: [
        const SizedBox(height: 24),
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDF4),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFF86EFAC), width: 2),
          ),
          child: const Icon(
            Icons.assignment_turned_in_rounded,
            color: Color(0xFF16A34A),
            size: 44,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Your On-Demand Service Request is Recorded',
          textAlign: TextAlign.center,
          style: AppTypography.quicksand(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.grey900,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Our executive will connect shortly.',
          textAlign: TextAlign.center,
          style: AppTypography.dmSans(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF166534),
          ),
        ),
        const SizedBox(height: 24),

        // Service Summary Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.grey200),
            boxShadow: const [
              BoxShadow(
                color: Color(0x06000000),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      widget.args.serviceTitle,
                      style: AppTypography.quicksand(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.grey900,
                      ),
                    ),
                  ),
                  Text(
                    '₹${widget.args.totalAmount.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
              if (address.isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.location_on_outlined, size: 16, color: AppColors.grey500),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.dmSans(fontSize: 13, color: AppColors.grey600),
                      ),
                    ),
                  ],
                ),
              ],
              const Divider(height: 24),
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFF16A34A),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Request Sent • Waiting for a partner at your apartment',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF166534)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Zero upfront payment reassurance card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.grey200),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline, size: 18, color: AppColors.grey500),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'No payment is required right now. You will receive a notification once a partner is assigned to complete online payment.',
                  style: AppTypography.dmSans(fontSize: 12, color: AppColors.grey600, height: 1.35),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),

        // Manual Refresh Button & Cancel Button
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _fetchStatus,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Check Status'),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.grey300),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(width: 14),
            TextButton(
              onPressed: _cancelBooking,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.grey600,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
              child: const Text('Cancel Request'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAssignedTrackingView(String status) {
    final partner = _bookingData?['partner'] as Map<String, dynamic>?;
    final payment = _bookingData?['payment'] as Map<String, dynamic>?;
    final isPaid = payment?['status']?.toString().toLowerCase() == 'paid';
    final startOtp = _bookingData?['start_otp']?.toString() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top Success Pill
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF86EFAC)),
          ),
          child: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  status == 'arrived'
                      ? 'Partner has arrived at your location!'
                      : 'Partner assigned & heading your way!',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF166534), fontSize: 13),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Partner Profile Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.grey200),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AppColors.primaryTint,
                backgroundImage: partner?['profile_photo_url'] != null
                    ? NetworkImage(partner!['profile_photo_url'].toString())
                    : null,
                child: partner?['profile_photo_url'] == null
                    ? const Icon(Icons.person, color: AppColors.primary, size: 28)
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      partner?['name']?.toString() ?? 'CarroCare Partner',
                      style: AppTypography.quicksand(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.grey900),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.star_rounded, size: 16, color: Colors.amber),
                        Text(
                          ' ${partner?['rating'] ?? '4.9'} • Certified Partner',
                          style: AppTypography.dmSans(fontSize: 12, color: AppColors.grey600),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (partner?['phone'] != null)
                IconButton(
                  onPressed: () => _callPartner(partner!['phone'].toString()),
                  icon: const Icon(Icons.phone_in_talk_rounded, color: Color(0xFF10B981), size: 28),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (!isPaid) ...[
          _buildPaymentCard(),
          const SizedBox(height: 16),
          // Locked OTP Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.grey300),
            ),
            child: Column(
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.lock_rounded, color: Color(0xFF9CA3AF), size: 18),
                    SizedBox(width: 6),
                    Text(
                      'SECURITY START OTP (LOCKED)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF4B5563),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Your 4-digit Start OTP will be generated here after the online payment is complete.',
                  textAlign: TextAlign.center,
                  style: AppTypography.dmSans(fontSize: 12, color: AppColors.grey600),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (int i = 0; i < 4; i++)
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: 44,
                        height: 52,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.grey300),
                        ),
                        alignment: Alignment.center,
                        child: const Text('•', style: TextStyle(fontSize: 28, color: Color(0xFF9CA3AF))),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ] else ...[
          // Unlocked Golden OTP Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF59E0B)),
            ),
            child: Column(
              children: [
                Text(
                  'SECURITY START OTP',
                  style: AppTypography.quicksand(fontSize: 14, fontWeight: FontWeight.w700, color: const Color(0xFF92400E)),
                ),
                const SizedBox(height: 4),
                Text(
                  'Share this code with your partner upon arrival to start wash',
                  textAlign: TextAlign.center,
                  style: AppTypography.dmSans(fontSize: 12, color: const Color(0xFFB45309)),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final char in (startOtp.isNotEmpty ? startOtp : '••••').split(''))
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: 44,
                        height: 52,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFF59E0B), width: 1.5),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          char,
                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Color(0xFF92400E)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _buildPaymentCard(),
        ],
      ],
    );
  }

  Widget _buildInProgressView() {
    return Column(
      children: [
        const SizedBox(height: 20),
        const CircularProgressIndicator(color: Color(0xFF10B981)),
        const SizedBox(height: 20),
        Text('Service in Progress 🚗✨', style: AppTypography.quicksand(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.grey900)),
        const SizedBox(height: 8),
        Text(
          'Your vehicle is currently being serviced with pressurized wash and eco polish.',
          textAlign: TextAlign.center,
          style: AppTypography.dmSans(fontSize: 14, color: AppColors.grey600),
        ),
        const SizedBox(height: 16),
        _buildPaymentCard(),
      ],
    );
  }

  String _formatPhotoUrl(dynamic url) {
    final s = url?.toString() ?? '';
    if (s.isEmpty) return '';
    if (s.startsWith('http://') || s.startsWith('https://')) return s;
    return 'https://res.cloudinary.com/dvstwmwpo/image/upload/$s';
  }

  Widget _buildCompletedView() {
    final photos = _bookingData?['photos'] as Map<String, dynamic>?;
    final before = photos?['before'] as List<dynamic>? ?? const [];
    final after = photos?['after'] as List<dynamic>? ?? const [];

    return Column(
      children: [
        const Icon(Icons.check_circle_rounded, size: 72, color: Color(0xFF10B981)),
        const SizedBox(height: 12),
        Text('Service Completed! 🎉', style: AppTypography.quicksand(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.grey900)),
        const SizedBox(height: 6),
        Text('Your car looks sparkling clean!', style: AppTypography.dmSans(fontSize: 14, color: AppColors.grey600)),
        const SizedBox(height: 20),

        // Photo Gallery
        if (after.isNotEmpty || before.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.grey200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Proof of Work Photos', style: AppTypography.quicksand(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.grey900)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final url in [...before, ...after])
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          _formatPhotoUrl(url),
                          width: 75,
                          height: 75,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 36),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        // Star Rating Card
        if (!_feedbackSubmitted)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.grey200),
            ),
            child: Column(
              children: [
                Text('Rate your Service Partner', style: AppTypography.quicksand(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.grey900)),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    final star = i + 1;
                    return IconButton(
                      icon: Icon(
                        star <= _selectedRating ? Icons.star_rounded : Icons.star_outline_rounded,
                        color: Colors.amber,
                        size: 36,
                      ),
                      onPressed: () => setState(() => _selectedRating = star),
                    );
                  }),
                ),
                TextField(
                  controller: _reviewController,
                  decoration: const InputDecoration(
                    hintText: 'Add a comment (e.g. Clean shine, polite worker)...',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _submitRating,
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                  child: const Text('Submit Rating', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          ),
        _buildPaymentCard(),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: () => context.go('/home'),
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
          child: const Text('Return to Home', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }

  Widget _buildExpiredView() {
    return Column(
      children: [
        const SizedBox(height: 30),
        const Icon(Icons.access_time_filled_rounded, size: 64, color: Colors.orange),
        const SizedBox(height: 16),
        Text('All Partners are Currently Busy', style: AppTypography.quicksand(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.grey900)),
        const SizedBox(height: 8),
        Text(
          'No partner at your apartment accepted this request in time. You can retry or schedule a slot for later.',
          textAlign: TextAlign.center,
          style: AppTypography.dmSans(fontSize: 14, color: AppColors.grey600),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: () => context.go('/home'),
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
          child: const Text('Back to Home', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }

  Widget _buildCancelledView(String status) {
    return Column(
      children: [
        const SizedBox(height: 30),
        const Icon(Icons.cancel_outlined, size: 64, color: Colors.red),
        const SizedBox(height: 16),
        Text('Booking Cancelled', style: AppTypography.quicksand(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.grey900)),
        const SizedBox(height: 8),
        Text('This booking was cancelled.', style: AppTypography.dmSans(fontSize: 14, color: AppColors.grey600)),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: () => context.go('/home'),
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
          child: const Text('Return to Home', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
