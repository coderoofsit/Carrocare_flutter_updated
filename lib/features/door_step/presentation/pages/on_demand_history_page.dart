import 'dart:convert';
import 'package:carrocare_flutter/core/constants/app_urls.dart';
import 'package:carrocare_flutter/core/di/injection.dart';
import 'package:carrocare_flutter/core/network/api_client.dart';
import 'package:carrocare_flutter/core/theme/app_colors.dart';
import 'package:carrocare_flutter/core/theme/app_typography.dart';
import 'package:carrocare_flutter/core/widgets/carro_care_scaffold.dart';
import 'package:carrocare_flutter/features/door_step/presentation/pages/on_demand_tracking_page.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OnDemandHistoryPage extends StatefulWidget {
  const OnDemandHistoryPage({super.key});
  static const routeName = '/on-demand-history';

  @override
  State<OnDemandHistoryPage> createState() => _OnDemandHistoryPageState();
}

class _OnDemandHistoryPageState extends State<OnDemandHistoryPage> {
  final ApiClient _apiClient = sl<ApiClient>();
  List<Map<String, dynamic>> _bookings = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchHistory();
  }

  Future<void> _fetchHistory() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final customerId = prefs.getString('customer_id') ?? '';
      if (customerId.isEmpty) {
        setState(() {
          _isLoading = false;
          _error = 'Customer ID not found. Please log in.';
        });
        return;
      }

      final res = await _apiClient.dio.get<dynamic>(
        '${AppUrls.apiHost}/api/customer/on-demand/history',
        queryParameters: {'customer_id': customerId},
      );

      dynamic data = res.data;
      if (data is String) {
        try {
          data = jsonDecode(data);
        } catch (_) {}
      }

      if (data is Map && data['bookings'] is List) {
        final list = (data['bookings'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (mounted) {
          setState(() {
            _bookings = list;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _bookings = [];
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'Failed to load on-demand history.';
        });
      }
    }
  }

  String _formatPhotoUrl(dynamic url) {
    final s = url?.toString() ?? '';
    if (s.isEmpty) return '';
    if (s.startsWith('http://') || s.startsWith('https://')) return s;
    return 'https://res.cloudinary.com/dvstwmwpo/image/upload/$s';
  }

  void _showPhotosDialog(Map<String, dynamic> booking) {
    final photos = booking['photos'] as Map<String, dynamic>?;
    final before = photos?['before'] as List<dynamic>? ?? const [];
    final after = photos?['after'] as List<dynamic>? ?? const [];

    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(
          booking['service_title']?.toString() ?? 'Service Photos',
          style: AppTypography.quicksand(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              if (before.isNotEmpty) ...[
                const Text('Before Wash Photos:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final url in before)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          _formatPhotoUrl(url),
                          width: 80,
                          height: 80,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 40),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              if (after.isNotEmpty) ...[
                const Text('After Wash Photos:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final url in after)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          _formatPhotoUrl(url),
                          width: 80,
                          height: 80,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 40),
                        ),
                      ),
                  ],
                ),
              ],
              if (before.isEmpty && after.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: Text('No photos uploaded for this service.')),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ],
      ),
    );
  }

  void _showRatingModal(Map<String, dynamic> booking) {
    int selectedRating = 5;
    final reviewController = TextEditingController();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Rate Your Service Partner',
                style: AppTypography.quicksand(fontSize: 18, fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  final star = i + 1;
                  return IconButton(
                    icon: Icon(
                      star <= selectedRating ? Icons.star_rounded : Icons.star_outline_rounded,
                      color: Colors.amber,
                      size: 38,
                    ),
                    onPressed: () => setModalState(() => selectedRating = star),
                  );
                }),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reviewController,
                decoration: const InputDecoration(
                  hintText: 'Share feedback (e.g. prompt arrival, sparkling shine)...',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  try {
                    await _apiClient.dio.post<dynamic>(
                      '${AppUrls.apiHost}/api/customer/on-demand/bookings/${booking['booking_id']}/rate',
                      data: {
                        'rating': selectedRating,
                        'review': reviewController.text.trim(),
                      },
                    );
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Thank you for your rating! 🌟')),
                      );
                      _fetchHistory();
                    }
                  } catch (_) {}
                },
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                child: const Text('Submit Rating', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CarroCareScaffold(
      title: 'On-Demand History',
      onBack: () => context.pop(),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline_rounded, size: 48, color: Colors.red),
                      const SizedBox(height: 12),
                      Text(_error!, style: AppTypography.quicksand(fontSize: 16, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _fetchHistory,
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                        child: const Text('Retry', style: TextStyle(color: Colors.white)),
                      ),
                    ],
                  ),
                )
              : _bookings.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.local_car_wash_outlined, size: 64, color: AppColors.grey400),
                          const SizedBox(height: 16),
                          Text(
                            'No On-Demand Bookings Yet',
                            style: AppTypography.quicksand(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.grey800),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Your doorstep car wash orders will appear here.',
                            style: AppTypography.dmSans(fontSize: 14, color: AppColors.grey600),
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton(
                            onPressed: () => context.push('/door-step-service'),
                            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                            child: const Text('Book Doorstep Wash', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: _fetchHistory,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _bookings.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 14),
                        itemBuilder: (context, index) {
                          return _buildBookingCard(_bookings[index]);
                        },
                      ),
                    ),
    );
  }

  Widget _buildBookingCard(Map<String, dynamic> booking) {
    final status = booking['booking_status']?.toString() ?? 'completed';
    final serviceTitle = booking['service_title']?.toString() ?? 'Doorstep Wash';
    final orderId = booking['order_id']?.toString() ?? '';
    final createdAt = booking['created_at']?.toString() ?? '';
    final total = (booking['total_amount'] as num?)?.toDouble() ?? 0.0;
    final paymentStatus = booking['payment_status']?.toString().toLowerCase() ?? 'pending';
    final paymentMode = booking['payment_mode']?.toString().toLowerCase() ?? 'online';
    final partnerName = booking['partner_name']?.toString();
    final rating = (booking['customer_rating'] as num?)?.toInt();

    final isActive = ['searching', 'assigned', 'on_the_way', 'arrived', 'in_progress'].contains(status);

    Color statusBg;
    Color statusTextColor;
    String statusLabel;

    switch (status) {
      case 'completed':
        statusBg = const Color(0xFFDCFCE7);
        statusTextColor = const Color(0xFF15803D);
        statusLabel = 'Completed';
        break;
      case 'searching':
        statusBg = const Color(0xFFFEF3C7);
        statusTextColor = const Color(0xFFB45309);
        statusLabel = 'Searching...';
        break;
      case 'assigned':
      case 'on_the_way':
        statusBg = const Color(0xFFE0E7FF);
        statusTextColor = const Color(0xFF4338CA);
        statusLabel = 'Partner En Route';
        break;
      case 'arrived':
        statusBg = const Color(0xFFDCFCE7);
        statusTextColor = const Color(0xFF15803D);
        statusLabel = 'Partner Arrived';
        break;
      case 'in_progress':
        statusBg = const Color(0xFFE0E7FF);
        statusTextColor = const Color(0xFF4338CA);
        statusLabel = 'In Progress';
        break;
      case 'cancelled_by_customer':
      case 'cancelled_by_labour':
        statusBg = const Color(0xFFFEE2E2);
        statusTextColor = const Color(0xFFDC2626);
        statusLabel = 'Cancelled';
        break;
      case 'expired':
      default:
        statusBg = const Color(0xFFF1F5F9);
        statusTextColor = const Color(0xFF64748B);
        statusLabel = 'Expired';
        break;
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isActive ? AppColors.primary.withValues(alpha: 0.4) : AppColors.grey200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Order ID & Status Pill
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  orderId,
                  style: AppTypography.quicksand(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.grey700,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: statusTextColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Service Title
            Text(
              serviceTitle,
              style: AppTypography.quicksand(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.grey900,
              ),
            ),
            const SizedBox(height: 4),

            // Address & Vehicle
            if (booking['address'] != null)
              Text(
                booking['address'].toString(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.dmSans(fontSize: 13, color: AppColors.grey600),
              ),
            if (partnerName != null && partnerName.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                'Partner: $partnerName',
                style: AppTypography.dmSans(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.grey700),
              ),
            ],
            if (createdAt.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                createdAt,
                style: AppTypography.dmSans(fontSize: 11, color: AppColors.grey500),
              ),
            ],

            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),

            // Partner & Payment Info Row
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total Amount', style: AppTypography.dmSans(fontSize: 11, color: AppColors.grey500)),
                    Text(
                      '₹${total.toStringAsFixed(0)}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.primary),
                    ),
                  ],
                ),
                const SizedBox(width: 24),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Payment', style: AppTypography.dmSans(fontSize: 11, color: AppColors.grey500)),
                    Text(
                      paymentStatus == 'paid'
                          ? '✓ Paid Online'
                          : paymentMode == 'cod'
                              ? '💵 Cash on Delivery'
                              : 'Pending',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: paymentStatus == 'paid' ? const Color(0xFF10B981) : AppColors.grey700,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                if (isActive)
                  ElevatedButton.icon(
                    onPressed: () async {
                      await context.push(
                        '/on-demand-tracking',
                        extra: OnDemandTrackingArgs(
                          bookingId: booking['booking_id'].toString(),
                          orderId: orderId,
                          serviceTitle: serviceTitle,
                          totalAmount: total,
                        ),
                      );
                      _fetchHistory();
                    },
                    icon: const Icon(Icons.radar_rounded, size: 16, color: Colors.white),
                    label: const Text('Track Live', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    ),
                  )
                else if (status == 'completed') ...[
                  IconButton(
                    icon: const Icon(Icons.photo_library_outlined, color: AppColors.primary),
                    tooltip: 'View Photos',
                    onPressed: () => _showPhotosDialog(booking),
                  ),
                  if (rating != null)
                    Row(
                      children: [
                        const Icon(Icons.star_rounded, color: Colors.amber, size: 18),
                        Text('$rating', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      ],
                    )
                  else
                    TextButton(
                      onPressed: () => _showRatingModal(booking),
                      child: const Text('Rate', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF10B981))),
                    ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
